// 真实硬件无头测试：默认跳过，只有设置环境变量 FANCLUTCH_LIVE=1 时运行。
// 运行方式（管理员终端）：
//   set FANCLUTCH_LIVE=1 && flutter test test/hardware_live_test.dart -r expanded
// 该测试会真实接管风扇（避开 CPU Fan 通道，优先 System Fan #1 与 GPU Fan 1），
// 使用临时目录保存设置/档案/校准副本，不改动 %APPDATA%\FanClutch 下的用户数据；
// 每个用例结束都会释放全部接管。
import 'dart:io';

import 'package:fanclutch/core/models/fan_models.dart';
import 'package:fanclutch/data/calibration_store.dart';
import 'package:fanclutch/data/profile_store.dart';
import 'package:fanclutch/data/settings_store.dart';
import 'package:fanclutch/services/bridge_hardware_backend.dart';
import 'package:fanclutch/state/app_controller.dart';
import 'package:fanclutch/state/fan_controller.dart';
import 'package:flutter_test/flutter_test.dart';

final bool _live = Platform.environment['FANCLUTCH_LIVE'] == '1';

late Directory _tempDir;
late BridgeHardwareBackend _backend;
late AppController _controller;

void _log(String message) {
  // ignore: avoid_print
  print('[LIVE] $message');
}

Future<HardwareSnapshot> _read() => _backend.read();

/// 轮询直到硬件读取到的软件百分比落在 [expected]±[tolerance] 且归属为接管。
Future<HardwareSnapshot> _waitPercent(
  String channelId,
  double expected, {
  double tolerance = 0.8,
  Duration timeout = const Duration(seconds: 5),
}) async {
  final watch = Stopwatch()..start();
  HardwareSnapshot? last;
  while (watch.elapsedMilliseconds < timeout.inMilliseconds) {
    last = await _read();
    final state = last.fans[channelId];
    if (state != null &&
        state.ownership == ControlOwnership.takeover &&
        state.outputPercent != null &&
        (state.outputPercent! - expected).abs() <= tolerance) {
      return last;
    }
    await Future<void>.delayed(const Duration(milliseconds: 200));
  }
  final state = last?.fans[channelId];
  fail('通道 $channelId 期望软件输出 ${expected.toStringAsFixed(2)}%±$tolerance，'
      '实际 ownership=${state?.ownership} percent=${state?.outputPercent}');
}

/// 轮询直到转速连续两次变化小于 [stableDelta] 或超时，返回最后一次读数。
Future<({double rpm, double percent})> _waitRpmStable(String channelId, {Duration timeout = const Duration(seconds: 7), double stableDelta = 20}) async {
  final watch = Stopwatch()..start();
  double? previous;
  double? rpm;
  double? percent;
  while (watch.elapsedMilliseconds < timeout.inMilliseconds) {
    final snapshot = await _read();
    final state = snapshot.fans[channelId]!;
    final current = state.rpm ?? 0;
    rpm = current;
    percent = state.outputPercent ?? 0;
    if (previous != null && (current - previous).abs() <= stableDelta) {
      return (rpm: current, percent: percent);
    }
    previous = current;
    await Future<void>.delayed(const Duration(milliseconds: 400));
  }
  return (rpm: rpm ?? 0, percent: percent ?? 0);
}

/// 检查硬件归属已回到系统/BIOS 自动管理。
Future<void> _expectReleased(String channelId) async {
  final snapshot = await _read();
  final state = snapshot.fans[channelId]!;
  expect(state.ownership, ControlOwnership.released, reason: '通道 $channelId 应已释放回系统管理');
}

Future<void> _releaseAll() async {
  for (final fan in _controller.fans) {
    if (fan.isTakeover) {
      try {
        await fan.setTakeoverAsync(false);
      } catch (_) {}
    }
  }
  try {
    await _backend.releaseAll();
  } catch (_) {}
}

void main() {
  if (!_live) {
    test('真实硬件测试默认跳过（设置 FANCLUTCH_LIVE=1 后运行）', () {});
    return;
  }

  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    _tempDir = Directory.systemTemp.createTempSync('fanclutch_live_');
    // 复用用户已校准的真实转速区间（仅复制到临时目录，不改用户数据）。
    final appData = Platform.environment['APPDATA'];
    if (appData != null) {
      final source = File('$appData\\FanClutch\\calibrations.json');
      if (source.existsSync()) {
        source.copySync('${_tempDir.path}\\calibrations.json');
      }
    }
    _backend = BridgeHardwareBackend(workingDirectory: _tempDir.path);
    _controller = AppController(
      backend: _backend,
      store: SettingsStore(baseDirectory: _tempDir.path),
      profileStore: ProfileStore(directoryPath: _tempDir.path),
      calibrationStore: CalibrationStore(directoryPath: _tempDir.path),
    );
    await _controller.initialize();
    expect(_controller.isReady, isTrue, reason: '硬件桥初始化失败：${_controller.backendError ?? _backend.lastError}');
    _log('硬件桥就绪，通道 ${_controller.fans.length} 个：');
    for (final fan in _controller.fans) {
      _log('  ${fan.name} | id=${fan.id} | 可写=${fan.isWritable} | 区间=${fan.effectiveMinRpm}..${fan.effectiveMaxRpm} | 默认模式=${fan.mode.name}');
    }
  });

  tearDown(() async {
    await _releaseAll();
  });

  tearDownAll(() async {
    await _releaseAll();
    // 先取消 tick 定时器（releaseForExit 会取消），再 dispose 关闭硬件桥，
    // 避免关闭桥期间在途的刷新读取失败而触发 showMessage/notifyListeners 时控制器已销毁。
    await _controller.releaseForExit();
    _controller.dispose();
    await Future<void>.delayed(const Duration(milliseconds: 800));
    try {
      _tempDir.deleteSync(recursive: true);
    } catch (_) {}
  });

  FanController sysFan() => _controller.fans.firstWhere((f) => f.name.contains('System Fan #1'));
  FanController gpuFan() => _controller.fans.firstWhere((f) => f.name.contains('GPU Fan 1'));

  test('1. 手动百分比：未接管不写硬件，接管后百分比生效且转速跟随', () async {
    final fan = sysFan();
    final id = fan.id;
    await fan.setModeAsync(FanMode.manualPercent);
    expect(fan.mode, FanMode.manualPercent);

    // 未接管时改设定，不应写硬件。
    fan.outputPercent = 90;
    await Future<void>.delayed(const Duration(milliseconds: 400));
    await _expectReleased(id);

    expect(await fan.setTakeoverAsync(true), isTrue);
    expect(fan.isTakeover, isTrue);
    expect(fan.liveRpm, isNotNull, reason: '需要先有转速读数');

    // 90%
    fan.outputPercent = 90;
    await _waitPercent(id, 90);
    final high = await _waitRpmStable(id);
    _log('手动 90%：硬件 percent=${high.percent} rpm=${high.rpm}');

    // 30%
    fan.outputPercent = 30;
    await _waitPercent(id, 30);
    final low = await _waitRpmStable(id);
    _log('手动 30%：硬件 percent=${low.percent} rpm=${low.rpm}');

    expect(high.rpm, greaterThan(low.rpm + 50), reason: '90% 转速应明显高于 30%');

    // 释放后硬件回到自动管理。
    expect(await fan.setTakeoverAsync(false), isTrue);
    expect(fan.isTakeover, isFalse);
    await _expectReleased(id);
    _log('手动百分比：释放成功');
  }, timeout: const Timeout(Duration(minutes: 2)));

  test('2. 手动 RPM：目标转速换算百分比、上下限收敛、转速跟随', () async {
    final fan = sysFan();
    final id = fan.id;
    expect(fan.canUseRpm, isTrue, reason: 'System Fan #1 应已加载校准区间');
    final min = fan.effectiveMinRpm;
    final max = fan.effectiveMaxRpm;
    _log('校准区间 min=$min max=$max');

    await fan.setModeAsync(FanMode.manualRpm);
    expect(fan.mode, FanMode.manualRpm);
    expect(await fan.setTakeoverAsync(true), isTrue);
    expect(fan.isTakeover, isTrue);

    // 低目标：区间 25%
    final targetLow = (min + 0.25 * (max - min)).roundToDouble();
    fan.manualRpm = targetLow;
    final expectedLowPercent = (targetLow - min) / (max - min) * 100;
    expect(fan.resolveOutput().rpm, targetLow);
    expect(fan.outputText.endsWith('RPM'), isTrue);
    _log('目标 $targetLow RPM -> 期望 ${expectedLowPercent.toStringAsFixed(2)}%（输出文字 ${fan.outputText}）');
    await _waitPercent(id, expectedLowPercent);
    final low = await _waitRpmStable(id);
    _log('实测 percent=${low.percent} rpm=${low.rpm}');

    // 高目标：区间 80%
    final targetHigh = (min + 0.80 * (max - min)).roundToDouble();
    fan.manualRpm = targetHigh;
    final expectedHighPercent = (targetHigh - min) / (max - min) * 100;
    await _waitPercent(id, expectedHighPercent);
    final high = await _waitRpmStable(id);
    _log('目标 $targetHigh RPM -> 期望 ${expectedHighPercent.toStringAsFixed(2)}%，实测 percent=${high.percent} rpm=${high.rpm}');

    expect(high.rpm, greaterThan(low.rpm + 80), reason: '80% 目标转速应明显高于 25%');

    // 越界收敛：超高->max；超低->min。
    fan.manualRpm = max + 5000;
    expect(fan.manualRpm, max, reason: '超过上限应收敛到通道最大转速');
    await _waitPercent(id, 100);
    fan.manualRpm = min - 500;
    expect(fan.manualRpm, min, reason: '低于下限应收敛到通道最小转速');
    await _waitPercent(id, 0);
    _log('越界收敛到 [$min, $max] 并写入 100%/0% 成功');

    // 回到中间值，释放。
    fan.manualRpm = (min + 0.5 * (max - min)).roundToDouble();
    await _waitPercent(id, 50, tolerance: 1.0);
    expect(await fan.setTakeoverAsync(false), isTrue);
    await _expectReleased(id);
    _log('手动 RPM：释放成功');
  }, timeout: const Timeout(Duration(minutes: 2)));

  test('3. 曲线功能：curvePercent / curveRpm 输出随曲线与温度变化并真实写入', () async {
    final fan = sysFan();
    final id = fan.id;
    // 固定到 System 温度源，便于计算期望值。
    final source = fan.temperatureSourcesList.firstWhere(
      (s) => s.id == '/lpc/it8686e/0/temperature/0',
      orElse: () => fan.temperatureSourcesList.first,
    );
    fan.selectTemperatureSource(source);
    await Future<void>.delayed(const Duration(milliseconds: 700));

    final curveHigh = FanCurve.create(const [ControlPoint(0, 20), ControlPoint(50, 90)]);
    fan.setCurve(curveHigh);
    await fan.setModeAsync(FanMode.curvePercent);
    expect(fan.mode, FanMode.curvePercent);
    expect(await fan.setTakeoverAsync(true), isTrue);

    // 等待硬件百分比与曲线按当前温度算出的期望一致。
    final watch = Stopwatch()..start();
    HardwareSnapshot? snapshot;
    var matched = false;
    while (watch.elapsedMilliseconds < 5000) {
      snapshot = await _read();
      final temp = snapshot.temperatures[source.id];
      final expected = curveHigh.evaluate(temp ?? 0);
      final actual = snapshot.fans[id]?.outputPercent;
      if (temp != null && actual != null && (actual - expected).abs() <= 1.0) {
        matched = true;
        _log('曲线1 温度=${temp.toStringAsFixed(2)}°C 期望=${expected.toStringAsFixed(2)}% 硬件=$actual%');
        break;
      }
      await Future<void>.delayed(const Duration(milliseconds: 200));
    }
    expect(matched, isTrue, reason: 'curvePercent 写入百分比未跟随曲线期望值');

    final temp1 = snapshot!.temperatures[source.id]!;
    final firstHigh = await _waitRpmStable(id);
    _log('曲线1 稳定 rpm=${firstHigh.rpm} percent=${firstHigh.percent}');

    // 改曲线：大幅降低输出，验证新曲线被重新写入。
    final curveLow = FanCurve.create(const [ControlPoint(0, 25), ControlPoint(50, 35)]);
    fan.setCurve(curveLow);
    final watch2 = Stopwatch()..start();
    var matchedLow = false;
    while (watch2.elapsedMilliseconds < 5000) {
      snapshot = await _read();
      final temp = snapshot.temperatures[source.id];
      final expected = curveLow.evaluate(temp ?? 0);
      final actual = snapshot.fans[id]?.outputPercent;
      if (temp != null && actual != null && (actual - expected).abs() <= 1.0) {
        matchedLow = true;
        _log('曲线2 温度=${temp.toStringAsFixed(2)}°C 期望=${expected.toStringAsFixed(2)}% 硬件=$actual%');
        break;
      }
      await Future<void>.delayed(const Duration(milliseconds: 200));
    }
    expect(matchedLow, isTrue, reason: '修改曲线后的输出未生效');
    final lowRpm = await _waitRpmStable(id);
    _log('曲线2 稳定 rpm=${lowRpm.rpm} percent=${lowRpm.percent}');
    expect(firstHigh.rpm, greaterThan(lowRpm.rpm + 30), reason: '降低曲线输出后转速应下降');

    // curveRpm：百分比仍按曲线，输出文字/RPM 目标按校准区间换算。
    final curveMid = FanCurve.create(const [ControlPoint(0, 80), ControlPoint(50, 80)]);
    fan.setCurve(curveMid);
    await fan.setModeAsync(FanMode.curveRpm);
    expect(fan.mode, FanMode.curveRpm);
    expect(fan.isRpmUnit, isTrue);
    expect(fan.outputText.endsWith('RPM'), isTrue);
    _log('curveRpm 输出文字=${fan.outputText} 换算RPM=${fan.resolveOutput().rpm}');

    final watch3 = Stopwatch()..start();
    var matchedRpm = false;
    while (watch3.elapsedMilliseconds < 6000) {
      snapshot = await _read();
      final temp = snapshot.temperatures[source.id];
      final expected = curveMid.evaluate(temp ?? 0);
      final actual = snapshot.fans[id]?.outputPercent;
      if (temp != null && actual != null && (actual - expected).abs() <= 1.0) {
        matchedRpm = true;
        _log('curveRpm 温度=${temp.toStringAsFixed(2)}°C 期望=${expected.toStringAsFixed(2)}% 硬件=$actual%');
        break;
      }
      await Future<void>.delayed(const Duration(milliseconds: 200));
    }
    expect(matchedRpm, isTrue, reason: 'curveRpm 写入百分比未跟随曲线');
    final midRpm = await _waitRpmStable(id);
    _log('curveRpm(x)=80% 稳定 rpm=${midRpm.rpm} percent=${midRpm.percent}');
    expect(midRpm.rpm, greaterThan(lowRpm.rpm + 30), reason: 'curveRpm 提高到 80% 后转速应上升');
    expect(fan.resolveOutput().rpm, closeTo(fan.effectiveMinRpm + 0.8 * (fan.effectiveMaxRpm - fan.effectiveMinRpm), 0.01));

    expect(await fan.setTakeoverAsync(false), isTrue);
    await _expectReleased(id);
    _log('曲线功能：释放成功（曲线1 温度 $temp1°C）');
  }, timeout: const Timeout(Duration(minutes: 2)));

  test('4. 群组卡片冲突：成员唯一归属、加入群组切到手动RPM、删除群组不残留', () async {
    final sf = sysFan();
    final gf = gpuFan();
    final cpu = _controller.fans.firstWhere((f) => f.name.contains('CPU Fan'));

    _controller.addGroup('A组');
    _controller.addGroup('B组');
    final groupA = _controller.groups.firstWhere((g) => g.name == 'A组');
    final groupB = _controller.groups.firstWhere((g) => g.name == 'B组');

    // 初始无归属。
    expect(_controller.groupForFan(sf.id), isNull);

    _controller.addGroupMember(groupA.id, sf.id);
    _controller.addGroupMember(groupA.id, gf.id);
    expect(groupA.memberIds.toSet(), {sf.id, gf.id});
    expect(sf.mode, FanMode.manualRpm, reason: '加入群组后成员应切到手动 RPM 模式');
    expect(gf.mode, FanMode.manualRpm);

    // 同一风扇加入 B 组，应从 A 组移除（唯一归属）。
    _controller.addGroupMember(groupB.id, sf.id);
    expect(_controller.groupForFan(sf.id)?.id, groupB.id);
    expect(groupA.memberIds, isNot(contains(sf.id)));
    expect(groupA.memberIds, contains(gf.id));
    expect(groupB.memberIds, [sf.id]);

    // 两组合并：GPU 也加入 B，A 变空。
    _controller.addGroupMember(groupB.id, gf.id);
    expect(groupA.memberIds, isEmpty);
    expect(groupB.memberIds.toSet(), {sf.id, gf.id});

    // 不属于任何群组的 CPU 卡不受影响。
    expect(_controller.groupForFan(cpu.id), isNull);
    expect(cpu.mode, FanMode.curvePercent);
    expect(cpu.isTakeover, isFalse);

    // 删除 B 组后，成员脱离群组。
    _controller.deleteGroup(groupB.id);
    expect(_controller.groupForFan(sf.id), isNull);
    expect(_controller.groupForFan(gf.id), isNull);
    _controller.deleteGroup(groupA.id);
    expect(_controller.groups, isEmpty);
    _log('群组归属唯一 / 成员模式切换 / 删除清理：通过');
  }, timeout: const Timeout(Duration(minutes: 1)));

  test('5. 群组 RPM 下发与接管：成员按自身区间收敛、真实硬件生效、冲突迁移生效', () async {
    final sf = sysFan();
    final gf = gpuFan();
    final cpu = _controller.fans.firstWhere((f) => f.name.contains('CPU Fan'));

    _controller.addGroup('G组');
    final group = _controller.groups.firstWhere((g) => g.name == 'G组');
    _controller.addGroupMember(group.id, sf.id);
    _controller.addGroupMember(group.id, gf.id);

    final range = _controller.groupRpmRange(group.id);
    _log('群组范围 min=${range.min} max=${range.max}（成员 ${sf.name}:${sf.effectiveMinRpm}..${sf.effectiveMaxRpm}, ${gf.name}:${gf.effectiveMinRpm}..${gf.effectiveMaxRpm}）');
    expect(range.min, [sf.effectiveMinRpm, gf.effectiveMinRpm].reduce((a, b) => a > b ? a : b));
    expect(range.max, [sf.effectiveMaxRpm, gf.effectiveMaxRpm].reduce((a, b) => a > b ? a : b));

    _controller.setGroupManualRpm(group.id, 1200);
    expect(_controller.groupManualRpm(group.id), 1200);
    expect(sf.manualRpm, 1200);
    expect(gf.manualRpm, 1200, reason: 'GPU 区间覆盖 1200，成员目标应为 1200');
    expect(sf.mode, FanMode.manualRpm);
    expect(gf.mode, FanMode.manualRpm);

    // 群组接管。
    expect(await _controller.toggleGroupTakeover(group.id), isTrue);
    expect(sf.isTakeover, isTrue);
    expect(gf.isTakeover, isTrue);
    expect(_controller.masterOn, isTrue);

    double pctOf(FanController fan, double rpm) => (rpm - fan.effectiveMinRpm) / (fan.effectiveMaxRpm - fan.effectiveMinRpm) * 100;
    final sfPct1 = pctOf(sf, 1200);
    final gfPct1 = pctOf(gf, 1200);
    _log('1200 RPM -> 期望 SF=${sfPct1.toStringAsFixed(2)}% GF=${gfPct1.toStringAsFixed(2)}%');
    await _waitPercent(sf.id, sfPct1);
    await _waitPercent(gf.id, gfPct1);
    final sfRpm1 = await _waitRpmStable(sf.id);
    final gfRpm1 = await _waitRpmStable(gf.id);
    _log('1200 RPM 实测 SF percent=${sfRpm1.percent} rpm=${sfRpm1.rpm}（目标1200）; GF percent=${gfRpm1.percent} rpm=${gfRpm1.rpm}（目标1200）');
    expect(sfRpm1.rpm, greaterThan(0));
    expect(gfRpm1.rpm, greaterThan(0));

    // 提高群组目标，验证两台成员真实跟随。
    _controller.setGroupManualRpm(group.id, 1500);
    expect(sf.manualRpm, 1500);
    expect(gf.manualRpm, 1500);
    final sfPct2 = pctOf(sf, 1500);
    final gfPct2 = pctOf(gf, 1500);
    _log('1500 RPM -> 期望 SF=${sfPct2.toStringAsFixed(2)}% GF=${gfPct2.toStringAsFixed(2)}%');
    await _waitPercent(sf.id, sfPct2);
    await _waitPercent(gf.id, gfPct2);
    final sfRpm2 = await _waitRpmStable(sf.id);
    final gfRpm2 = await _waitRpmStable(gf.id);
    _log('1500 RPM 实测 SF percent=${sfRpm2.percent} rpm=${sfRpm2.rpm}; GF percent=${gfRpm2.percent} rpm=${gfRpm2.rpm}');
    expect(sfRpm2.rpm, greaterThan(sfRpm1.rpm + 30), reason: '1500 时 System 风扇转速应上升');
    expect(gfRpm2.rpm, greaterThan(gfRpm1.rpm + 30), reason: '1500 时 GPU 风扇转速应上升');

    // 未加入群组的 CPU 卡不受群组接管影响（不碰 CPU 通道，避免与正在运行的 app 冲突）。
    expect(cpu.isTakeover, isFalse);
    expect(cpu.manualRpm, isNot(1500));

    // 群组冲突：接管期间把 SF 移到另一个群组，新群组目标应立刻作用于硬件。
    _controller.addGroup('H组');
    final groupH = _controller.groups.firstWhere((g) => g.name == 'H组');
    _controller.addGroupMember(groupH.id, sf.id);
    expect(_controller.groupForFan(sf.id)?.id, groupH.id);
    expect(group.memberIds, [gf.id]);
    final hRange = _controller.groupRpmRange(groupH.id);
    final hTarget = _controller.groupManualRpm(groupH.id);
    _log('移入 H 组：范围 ${hRange.min}..${hRange.max}，默认目标 $hTarget');
    expect(sf.mode, FanMode.manualRpm);
    final hPct = pctOf(sf, hTarget);
    await _waitPercent(sf.id, hPct);

    // 释放群组 G（只剩 GPU）以及单卡释放 SF。
    expect(await _controller.toggleGroupTakeover(group.id), isTrue);
    expect(gf.isTakeover, isFalse);
    await _expectReleased(gf.id);
    expect(await sf.setTakeoverAsync(false), isTrue);
    await _expectReleased(sf.id);
    expect(_controller.masterOn, isFalse);

    _controller.deleteGroup(groupH.id);
    _controller.deleteGroup(group.id);
    expect(_controller.groups, isEmpty);
    _log('群组 RPM 下发、接管、跨组迁移与释放：全部通过');
  }, timeout: const Timeout(Duration(minutes: 2)));
}
