import 'dart:async';
import 'dart:math' as math;

import '../core/models/fan_models.dart';
import 'hardware_backend.dart';

/// 校准阶段：全力加速（100%）取样最高速 / 减速到最低（0%）取样最低速。
enum CalibrationPhase { spinUp, spinDown }

/// 单个通道的校准结果。
class FanCalibrationSample {
  const FanCalibrationSample({
    required this.channelId,
    this.minRpm,
    this.maxRpm,
    this.error,
    this.releaseError,
  });

  final String channelId;
  final double? minRpm;
  final double? maxRpm;
  final String? error;
  final String? releaseError;

  bool get success => error == null && (maxRpm ?? 0) > 0;
}

typedef CalibrationProgressCallback = void Function(String channelId, CalibrationPhase phase, double percent);

/// 转速校准：按并发数分批，把同一批通道同时拉到 100% 保持一段时间，
/// 再从各通道快照读取最高转速；随后同批同时降到 0% 保持一段时间读取最低转速，
/// 最后把这批通道释放回系统 / BIOS 自动管理，再测下一批。
///
/// 采样只取保持窗口末尾的稳定段，避免把加/减速过渡段算进结果：
/// 支持停转的通道（如显卡零转速模式）0% 时读数为 0，最低速就记 0，而不是过渡段的中间值。
class FanCalibrator {
  FanCalibrator({
    required this.backend,
    this.concurrency = 4,
    this.spinUpHold = const Duration(seconds: 5),
    this.spinDownHold = const Duration(seconds: 5),
    this.sampleInterval = const Duration(milliseconds: 250),
    this.stableWindow = const Duration(milliseconds: 1200),
  });

  final HardwareBackend backend;
  final int concurrency;
  final Duration spinUpHold;
  final Duration spinDownHold;
  final Duration sampleInterval;

  /// 保持窗口末尾的稳定取样段长度。
  final Duration stableWindow;

  /// 低于该转速视为已停转。
  static const double stopThresholdRpm = 30;

  /// 中止信号：点「中止」按钮时由调用方置位。置位后当前批次在 finally 里
  /// 照常释放回系统/BIOS，然后立即停止，不再开下一批；已完成批次的数据保留。
  final Completer<void> _abortRequested = Completer<void>();

  void requestAbort() {
    if (!_abortRequested.isCompleted) _abortRequested.complete();
  }

  bool get isAbortRequested => _abortRequested.isCompleted;

  Future<List<FanCalibrationSample>> run(
    List<String> channelIds, {
    CalibrationProgressCallback? onProgress,
  }) async {
    final results = <FanCalibrationSample>[];
    final batchSize = math.max(1, concurrency);
    for (var start = 0; start < channelIds.length; start += batchSize) {
      if (isAbortRequested) break;
      final end = math.min(start + batchSize, channelIds.length);
      results.addAll(await _runBatch(channelIds.sublist(start, end), onProgress));
    }
    return results;
  }

  Future<List<FanCalibrationSample>> _runBatch(
    List<String> batch,
    CalibrationProgressCallback? onProgress,
  ) async {
    final errors = <String, String>{};
    final releaseErrors = <String, String>{};
    for (final id in batch) {
      final result = await _apply(id, 100);
      if (!result.success) errors[id] = result.error ?? '写入 100% 失败。';
    }
    final active = [for (final id in batch) if (!errors.containsKey(id)) id];

    var upSamples = <String, List<double>>{};
    var downSamples = <String, List<double>>{};
    try {
      if (active.isNotEmpty) {
        upSamples = await _sample(active, spinUpHold, CalibrationPhase.spinUp, 0, 50, onProgress);
        for (final id in active) {
          final result = await _apply(id, 0);
          if (!result.success) errors[id] = result.error ?? '写入 0% 失败。';
        }
        final decelerating = [for (final id in active) if (!errors.containsKey(id)) id];
        if (decelerating.isNotEmpty) {
          downSamples = await _sample(decelerating, spinDownHold, CalibrationPhase.spinDown, 50, 100, onProgress);
        }
      }
    } finally {
      // 无论成功失败都释放回系统自动管理，绝不把校准用的设定值留在硬件上。
      for (final id in active) {
        final result = await _release(id);
        if (!result.success) releaseErrors[id] = result.error ?? '释放控制失败。';
      }
    }

    final results = <FanCalibrationSample>[];
    for (final id in batch) {
      final error = errors[id];
      if (error != null) {
        results.add(FanCalibrationSample(channelId: id, error: error, releaseError: releaseErrors[id]));
        continue;
      }
      final maxRpm = _stableRpm(upSamples[id]);
      if (maxRpm == null || maxRpm <= 0) {
        results.add(FanCalibrationSample(
          channelId: id,
          error: '未获得稳定转速，该通道可能没有转速反馈。',
          releaseError: releaseErrors[id],
        ));
        continue;
      }
      var minRpm = _stableRpm(downSamples[id]) ?? 0;
      if (minRpm < stopThresholdRpm) minRpm = 0;
      if (minRpm > maxRpm) minRpm = maxRpm;
      results.add(FanCalibrationSample(
        channelId: id,
        minRpm: minRpm,
        maxRpm: maxRpm,
        releaseError: releaseErrors[id],
      ));
    }
    return results;
  }

  /// 在 [hold] 时间内反复读取快照，只保留末尾稳定段的转速样本。
  Future<Map<String, List<double>>> _sample(
    List<String> ids,
    Duration hold,
    CalibrationPhase phase,
    double fromPercent,
    double toPercent,
    CalibrationProgressCallback? onProgress,
  ) async {
    final observed = <String, List<({int at, double rpm})>>{for (final id in ids) id: <({int at, double rpm})>[]};
    final watch = Stopwatch()..start();
    final total = math.max(1, hold.inMilliseconds);
    while (true) {
      final ratio = math.min(1.0, watch.elapsedMilliseconds / total);
      final percent = fromPercent + (toPercent - fromPercent) * ratio;
      for (final id in ids) {
        onProgress?.call(id, phase, percent);
      }
      final snapshot = await _read();
      final readAt = watch.elapsedMilliseconds;
      if (snapshot != null) {
        for (final id in ids) {
          final rpm = snapshot.fans[id]?.rpm;
          if (rpm != null && rpm >= 0 && !rpm.isNaN) {
            observed[id]!.add((at: readAt, rpm: rpm));
          }
        }
      }
      final remaining = total - watch.elapsedMilliseconds;
      if (remaining <= 0) break;
      await Future<void>.delayed(Duration(milliseconds: math.min(sampleInterval.inMilliseconds, remaining)));
    }

    final tailFrom = total - stableWindow.inMilliseconds;
    return {
      for (final id in ids)
        id: [
          for (final sample in observed[id]!)
            if (sample.at >= tailFrom) sample.rpm,
        ],
    };
  }

  /// 稳定段的代表值：取中位数，既避开单个异常点，也保留 0（已停转）。
  static double? _stableRpm(List<double>? values) {
    if (values == null || values.isEmpty) return null;
    final sorted = [...values]..sort();
    final middle = sorted.length ~/ 2;
    final value = sorted.length.isOdd ? sorted[middle] : (sorted[middle - 1] + sorted[middle]) / 2;
    return value.roundToDouble();
  }

  Future<HardwareSnapshot?> _read() async {
    try {
      return await backend.read();
    } catch (_) {
      return null;
    }
  }

  Future<ControlOperationResult> _apply(String channelId, double percent) async {
    try {
      return await backend.applyOutput(channelId, percent);
    } catch (error) {
      return ControlOperationResult.fail('写入失败：$error');
    }
  }

  Future<ControlOperationResult> _release(String channelId) async {
    try {
      return await backend.release(channelId);
    } catch (error) {
      return ControlOperationResult.fail('释放失败：$error');
    }
  }
}
