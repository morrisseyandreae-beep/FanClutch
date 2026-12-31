import 'package:fanclutch/core/models/fan_models.dart';
import 'package:fanclutch/services/fan_calibrator.dart';
import 'package:fanclutch/services/hardware_backend.dart';
import 'package:flutter_test/flutter_test.dart';

/// 模拟后端：通道按“百分比 + 写入后经过的时间”给出转速，用于验证校准取样与分批并发。
class FakeFanBackend implements HardwareBackend {
  FakeFanBackend(this._curves);

  /// 通道 id → 转速曲线；第二个参数是本次写入后经过的时间，返回 null 表示没有转速反馈。
  final Map<String, double? Function(double percent, Duration sinceSet)> _curves;

  final Stopwatch _clock = Stopwatch()..start();
  final Set<String> software = <String>{};
  final Map<String, double> _percent = <String, double>{};
  final Map<String, int> _setAtMs = <String, int>{};
  int maxConcurrent = 0;
  int applyCount = 0;
  int releaseCount = 0;
  bool failApply = false;

  @override
  bool get isReady => true;

  @override
  bool get isReadOnly => false;

  @override
  String? get lastError => null;

  @override
  List<FanChannelInfo> get channels => const [];

  @override
  List<TemperatureSourceInfo> get temperatureSources => const [];

  @override
  Future<void> initialize() async {}

  @override
  Future<HardwareSnapshot> read() async {
    final fans = <String, FanChannelState>{};
    for (final id in _curves.keys) {
      final percent = _percent[id] ?? 0;
      final since = Duration(milliseconds: _clock.elapsedMilliseconds - (_setAtMs[id] ?? 0));
      fans[id] = FanChannelState(
        channelId: id,
        ownership: software.contains(id) ? ControlOwnership.takeover : ControlOwnership.released,
        rpm: _curves[id]!(percent, since),
        outputPercent: percent,
      );
    }
    return HardwareSnapshot(timestamp: DateTime.now(), temperatures: const {}, fans: fans);
  }

  @override
  Future<ControlOperationResult> applyOutput(String channelId, double percent) async {
    applyCount++;
    if (failApply) return ControlOperationResult.fail('模拟写入失败');
    software.add(channelId);
    _percent[channelId] = percent;
    _setAtMs[channelId] = _clock.elapsedMilliseconds;
    if (software.length > maxConcurrent) maxConcurrent = software.length;
    return ControlOperationResult(success: true, appliedPercent: percent);
  }

  @override
  Future<ControlOperationResult> release(String channelId) async {
    releaseCount++;
    software.remove(channelId);
    _percent.remove(channelId);
    _setAtMs.remove(channelId);
    return ControlOperationResult.ok;
  }

  @override
  Future<ControlOperationResult> releaseAll() async {
    software.clear();
    _percent.clear();
    _setAtMs.clear();
    return ControlOperationResult.ok;
  }
}

FanCalibrator buildCalibrator(HardwareBackend backend, {int concurrency = 4}) => FanCalibrator(
      backend: backend,
      concurrency: concurrency,
      spinUpHold: const Duration(milliseconds: 160),
      spinDownHold: const Duration(milliseconds: 160),
      sampleInterval: const Duration(milliseconds: 20),
      stableWindow: const Duration(milliseconds: 80),
    );

void main() {
  test('支持停转的通道最低速记为 0，不支持停转的通道记为实际最低速', () async {
    final backend = FakeFanBackend({
      // 0% 完全停转，其余线性上升。
      'fan-zero': (percent, _) => percent <= 0 ? 0 : 300 + percent * 20,
      // 0% 仍在转（类似机箱/CPU 风扇的最低速）。
      'fan-floor': (percent, _) => 450 + percent * 12,
    });
    final results = await buildCalibrator(backend).run(['fan-zero', 'fan-floor']);
    final zero = results.firstWhere((r) => r.channelId == 'fan-zero');
    final floor = results.firstWhere((r) => r.channelId == 'fan-floor');

    expect(zero.success, isTrue);
    expect(zero.maxRpm, 2300);
    expect(zero.minRpm, 0);

    expect(floor.success, isTrue);
    expect(floor.maxRpm, 1650);
    expect(floor.minRpm, 450);
  });

  test('减速慢的通道取稳定后的 0，不被过渡段拉高', () async {
    // 降到 0% 后仍在惯性减速：2000 → 0 约需 120ms；旧的平均采样会得到中间值（如 453）。
    final backend = FakeFanBackend({
      'fan-slow-stop': (percent, since) {
        if (percent > 0) return 2000;
        final remain = 1 - since.inMilliseconds / 120;
        return remain <= 0 ? 0 : 2000 * remain;
      },
    });
    final calibrator = FanCalibrator(
      backend: backend,
      concurrency: 1,
      spinUpHold: const Duration(milliseconds: 160),
      spinDownHold: const Duration(milliseconds: 240),
      sampleInterval: const Duration(milliseconds: 20),
      stableWindow: const Duration(milliseconds: 80),
    );
    final results = await calibrator.run(['fan-slow-stop']);
    expect(results.single.maxRpm, 2000);
    expect(results.single.minRpm, 0);
  });

  test('按并发数分批：同时处于软件模式的通道数不超过设定值，结束后全部释放', () async {
    final backend = FakeFanBackend({
      for (final id in ['a', 'b', 'c', 'd', 'e']) id: (percent, _) => 500 + percent * 10,
    });
    final results = await buildCalibrator(backend, concurrency: 2).run(['a', 'b', 'c', 'd', 'e']);

    expect(results.length, 5);
    expect(results.every((r) => r.success), isTrue);
    expect(backend.maxConcurrent, 2);
    expect(backend.software, isEmpty, reason: '校准结束后必须释放回系统自动管理');
    expect(backend.releaseCount, 5);
    // 每批一次 100% + 一次 0%。
    expect(backend.applyCount, 10);
  });

  test('没有转速反馈的通道报错，其余通道照常校准', () async {
    final backend = FakeFanBackend({
      'fan-norpm': (percent, _) => null,
      'fan-ok': (percent, _) => 600 + percent * 10,
    });
    final results = await buildCalibrator(backend, concurrency: 2).run(['fan-norpm', 'fan-ok']);
    final noRpm = results.firstWhere((r) => r.channelId == 'fan-norpm');
    final ok = results.firstWhere((r) => r.channelId == 'fan-ok');

    expect(noRpm.success, isFalse);
    expect(noRpm.error, isNotNull);
    expect(noRpm.minRpm, isNull);
    expect(ok.success, isTrue);
    expect(ok.minRpm, 600);
    expect(ok.maxRpm, 1600);
    expect(backend.software, isEmpty);
  });

  test('写入失败时该通道报错并保持释放状态', () async {
    final backend = FakeFanBackend({
      'x': (percent, _) => 700 + percent * 5,
      'y': (percent, _) => 400 + percent * 15,
    })..failApply = true;
    final results = await buildCalibrator(backend, concurrency: 2).run(['x', 'y']);

    expect(results.every((r) => !r.success), isTrue);
    expect(results.every((r) => r.error != null), isTrue);
    expect(backend.software, isEmpty);
  });
}
