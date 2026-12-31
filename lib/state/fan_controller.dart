import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../core/models/fan_models.dart';
import '../services/hardware_backend.dart';

typedef MessageCallback = void Function(String message);

/// 单张风扇卡的状态与写入调度。
class FanController extends ChangeNotifier {
  FanController({
    required this.backend,
    required FanChannelInfo channel,
    required List<TemperatureSourceInfo> temperatureSources,
    this.onChanged,
    this.onError,
  }) : _initialChannel = channel {
    _applyChannel(channel);
    temperatureSourcesList = List.unmodifiable(temperatureSources);
    _selectedTemperature = _pickTemperature(channel.defaultTemperatureSourceId);
    _mode = channel.kind == FanKind.cpu ? FanMode.curvePercent : FanMode.manualPercent;
    _curve = defaultCurve(channel.kind);
    _manualPercent = switch (channel.kind) {
      FanKind.cpu => 55,
      FanKind.gpu => 42,
      _ => 50,
    };
  }

  final HardwareBackend backend;
  final VoidCallback? onChanged;
  final MessageCallback? onError;
  final FanChannelInfo _initialChannel;

  late String _id;
  late FanKind _kind;
  late String _name;
  late String _hardwareName;
  late String _channelLabel;
  late bool _writable;
  double? _hardwareMaxRpm;
  double? _hardwareMinRpm;

  late List<TemperatureSourceInfo> temperatureSourcesList;
  TemperatureSourceInfo? _selectedTemperature;
  late FanMode _mode;
  late FanCurve _curve;
  double _manualPercent = 50;
  double _manualRpm = 0;
  double? _temperatureC;
  double? _liveRpm;
  bool _takeover = false;
  bool _showWorkPoint = true;
  bool _showProjection = true;
  bool _showWorkLabel = true;
  bool _curveExpanded = true;
  double _canvasX = 0;
  double _canvasY = 0;
  int _zIndex = 0;
  bool _isCalibrating = false;
  double _calibrationProgress = 0;

  Timer? _applyTimer;
  double _lastAppliedCurvePercent = double.nan;

  String get id => _id;
  FanKind get kind => _kind;
  String get name => _name;
  String get hardwareName => _hardwareName;
  String get channelLine => '$_hardwareName · $_channelLabel';
  bool get isWritable => _writable;
  bool get canUseRpm => _writable && (_hardwareMaxRpm ?? 0) > 0;
  double? get hardwareMaxRpm => _hardwareMaxRpm;
  double? get hardwareMinRpm => _hardwareMinRpm;
  double get effectiveMinRpm => (_hardwareMinRpm != null && _hardwareMinRpm! >= 0 && (_hardwareMaxRpm ?? 0) > 0)
      ? (_hardwareMinRpm! < _hardwareMaxRpm! ? _hardwareMinRpm! : _hardwareMaxRpm!)
      : 0;
  double get effectiveMaxRpm => _hardwareMaxRpm ?? 0;

  FanMode get mode => _mode;
  bool get isManualMode => _mode.isManual;
  bool get isCurveMode => _mode.isCurve;
  bool get isCurveRpmMode => _mode == FanMode.curveRpm;
  FanCurve get curve => _curve;
  bool get isTakeover => _takeover;
  bool get isCalibrating => _isCalibrating;
  double get calibrationProgress => _calibrationProgress;
  double? get temperatureC => _temperatureC;
  double? get liveRpm => _liveRpm;

  TemperatureSourceInfo? get selectedTemperatureSource => _selectedTemperature;
  String get temperatureSourceName => _selectedTemperature?.name ?? '温度源';

  bool get showWorkPoint => _showWorkPoint;
  bool get showProjection => _showProjection;
  bool get showWorkLabel => _showWorkLabel;
  bool get isCurveExpanded => _curveExpanded;

  double get canvasX => _canvasX;
  double get canvasY => _canvasY;
  int get zIndex => _zIndex;

  bool get isRpmUnit => _mode.usesRpm;
  double get tickMax => _mode == FanMode.curveRpm && (_hardwareMaxRpm ?? 0) > 0 ? _hardwareMaxRpm! : 100;
  double get tickMin => _mode == FanMode.curveRpm ? effectiveMinRpm : 0;

  String get outputCaption => isCurveMode ? '曲线输出' : '手动输出';
  String get curveSummary => '${_curve.points.length} 个控制点';

  String get temperatureText => _temperatureC != null ? '${_temperatureC!.toStringAsFixed(1)}°C' : '—';
  String get rpmText => _liveRpm != null ? _formatInt(_liveRpm!) : '—';

  FanOutput resolveOutput() => FanOutputResolver.resolve(
        mode: _mode,
        temperatureC: _temperatureC,
        manualPercent: _manualPercent,
        manualRpm: _manualRpm,
        curve: _curve,
        hardwareMaxRpm: _hardwareMaxRpm,
        hardwareMinRpm: _hardwareMinRpm,
      );

  double get outputPercent => resolveOutput().percent;

  String get outputText {
    final output = resolveOutput();
    if (output.isRpmUnit) {
      return output.rpm != null ? '${_formatInt(output.rpm!)} RPM' : '— RPM';
    }
    return '${output.percent.round()}%';
  }

  set outputPercent(double value) {
    final next = value.clamp(0.0, 100.0).toDouble();
    if (_mode == FanMode.manualPercent) {
      if ((next - _manualPercent).abs() < 0.05) return;
      _manualPercent = next;
    } else if (_mode == FanMode.manualRpm) {
      if ((_hardwareMaxRpm ?? 0) <= 0) return;
      final min = effectiveMinRpm;
      final max = _hardwareMaxRpm!;
      final rpm = (min + next / 100.0 * (max - min)).roundToDouble();
      if ((rpm - _manualRpm).abs() < 0.5) return;
      _manualRpm = rpm;
    } else {
      return;
    }
    _refreshOutput();
    if (_takeover) _scheduleApply();
  }

  void _applyChannel(FanChannelInfo channel) {
    _id = channel.id;
    _kind = channel.kind;
    _name = channel.name;
    _hardwareName = channel.hardwareName;
    _channelLabel = channel.channelLabel;
    _writable = channel.isWritable;
    _hardwareMaxRpm = channel.hardwareMaxRpm;
    _hardwareMinRpm = channel.hardwareMinRpm;
  }

  TemperatureSourceInfo? _pickTemperature(String? preferredId) {
    if (temperatureSourcesList.isEmpty) return null;
    if (preferredId != null) {
      for (final source in temperatureSourcesList) {
        if (source.id == preferredId) return source;
      }
    }
    return temperatureSourcesList.first;
  }

  void updateChannelInfo(FanChannelInfo channel, List<TemperatureSourceInfo> sources) {
    final selectedId = _selectedTemperature?.id ?? channel.defaultTemperatureSourceId;
    _applyChannel(channel);
    temperatureSourcesList = List.unmodifiable(sources);
    _selectedTemperature = _pickTemperature(selectedId);
    _temperatureC = null;
    notifyListeners();
  }

  void selectTemperatureSource(TemperatureSourceInfo source) {
    if (_selectedTemperature?.id == source.id) return;
    _selectedTemperature = source;
    _temperatureC = null;
    _refreshOutput();
    onChanged?.call();
  }

  void setShowWorkPoint(bool value) {
    if (_showWorkPoint == value) return;
    _showWorkPoint = value;
    notifyListeners();
  }

  void setShowProjection(bool value) {
    if (_showProjection == value) return;
    _showProjection = value;
    notifyListeners();
  }

  void setShowWorkLabel(bool value) {
    if (_showWorkLabel == value) return;
    _showWorkLabel = value;
    notifyListeners();
  }

  void setCurveExpanded(bool value) {
    if (_curveExpanded == value) return;
    _curveExpanded = value;
    notifyListeners();
  }

  /// 以绝对转速设定手动输出。超出本通道可达范围时按本通道上下限收敛，
  /// 例如设定 2000 而本通道最高只有 1800，则保持 1800。
  set manualRpm(double value) {
    final max = _hardwareMaxRpm ?? 0;
    if (max <= 0) return;
    final min = math.min(effectiveMinRpm, max);
    final next = value.clamp(min, max).roundToDouble();
    if ((next - _manualRpm).abs() < 0.5) return;
    _manualRpm = next;
    _refreshOutput();
    if (_takeover) _scheduleApply();
  }

  double get manualRpm => _manualRpm;

  void setCurve(FanCurve curve) {
    _curve = curve;
    _refreshOutput();
    if (_takeover && isCurveMode) _scheduleApply();
  }

  void setCanvasPosition(double x, double y) {
    _canvasX = x < 0 ? 0 : x;
    _canvasY = y < 0 ? 0 : y;
    notifyListeners();
  }

  void setZIndex(int value) {
    if (_zIndex == value) return;
    _zIndex = value;
    notifyListeners();
  }

  Future<void> setModeAsync(FanMode mode) async {
    if (_mode == mode || _isCalibrating) return;
    if (mode.usesRpm && !canUseRpm) return;

    final previousPercent = resolveOutput().percent;
    _mode = mode;
    if (mode == FanMode.manualRpm && (_hardwareMaxRpm ?? 0) > 0) {
      final min = effectiveMinRpm;
      final max = _hardwareMaxRpm!;
      _manualRpm = _manualRpm > 0
          ? _manualRpm.clamp(min, max).toDouble()
          : (min + previousPercent / 100.0 * (max - min)).roundToDouble();
    }
    _refreshOutput();

    if (_takeover) {
      final result = await backend.applyOutput(_id, resolveOutput().percent);
      if (!result.success) {
        onError?.call(result.error ?? '模式切换写入失败。');
      } else {
        _lastAppliedCurvePercent = resolveOutput().percent;
      }
    }
    onChanged?.call();
  }

  Future<bool> setTakeoverAsync(bool on) async {
    if (_takeover == on) return true;
    if (_isCalibrating) return false;

    if (on) {
      final result = await backend.applyOutput(_id, resolveOutput().percent);
      if (!result.success) {
        onError?.call(result.error ?? '接管失败。');
        return false;
      }
      _takeover = true;
      _lastAppliedCurvePercent = resolveOutput().percent;
    } else {
      final result = await backend.release(_id);
      if (!result.success) {
        onError?.call(result.error ?? '释放控制失败。');
        return false;
      }
      _takeover = false;
      _lastAppliedCurvePercent = double.nan;
    }
    notifyListeners();
    onChanged?.call();
    return true;
  }

  void applySnapshot(HardwareSnapshot snapshot, {bool updateTemperature = true, bool updateRpm = true, bool applyOwnership = true}) {
    var changed = false;
    if (updateTemperature) {
      double? nextTemp;
      final source = _selectedTemperature;
      if (source != null && snapshot.temperatures.containsKey(source.id)) {
        nextTemp = snapshot.temperatures[source.id];
      }
      if (_temperatureC != nextTemp) {
        _temperatureC = nextTemp;
        _refreshOutput(notify: false);
        changed = true;
      }
    }

    if (updateRpm) {
      final state = snapshot.fans[_id];
      final nextRpm = state?.rpm;
      if (_liveRpm != nextRpm) {
        _liveRpm = nextRpm;
        changed = true;
      }
      if (applyOwnership && state != null) {
        final ownership = state.ownership == ControlOwnership.takeover;
        if (_takeover != ownership) {
          _takeover = ownership;
          if (!ownership) _lastAppliedCurvePercent = double.nan;
          onChanged?.call();
          changed = true;
        }
      }
    }

    if (changed) notifyListeners();
  }

  Future<void> applyCurveOutputIfChanged() async {
    if (_isCalibrating || !_takeover || !isCurveMode) return;
    final percent = resolveOutput().percent;
    if (!_lastAppliedCurvePercent.isNaN && (percent - _lastAppliedCurvePercent).abs() < 0.5) return;
    final result = await backend.applyOutput(_id, percent);
    if (result.success) {
      _lastAppliedCurvePercent = percent;
    } else {
      onError?.call(result.error ?? '曲线输出写入失败。');
    }
  }

  void beginCalibration() {
    _isCalibrating = true;
    _calibrationProgress = 0;
    notifyListeners();
  }

  void updateCalibrationProgress(double percent) {
    final next = percent.clamp(0.0, 100.0).toDouble();
    if ((next - _calibrationProgress).abs() < 0.01) return;
    _calibrationProgress = next;
    notifyListeners();
  }

  void endCalibration() {
    _isCalibrating = false;
    _calibrationProgress = 0;
    notifyListeners();
  }

  void updateCalibration(double? minRpm, double? maxRpm) {
    if (maxRpm != null && maxRpm > 0) _hardwareMaxRpm = maxRpm;
    if (minRpm != null && minRpm >= 0 && (_hardwareMaxRpm ?? 0) > 0) {
      _hardwareMinRpm = minRpm < _hardwareMaxRpm! ? minRpm : _hardwareMaxRpm;
    }
    if ((_hardwareMaxRpm ?? 0) > 0 && _manualRpm > _hardwareMaxRpm!) {
      _manualRpm = _hardwareMaxRpm!;
    }
    _refreshOutput();
  }

  /// 读取失败等异常情况下在本地清除接管标记（后端已释放或失联）。
  void forceReleaseLocal() {
    _applyTimer?.cancel();
    _applyTimer = null;
    _takeover = false;
    _lastAppliedCurvePercent = double.nan;
    notifyListeners();
  }

  /// 清除校准结果，恢复通道探测时的原始转速范围。
  void resetCalibration() {
    _hardwareMaxRpm = _initialChannel.hardwareMaxRpm;
    _hardwareMinRpm = _initialChannel.hardwareMinRpm;
    if ((_hardwareMaxRpm ?? 0) > 0 && _manualRpm > _hardwareMaxRpm!) {
      _manualRpm = _hardwareMaxRpm!;
    }
    _refreshOutput();
    notifyListeners();
  }

  void _refreshOutput({bool notify = true}) {
    if (notify) notifyListeners();
  }

  void _scheduleApply() {
    _applyTimer?.cancel();
    _applyTimer = Timer(const Duration(milliseconds: 150), () {
      unawaited(_applyDebounced());
    });
  }

  Future<void> _applyDebounced() async {
    if (_isCalibrating || !_takeover) return;
    final percent = resolveOutput().percent;
    final result = await backend.applyOutput(_id, percent);
    if (!result.success) {
      onError?.call(result.error ?? '写入失败。');
    } else if (isCurveMode) {
      _lastAppliedCurvePercent = percent;
    }
  }

  @override
  void dispose() {
    _applyTimer?.cancel();
    super.dispose();
  }

  static String _formatInt(double value) {
    final text = value.round().toString();
    final buffer = StringBuffer();
    for (var i = 0; i < text.length; i++) {
      if (i > 0 && (text.length - i) % 3 == 0) buffer.write(',');
      buffer.write(text[i]);
    }
    return buffer.toString();
  }

  static FanCurve defaultCurve(FanKind kind) => switch (kind) {
        FanKind.cpu => FanCurve.create(const [
            ControlPoint(30, 28),
            ControlPoint(46, 46),
            ControlPoint(66, 74),
            ControlPoint(86, 100),
          ]),
        FanKind.gpu => FanCurve.create(const [
            ControlPoint(30, 30),
            ControlPoint(45, 40),
            ControlPoint(60, 58),
            ControlPoint(75, 80),
            ControlPoint(88, 100),
          ]),
        _ => FanCurve.create(const [
            ControlPoint(28, 30),
            ControlPoint(45, 42),
            ControlPoint(62, 62),
            ControlPoint(78, 82),
            ControlPoint(90, 100),
          ]),
      };
}
