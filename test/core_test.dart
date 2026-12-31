import 'package:fanclutch/core/models/fan_models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('FanCurve', () {
    test('分段线性插值与端点钳制', () {
      final curve = FanCurve.create(const [
        ControlPoint(30, 20),
        ControlPoint(50, 60),
        ControlPoint(80, 100),
      ]);
      expect(curve.evaluate(0), 20);
      expect(curve.evaluate(30), 20);
      expect(curve.evaluate(40), 40);
      expect(curve.evaluate(50), 60);
      expect(curve.evaluate(65), 80);
      expect(curve.evaluate(100), 100);
    });

    test('控制点数量限制 2-5 且温度严格递增', () {
      expect(() => FanCurve.create(const [ControlPoint(30, 20)]), throwsArgumentError);
      expect(
        () => FanCurve.create(const [
          ControlPoint(30, 20),
          ControlPoint(30, 40),
        ]),
        throwsArgumentError,
      );
      expect(
        () => FanCurve.create(const [
          ControlPoint(10, 10),
          ControlPoint(20, 20),
          ControlPoint(30, 30),
          ControlPoint(40, 40),
          ControlPoint(50, 50),
          ControlPoint(60, 60),
        ]),
        throwsArgumentError,
      );
      final curve = FanCurve.create(const [ControlPoint(30, 20), ControlPoint(50, 60)]);
      expect(() => curve.removePoint(0), throwsStateError);
      expect(curve.addPoint(const ControlPoint(70, 80)).points.length, 3);
    });
  });

  group('FanOutputResolver', () {
    final curve = FanCurve.create(const [ControlPoint(30, 20), ControlPoint(70, 80)]);

    test('手动百分比与曲线百分比', () {
      final manual = FanOutputResolver.resolve(
        mode: FanMode.manualPercent,
        manualPercent: 140,
        manualRpm: 0,
        curve: curve,
      );
      expect(manual.percent, 100);
      expect(manual.isRpmUnit, isFalse);

      final curveOut = FanOutputResolver.resolve(
        mode: FanMode.curvePercent,
        temperatureC: 50,
        manualPercent: 0,
        manualRpm: 0,
        curve: curve,
      );
      expect(curveOut.percent, 50);
    });

    test('RPM 模式按校准上下限映射', () {
      final manualRpm = FanOutputResolver.resolve(
        mode: FanMode.manualRpm,
        manualPercent: 0,
        manualRpm: 1200,
        curve: curve,
        hardwareMaxRpm: 2000,
        hardwareMinRpm: 400,
      );
      expect(manualRpm.percent, closeTo(50, 0.001));
      expect(manualRpm.rpm, 1200);

      final curveRpm = FanOutputResolver.resolve(
        mode: FanMode.curveRpm,
        temperatureC: 70,
        manualPercent: 0,
        manualRpm: 0,
        curve: curve,
        hardwareMaxRpm: 2000,
        hardwareMinRpm: 400,
      );
      expect(curveRpm.percent, 80);
      expect(curveRpm.rpm, closeTo(1680, 0.001));
    });
  });
}
