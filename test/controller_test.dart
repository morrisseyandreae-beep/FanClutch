import 'dart:io';

import 'package:fanclutch/core/models/fan_models.dart';
import 'package:fanclutch/data/profile_store.dart';
import 'package:fanclutch/data/settings_store.dart';
import 'package:fanclutch/state/app_controller.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('总开关接管/释放与单卡释放状态', () async {
    final tempDir = Directory.systemTemp.createTempSync('fanclutch_ctrl_');
    final store = SettingsStore(baseDirectory: tempDir.path);
    final controller = AppController(store: store);
    try {
      await controller.initialize();
      expect(controller.isReady, isTrue);
      expect(controller.fans.length, 3);
      expect(controller.masterOn, isFalse);
      expect(controller.fans.every((f) => !f.isTakeover), isTrue);

      await controller.toggleMaster();
      expect(controller.masterOn, isTrue);
      expect(controller.fans.every((f) => f.isTakeover), isTrue);

      final first = controller.fans.first;
      expect(await first.setTakeoverAsync(false), isTrue);
      expect(first.isTakeover, isFalse);
      expect(controller.masterOn, isTrue);

      await controller.toggleMaster();
      expect(controller.masterOn, isFalse);
      expect(controller.fans.every((f) => !f.isTakeover), isTrue);

      // 修改主题与设置后能持久化并在新控制器中恢复。
      controller.selectTheme('amber');
      controller.setDark(false);
      controller.setColorIntensity(0.4);
      controller.setTempRefreshMs(1500);
      final reloaded = store.load();
      expect(reloaded.themeId, 'amber');
      expect(reloaded.isDark, isFalse);
      expect(reloaded.colorIntensity, 0.4);
      expect(reloaded.tempRefreshMs, 1500);
    } finally {
      controller.dispose();
      try {
        tempDir.deleteSync(recursive: true);
      } catch (_) {}
    }
  });

  test('模式切换与曲线编辑更新输出', () async {
    final tempDir = Directory.systemTemp.createTempSync('fanclutch_ctrl2_');
    final store = SettingsStore(baseDirectory: tempDir.path);
    final controller = AppController(store: store);
    try {
      await controller.initialize();
      final cpu = controller.fans.firstWhere((f) => f.name == 'CPU Fan');
      expect(cpu.mode.isCurve, isTrue);
      expect(cpu.canUseRpm, isTrue);
      await cpu.setModeAsync(FanMode.manualPercent);
      expect(cpu.mode, FanMode.manualPercent);
      cpu.outputPercent = 73;
      expect(cpu.outputPercent, 73);
      await cpu.setModeAsync(FanMode.curveRpm);
      expect(cpu.outputText.endsWith('RPM'), isTrue);
      final curve = cpu.curve;
      cpu.setCurve(curve.withPoint(0, const ControlPoint(30, 40)));
      expect(cpu.curve.points.first.outputPercent, 40);
    } finally {
      controller.dispose();
      try {
        tempDir.deleteSync(recursive: true);
      } catch (_) {}
    }
  });

  test('新增设置项持久化并可恢复', () {
    final tempDir = Directory.systemTemp.createTempSync('fanclutch_settings_');
    final store = SettingsStore(baseDirectory: tempDir.path);
    final controller = AppController(store: store, profileStore: ProfileStore(directoryPath: tempDir.path));
    try {
      expect(controller.fontScale, 1.12);
      expect(controller.uiScale, 1.0);
      expect(controller.closeWindowAction, CloseWindowAction.tray);
      expect(controller.minimizeToTray, isTrue);
      expect(controller.trayTooltipDetailed, isTrue);
      expect(controller.trayAnimation, isTrue);

      controller.setFontScale(1.25);
      controller.setUiScale(0.9);
      controller.setCloseWindowAction(CloseWindowAction.exit);
      controller.setMinimizeToTray(false);
      controller.setTrayTooltipDetailed(false);
      controller.setShowSensorPills(false);
      controller.setStartupMinimized(true);
      controller.setAutoSaveOnExit(false);
      controller.setTrayAnimation(false);
      controller.setCalibrationConcurrency(4);

      final loaded = store.load();
      expect(loaded.fontScale, 1.25);
      expect(loaded.uiScale, 0.9);
      expect(loaded.closeWindowAction, CloseWindowAction.exit);
      expect(loaded.minimizeToTray, isFalse);
      expect(loaded.trayTooltipDetailed, isFalse);
      expect(loaded.trayAnimation, isFalse);
      expect(loaded.calibrationConcurrency, 4);

      final reloaded = AppController(store: store, profileStore: ProfileStore(directoryPath: tempDir.path));
      expect(reloaded.fontScale, 1.25);
      expect(reloaded.closeWindowAction, CloseWindowAction.exit);
      reloaded.dispose();
    } finally {
      controller.dispose();
      try {
        tempDir.deleteSync(recursive: true);
      } catch (_) {}
    }
  });

  test('群组归属唯一、统一 RPM 按成员上限收敛、接管与释放', () async {
    final tempDir = Directory.systemTemp.createTempSync('fanclutch_groups_');
    final store = SettingsStore(baseDirectory: tempDir.path);
    final controller = AppController(store: store, profileStore: ProfileStore(directoryPath: tempDir.path));
    try {
      await controller.initialize();
      controller.addGroup('进风组');
      final group = controller.groups.single;
      final first = controller.fans[0];
      final second = controller.fans[1];

      controller.addGroupMember(group.id, first.id);
      controller.addGroupMember(group.id, second.id);
      expect(controller.groupForFan(first.id)?.id, group.id);
      expect(controller.groupForFan(second.id)?.id, group.id);

      // 上限取成员最高上限，下限取成员最高下限（演示后端：1900/520 与 1400/480）。
      first.updateCalibration(520, 1900);
      second.updateCalibration(480, 1400);
      final range = controller.groupRpmRange(group.id);
      expect(range.max, 1900);
      expect(range.min, 520);

      controller.setGroupManualRpm(group.id, 1600);
      expect(first.mode, FanMode.manualRpm);
      expect(second.mode, FanMode.manualRpm);
      expect(first.manualRpm, 1600);
      // 第二台风扇最高只到 1400：设定 1600 时收敛到自身 1400。
      expect(second.manualRpm, 1400);

      await controller.toggleGroupTakeover(group.id);
      expect(first.isTakeover, isTrue);
      expect(second.isTakeover, isTrue);
      await controller.toggleGroupTakeover(group.id);
      expect(first.isTakeover, isFalse);
      expect(second.isTakeover, isFalse);

      expect(store.load().groups.single.memberIds, contains(first.id));
    } finally {
      controller.dispose();
      try {
        tempDir.deleteSync(recursive: true);
      } catch (_) {}
    }
  });

  test('配置档案保存、套用与删除不自动接管', () async {
    final tempDir = Directory.systemTemp.createTempSync('fanclutch_profiles_');
    final store = SettingsStore(baseDirectory: tempDir.path);
    final profileStore = ProfileStore(directoryPath: tempDir.path);
    final controller = AppController(store: store, profileStore: profileStore);
    try {
      await controller.initialize();
      final fan = controller.fans.first;
      await fan.setModeAsync(FanMode.manualPercent);
      fan.outputPercent = 66;
      controller.saveProfile(name: '静音', asNew: true);
      expect(controller.profiles.length, 1);
      expect(controller.activeProfileId, isNotNull);

      fan.outputPercent = 20;
      controller.applyProfile(controller.activeProfileId!);
      expect(fan.resolveOutput().percent, closeTo(66.0, 0.01));
      expect(controller.masterOn, isFalse);
      expect(fan.isTakeover, isFalse);

      controller.selectTheme('amber');
      controller.autoSaveActiveProfile();
      expect(profileStore.load().single.themeId, 'amber');

      controller.deleteProfile(controller.activeProfileId!);
      expect(controller.profiles, isEmpty);
      expect(store.load().activeProfileId, isNull);
    } finally {
      controller.dispose();
      try {
        tempDir.deleteSync(recursive: true);
      } catch (_) {}
    }
  });
}
