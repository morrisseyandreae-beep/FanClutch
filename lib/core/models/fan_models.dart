import 'dart:math' as math;

/// 控制模式。单位（百分比 / 转速）与来源（手动 / 曲线）组合为四种模式。
enum FanMode {
  manualPercent,
  manualRpm,
  curvePercent,
  curveRpm;

  bool get isCurve => this == curvePercent || this == curveRpm;
  bool get isManual => !isCurve;
  bool get usesRpm => this == manualRpm || this == curveRpm;
}

enum FanKind { cpu, system, gpu, pump, vrm, other }

/// 风扇控制权状态。released 表示由系统 / BIOS 自动管理。
enum ControlOwnership { released, takeover }

/// 风扇曲线控制点。温度升序排列，输出为 0–100 百分比。
class ControlPoint {
  const ControlPoint(this.temperatureC, this.outputPercent);

  final double temperatureC;
  final double outputPercent;

  ControlPoint copyWith({double? temperatureC, double? outputPercent}) =>
      ControlPoint(temperatureC ?? this.temperatureC, outputPercent ?? this.outputPercent);

  @override
  String toString() => 'ControlPoint($temperatureC, $outputPercent)';
}

/// 分段线性风扇曲线。控制点数量限制为 2–5 个；低于或高于温度范围时钳制到端点输出。
class FanCurve {
  const FanCurve._(this.points);

  static const int minPoints = 2;
  static const int maxPoints = 5;

  final List<ControlPoint> points;

  factory FanCurve.create(Iterable<ControlPoint> raw) {
    final normalized = raw
        .map((p) => ControlPoint(p.temperatureC, p.outputPercent.clamp(0.0, 100.0).toDouble()))
        .toList()
      ..sort((a, b) => a.temperatureC.compareTo(b.temperatureC));

    if (normalized.length < minPoints || normalized.length > maxPoints) {
      throw ArgumentError('风扇曲线需要 $minPoints–$maxPoints 个控制点。');
    }

    for (var i = 0; i < normalized.length; i++) {
      final t = normalized[i].temperatureC;
      if (t.isNaN || t.isInfinite) {
        throw ArgumentError('控制点温度无效。');
      }
      if (i > 0 && t <= normalized[i - 1].temperatureC) {
        throw ArgumentError('控制点温度必须严格递增。');
      }
    }

    return FanCurve._(List.unmodifiable(normalized));
  }

  static FanCurve? tryCreate(Iterable<ControlPoint> raw) {
    try {
      return FanCurve.create(raw);
    } on ArgumentError {
      return null;
    }
  }

  double evaluate(double temperatureC) {
    if (points.isEmpty) return 0;
    if (temperatureC <= points.first.temperatureC) return points.first.outputPercent;
    final last = points.last;
    if (temperatureC >= last.temperatureC) return last.outputPercent;

    for (var i = 0; i < points.length - 1; i++) {
      final left = points[i];
      final right = points[i + 1];
      if (temperatureC >= left.temperatureC && temperatureC <= right.temperatureC) {
        final span = right.temperatureC - left.temperatureC;
        if (span <= 0) return right.outputPercent;
        return left.outputPercent + (right.outputPercent - left.outputPercent) * (temperatureC - left.temperatureC) / span;
      }
    }
    return last.outputPercent;
  }

  FanCurve withPoint(int index, ControlPoint point) {
    if (index < 0 || index >= points.length) throw RangeError.index(index, points);
    final copy = [...points];
    copy[index] = point;
    return FanCurve.create(copy);
  }

  FanCurve addPoint(ControlPoint point) {
    if (points.length >= maxPoints) {
      throw StateError('风扇曲线最多 $maxPoints 个控制点。');
    }
    return FanCurve.create([...points, point]);
  }

  FanCurve removePoint(int index) {
    if (points.length <= minPoints) {
      throw StateError('风扇曲线至少保留 $minPoints 个控制点。');
    }
    if (index < 0 || index >= points.length) throw RangeError.index(index, points);
    return FanCurve.create([...points]..removeAt(index));
  }

  List<List<double>> toJson() => points.map((p) => [p.temperatureC, p.outputPercent]).toList();

  static FanCurve fromJson(List<dynamic> json) => FanCurve.create(
        json.map((e) => ControlPoint((e[0] as num).toDouble(), (e[1] as num).toDouble())),
      );
}

/// 结果输出：统一表示为百分比以及可选的等效 RPM。
class FanOutput {
  const FanOutput({required this.percent, this.rpm, required this.isCurve, required this.isRpmUnit});

  final double percent;
  final double? rpm;
  final bool isCurve;
  final bool isRpmUnit;
}

class FanOutputResolver {
  static FanOutput resolve({
    required FanMode mode,
    double? temperatureC,
    required double manualPercent,
    required double manualRpm,
    required FanCurve curve,
    double? hardwareMaxRpm,
    double? hardwareMinRpm,
  }) {
    final maxRpm = hardwareMaxRpm != null && hardwareMaxRpm > 0 ? hardwareMaxRpm : null;
    final minRpm = (hardwareMinRpm != null && hardwareMinRpm >= 0 && maxRpm != null)
        ? math.min(hardwareMinRpm, maxRpm)
        : 0.0;
    final isCurve = mode.isCurve;
    final isRpmUnit = mode.usesRpm;

    double percent;
    double? rpm;

    switch (mode) {
      case FanMode.manualPercent:
        percent = manualPercent.clamp(0.0, 100.0).toDouble();
      case FanMode.manualRpm:
        if (maxRpm != null && maxRpm > minRpm) {
          final clamped = manualRpm.clamp(minRpm, maxRpm).toDouble();
          percent = ((clamped - minRpm) / (maxRpm - minRpm) * 100).clamp(0.0, 100.0).toDouble();
          rpm = clamped;
        } else {
          percent = maxRpm != null ? (manualRpm / maxRpm * 100).clamp(0.0, 100.0).toDouble() : 0;
          rpm = maxRpm != null ? manualRpm.clamp(0.0, maxRpm).toDouble() : 0;
        }
      case FanMode.curvePercent:
        percent = curve.evaluate(temperatureC ?? 0).clamp(0.0, 100.0).toDouble();
      case FanMode.curveRpm:
        percent = curve.evaluate(temperatureC ?? 0).clamp(0.0, 100.0).toDouble();
        rpm = maxRpm != null ? minRpm + percent / 100 * (maxRpm - minRpm) : null;
    }

    return FanOutput(percent: percent, rpm: rpm, isCurve: isCurve, isRpmUnit: isRpmUnit);
  }
}

class TemperatureSourceInfo {
  const TemperatureSourceInfo({
    required this.id,
    required this.name,
    required this.hardwareName,
    required this.hardwareType,
  });

  final String id;
  final String name;
  final String hardwareName;
  final String hardwareType;
}

class FanChannelInfo {
  const FanChannelInfo({
    required this.id,
    required this.name,
    required this.kind,
    required this.hardwareName,
    required this.channelLabel,
    required this.isWritable,
    this.hardwareMaxRpm,
    this.hardwareMinRpm,
    this.defaultTemperatureSourceId,
  });

  final String id;
  final String name;
  final FanKind kind;
  final String hardwareName;
  final String channelLabel;
  final bool isWritable;
  final double? hardwareMaxRpm;
  final double? hardwareMinRpm;
  final String? defaultTemperatureSourceId;
}

class FanChannelState {
  const FanChannelState({
    required this.channelId,
    required this.ownership,
    this.rpm,
    this.outputPercent,
  });

  final String channelId;
  final ControlOwnership ownership;
  final double? rpm;
  final double? outputPercent;
}

class HardwareSnapshot {
  const HardwareSnapshot({
    required this.timestamp,
    required this.temperatures,
    required this.fans,
  });

  final DateTime timestamp;
  final Map<String, double> temperatures;
  final Map<String, FanChannelState> fans;
}

class ControlOperationResult {
  const ControlOperationResult({required this.success, this.error, this.appliedPercent});

  final bool success;
  final String? error;
  final double? appliedPercent;

  static const ControlOperationResult ok = ControlOperationResult(success: true);

  factory ControlOperationResult.fail(String error) => ControlOperationResult(success: false, error: error);
}
