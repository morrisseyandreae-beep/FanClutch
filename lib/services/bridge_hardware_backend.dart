import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';

import '../core/models/fan_models.dart';
import 'hardware_backend.dart';

/// 真实硬件后端：启动内嵌的 .NET 硬件桥（LibreHardwareMonitorLib + PawnIO），
/// 通过 stdin/stdout 逐行 JSON 读取传感器并控制风扇。
/// 任何读写失败都会向上抛出/返回错误，由状态层负责释放。
class BridgeHardwareBackend implements HardwareBackend {
  BridgeHardwareBackend({this.workingDirectory});

  static const String _assetPath = 'assets/bridge/FanClutch.Bridge.exe';

  final String? workingDirectory;
  Process? _process;
  int _nextId = 1;
  final Map<int, Completer<Map<String, dynamic>>> _pending = {};
  final List<String> _stderrLines = [];
  Future<void> _queue = Future.value();
  bool _starting = false;

  bool _ready = false;
  bool _readOnly = false;
  String? _lastError;
  List<FanChannelInfo> _channels = const [];
  List<TemperatureSourceInfo> _sources = const [];

  @override
  bool get isReady => _ready && _process != null;

  @override
  bool get isReadOnly => _readOnly;

  @override
  String? get lastError => _lastError;

  @override
  List<FanChannelInfo> get channels => _channels;

  @override
  List<TemperatureSourceInfo> get temperatureSources => _sources;

  String get _bridgeDirectory {
    final base = workingDirectory ??
        () {
          final local = Platform.environment['LOCALAPPDATA'];
          if (local != null && local.isNotEmpty) return '$local\\FanClutch';
          return '${Directory.systemTemp.path}\\FanClutch';
        }();
    return '$base\\bridge';
  }

  Future<String> _ensureExtracted() async {
    final dir = Directory(_bridgeDirectory);
    dir.createSync(recursive: true);
    final exe = File('${dir.path}\\FanClutch.Bridge.exe');
    final data = await rootBundle.load(_assetPath);
    final bytes = data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
    final stamp = File('${dir.path}\\bridge.stamp');
    final expected = '${bytes.length}';
    if (!exe.existsSync() || exe.lengthSync() != bytes.length || !stamp.existsSync() || stamp.readAsStringSync() != expected) {
      await exe.writeAsBytes(bytes, flush: true);
      await stamp.writeAsString(expected, flush: true);
    }
    return exe.path;
  }

  @override
  Future<void> initialize() async {
    if (_starting) return;
    _starting = true;
    try {
      await _stopProcess();
      _channels = const [];
      _sources = const [];
      _lastError = null;
      _ready = false;
      _readOnly = false;
      _stderrLines.clear();

      final exePath = await _ensureExtracted();
      final process = await Process.start(
        exePath,
        const [],
        workingDirectory: _bridgeDirectory,
        runInShell: false,
      );
      _process = process;
      process.stdout.transform(utf8.decoder).transform(const LineSplitter()).listen(_onLine);
      process.stderr.transform(utf8.decoder).transform(const LineSplitter()).listen((line) {
        if (line.trim().isEmpty) return;
        _stderrLines.add(line.trim());
        if (_stderrLines.length > 30) _stderrLines.removeAt(0);
      });
      unawaited(process.exitCode.then(_onProcessExit));

      final response = await _request({'cmd': 'init'}, timeout: const Duration(seconds: 25));
      final ok = response['ok'] == true;
      final ready = ok && response['ready'] == true;
      if (!ready) {
        final rawError = response['error']?.toString();
        _lastError = _humanize(rawError);
        _ready = false;
        return;
      }
      _channels = _parseChannels(response['channels']);
      _sources = _parseSources(response['sources']);
      _ready = true;
      _readOnly = _channels.every((c) => !c.isWritable);
      _lastError = null;
    } catch (error) {
      _lastError = _humanize(error.toString());
      _ready = false;
    } finally {
      _starting = false;
    }
  }

  String _humanize(String? raw) {
    final message = (raw == null || raw.trim().isEmpty) ? '未知错误' : raw.trim();
    final lower = message.toLowerCase();
    if (lower.contains('access') || lower.contains('拒绝访问') || lower.contains('unauthorized') || lower.contains('权限')) {
      return '无法访问硬件驱动（可能需要管理员权限，或未安装 PawnIO）：$message';
    }
    final tail = _stderrLines.isNotEmpty ? _stderrLines.last : null;
    if (tail != null && !message.contains(tail)) return '$message（$tail）';
    return message;
  }

  void _onProcessExit(int code) {
    if (_process == null) return;
    _process = null;
    _ready = false;
    _lastError = _humanize('硬件桥进程已退出（代码 $code）');
    for (final entry in _pending.entries) {
      if (!entry.value.isCompleted) {
        entry.value.completeError(StateError(_lastError!));
      }
    }
    _pending.clear();
  }

  void _onLine(String line) {
    if (line.trim().isEmpty) return;
    final Map<String, dynamic> message;
    try {
      final decoded = jsonDecode(line);
      if (decoded is! Map) return;
      message = Map<String, dynamic>.from(decoded);
    } catch (_) {
      return;
    }
    final id = message['id'];
    if (id is! int) return;
    final completer = _pending.remove(id);
    if (completer != null && !completer.isCompleted) completer.complete(message);
  }

  Future<Map<String, dynamic>> _request(Map<String, dynamic> payload, {Duration timeout = const Duration(seconds: 8)}) {
    final previous = _queue;
    final completer = Completer<Map<String, dynamic>>();
    _queue = previous.then((_) async {
      final process = _process;
      if (process == null) {
        completer.completeError(StateError(_lastError ?? '硬件桥未启动。'));
        return;
      }
      final id = _nextId++;
      _pending[id] = completer;
      try {
        process.stdin.writeln(jsonEncode({'id': id, ...payload}));
        await process.stdin.flush().catchError((_) {});
      } catch (error) {
        _pending.remove(id);
        if (!completer.isCompleted) completer.completeError(error);
        return;
      }
      try {
        await completer.future.timeout(timeout);
      } on TimeoutException {
        _pending.remove(id);
        if (!completer.isCompleted) completer.complete({'ok': false, 'error': '硬件桥响应超时'});
      } catch (_) {
        // 错误已由 exit 处理记录。
      }
    });
    // 保证队列不会因前一个错误中断。
    _queue = _queue.catchError((_) {});
    return completer.future;
  }

  List<FanChannelInfo> _parseChannels(Object? raw) {
    final list = <FanChannelInfo>[];
    if (raw is! List) return list;
    for (final item in raw) {
      if (item is! Map) continue;
      final map = Map<String, dynamic>.from(item);
      final id = map['id']?.toString() ?? '';
      if (id.isEmpty) continue;
      final kindName = map['kind']?.toString() ?? 'other';
      final kind = FanKind.values.firstWhere((k) => k.name == kindName, orElse: () => FanKind.other);
      list.add(FanChannelInfo(
        id: id,
        name: map['name']?.toString() ?? id,
        kind: kind,
        hardwareName: map['hardwareName']?.toString() ?? '',
        channelLabel: map['channelLabel']?.toString() ?? '',
        isWritable: map['isWritable'] == true,
        hardwareMaxRpm: (map['hardwareMaxRpm'] as num?)?.toDouble(),
        hardwareMinRpm: (map['hardwareMinRpm'] as num?)?.toDouble(),
        defaultTemperatureSourceId: map['defaultTemperatureSourceId']?.toString(),
      ));
    }
    return list;
  }

  List<TemperatureSourceInfo> _parseSources(Object? raw) {
    final list = <TemperatureSourceInfo>[];
    if (raw is! List) return list;
    for (final item in raw) {
      if (item is! Map) continue;
      final map = Map<String, dynamic>.from(item);
      final id = map['id']?.toString() ?? '';
      if (id.isEmpty) continue;
      list.add(TemperatureSourceInfo(
        id: id,
        name: map['name']?.toString() ?? id,
        hardwareName: map['hardwareName']?.toString() ?? '',
        hardwareType: map['hardwareType']?.toString() ?? '',
      ));
    }
    return list;
  }

  @override
  Future<HardwareSnapshot> read() async {
    if (!isReady) throw StateError(_lastError ?? '硬件后端未就绪。');
    final response = await _request({'cmd': 'read'});
    if (response['ok'] != true) {
      throw StateError(response['error']?.toString() ?? '读取硬件失败。');
    }
    final temps = <String, double>{};
    final rawTemps = response['temps'];
    if (rawTemps is Map) {
      rawTemps.forEach((key, value) {
        if (value is num) temps[key.toString()] = value.toDouble();
      });
    }
    final fans = <String, FanChannelState>{};
    final rawFans = response['fans'];
    if (rawFans is Map) {
      rawFans.forEach((key, value) {
        if (value is! Map) return;
        final map = Map<String, dynamic>.from(value);
        fans[key.toString()] = FanChannelState(
          channelId: key.toString(),
          ownership: map['ownership'] == 'takeover' ? ControlOwnership.takeover : ControlOwnership.released,
          rpm: (map['rpm'] as num?)?.toDouble(),
          outputPercent: (map['percent'] as num?)?.toDouble(),
        );
      });
    }
    return HardwareSnapshot(timestamp: DateTime.now(), temperatures: temps, fans: fans);
  }

  @override
  Future<ControlOperationResult> applyOutput(String channelId, double percent) async {
    if (!isReady) return ControlOperationResult.fail(_lastError ?? '硬件后端尚未初始化。');
    final response = await _request({'cmd': 'apply', 'channel': channelId, 'percent': percent});
    if (response['ok'] == true) {
      return ControlOperationResult(success: true, appliedPercent: (response['percent'] as num?)?.toDouble() ?? percent);
    }
    final error = response['error']?.toString() ?? '写入失败。';
    if (error.contains('只读')) {
      final index = _channels.indexWhere((c) => c.id == channelId);
      if (index >= 0) {
        final old = _channels[index];
        final updated = List<FanChannelInfo>.of(_channels);
        updated[index] = FanChannelInfo(
          id: old.id,
          name: old.name,
          kind: old.kind,
          hardwareName: old.hardwareName,
          channelLabel: old.channelLabel,
          isWritable: false,
          hardwareMaxRpm: old.hardwareMaxRpm,
          hardwareMinRpm: old.hardwareMinRpm,
          defaultTemperatureSourceId: old.defaultTemperatureSourceId,
        );
        _channels = updated;
      }
    }
    return ControlOperationResult.fail(error);
  }

  @override
  Future<ControlOperationResult> release(String channelId) async {
    if (!isReady) return ControlOperationResult.ok;
    final response = await _request({'cmd': 'release', 'channel': channelId});
    return response['ok'] == true
        ? ControlOperationResult.ok
        : ControlOperationResult.fail(response['error']?.toString() ?? '释放失败。');
  }

  @override
  Future<ControlOperationResult> releaseAll() async {
    if (!isReady) return ControlOperationResult.ok;
    final response = await _request({'cmd': 'releaseAll'});
    return response['ok'] == true
        ? ControlOperationResult.ok
        : ControlOperationResult.fail(response['error']?.toString() ?? '释放失败。');
  }

  /// 供退出流程调用：通知桥释放并结束进程。
  Future<void> shutdown() async {
    try {
      if (_process != null && isReady) {
        await _request({'cmd': 'releaseAll'}, timeout: const Duration(seconds: 3));
      }
    } catch (_) {}
    await _stopProcess();
  }

  Future<void> _stopProcess() async {
    final process = _process;
    _process = null;
    _ready = false;
    for (final entry in _pending.entries) {
      if (!entry.value.isCompleted) entry.value.completeError(StateError('硬件桥已停止。'));
    }
    _pending.clear();
    if (process == null) return;
    try {
      process.stdin.writeln(jsonEncode({'cmd': 'shutdown'}));
      await process.stdin.close();
    } catch (_) {}
    try {
      await process.exitCode.timeout(const Duration(seconds: 2));
    } on TimeoutException {
      process.kill();
    } catch (_) {
      try {
        process.kill();
      } catch (_) {}
    }
  }
}
