import 'dart:io';

import 'package:fanclutch/app.dart';
import 'package:fanclutch/data/settings_store.dart';
import 'package:fanclutch/services/error_boundary.dart';
import 'package:fanclutch/state/app_controller.dart';
import 'package:fanclutch/ui/widgets/group_fan_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('控制台可渲染并展示风扇卡片与总开关', (tester) async {
    tester.view.physicalSize = const Size(1200, 740);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final tempDir = Directory.systemTemp.createTempSync('fanclutch_test_');
    addTearDown(() {
      try {
        tempDir.deleteSync(recursive: true);
      } catch (_) {}
    });

    final controller = AppController(store: SettingsStore(baseDirectory: tempDir.path));

    await tester.pumpWidget(FanClutchApp(controller: controller));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(seconds: 1));

    expect(find.text('风扇控制'), findsOneWidget);
    expect(find.text('总接管'), findsOneWidget);
    expect(find.text('CPU Fan'), findsOneWidget);
    expect(find.text('System Fan #1'), findsOneWidget);
    expect(find.text('NVIDIA GeForce RTX 2070 Fan'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(const SizedBox.shrink());
    controller.dispose();
    await tester.pump();
  });

  testWidgets('设置、群组、档案页可渲染核心控件', (tester) async {
    tester.view.physicalSize = const Size(1200, 740);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final tempDir = Directory.systemTemp.createTempSync('fanclutch_pages_');
    addTearDown(() {
      try {
        tempDir.deleteSync(recursive: true);
      } catch (_) {}
    });
    final controller = AppController(store: SettingsStore(baseDirectory: tempDir.path));

    await tester.pumpWidget(FanClutchApp(controller: controller));
    await tester.pump(const Duration(milliseconds: 300));

    controller.setNavIndex(4);
    await tester.pump();
    expect(find.text('字体大小'), findsOneWidget);
    expect(find.text('页面缩放'), findsOneWidget);
    expect(find.text('主题与配色'), findsOneWidget);
    await tester.tap(find.text('窗口与托盘'));
    await tester.pump();
    expect(find.text('关闭主窗口时'), findsOneWidget);
    expect(find.text('托盘图标动画'), findsOneWidget);
    await tester.tap(find.text('系统'));
    await tester.pump();
    expect(find.text('开机自启动'), findsOneWidget);
    expect(find.text('PawnIO 驱动'), findsOneWidget);

    controller.setNavIndex(1);
    await tester.pump();
    expect(find.text('新建群组'), findsOneWidget);
    await tester.tap(find.text('新建群组'));
    await tester.pump();
    expect(find.text('群组名称'), findsOneWidget);
    await tester.tap(find.text('取消'));
    await tester.pump();

    controller.setNavIndex(3);
    await tester.pump();
    expect(find.text('配置档案'), findsWidgets);
    expect(find.text('另存为新档案'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(const SizedBox.shrink());
    controller.dispose();
    await tester.pump();
  });

  // 回归：弹窗退出动画期间不得释放 TextEditingController，否则会抛出
  // "used after being disposed" 并导致 Overlay 重建失败。覆盖群组增删改全流程。
  testWidgets('群组新建、重命名、加成员、删除全程不产生异常', (tester) async {
    tester.view.physicalSize = const Size(1200, 740);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final tempDir = Directory.systemTemp.createTempSync('fanclutch_groups_ui_');
    addTearDown(() {
      try {
        tempDir.deleteSync(recursive: true);
      } catch (_) {}
    });
    final controller = AppController(store: SettingsStore(baseDirectory: tempDir.path));

    await tester.pumpWidget(FanClutchApp(controller: controller));
    await tester.pump(const Duration(milliseconds: 400));
    controller.setNavIndex(1);
    await tester.pump();

    // 新建群组
    await tester.tap(find.text('新建群组'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.enterText(find.byType(TextField), '机箱进风');
    await tester.pump();
    await tester.tap(find.text('创建'));
    await tester.pump();
    expect(tester.takeException(), isNull);
    await tester.pump(const Duration(milliseconds: 500));
    expect(tester.takeException(), isNull);
    expect(controller.groups.length, 1);
    expect(find.text('机箱进风'), findsOneWidget);

    // 重命名
    await tester.tap(find.byIcon(Icons.more_vert));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('重命名'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.enterText(find.byType(TextField), '机箱出风');
    await tester.pump();
    await tester.tap(find.text('保存'));
    await tester.pump();
    expect(tester.takeException(), isNull);
    await tester.pump(const Duration(milliseconds: 500));
    expect(tester.takeException(), isNull);
    expect(controller.groups.single.name, '机箱出风');

    // 添加成员
    await tester.tap(find.text('添加成员'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('CPU Fan').last);
    await tester.pump();
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('完成'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(tester.takeException(), isNull);
    expect(controller.groups.single.memberIds, isNotEmpty);

    // 删除群组
    await tester.tap(find.byIcon(Icons.more_vert));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('删除群组'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(tester.takeException(), isNull);
    expect(controller.groups, isEmpty);

    await tester.pumpWidget(const SizedBox.shrink());
    controller.dispose();
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  // 回归：档案另存为 / 重命名弹窗在退出动画期间不得释放 TextEditingController。
  testWidgets('档案另存为与重命名全程不产生异常', (tester) async {
    tester.view.physicalSize = const Size(1200, 740);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final tempDir = Directory.systemTemp.createTempSync('fanclutch_profiles_ui_');
    addTearDown(() {
      try {
        tempDir.deleteSync(recursive: true);
      } catch (_) {}
    });
    final controller = AppController(store: SettingsStore(baseDirectory: tempDir.path));

    await tester.pumpWidget(FanClutchApp(controller: controller));
    await tester.pump(const Duration(milliseconds: 400));
    controller.setNavIndex(3);
    await tester.pump();

    await tester.tap(find.text('另存为新档案'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.enterText(find.byType(TextField), '游戏配置');
    await tester.pump();
    await tester.tap(find.text('保存'));
    await tester.pump();
    expect(tester.takeException(), isNull);
    await tester.pump(const Duration(milliseconds: 500));
    expect(tester.takeException(), isNull);
    expect(controller.profiles.length, 1);
    expect(controller.profiles.single.name, '游戏配置');

    await tester.tap(find.byIcon(Icons.more_vert).last);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('重命名'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.enterText(find.byType(TextField), '日常配置');
    await tester.pump();
    await tester.tap(find.text('保存'));
    await tester.pump();
    expect(tester.takeException(), isNull);
    await tester.pump(const Duration(milliseconds: 500));
    expect(tester.takeException(), isNull);
    expect(controller.profiles.single.name, '日常配置');

    await tester.pumpWidget(const SizedBox.shrink());
    controller.dispose();
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  testWidgets('接管开关使用设置页同款 Switch，群组卡片与群组页只有不可点的手动 RPM 提示', (tester) async {
    tester.view.physicalSize = const Size(1200, 740);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final tempDir = Directory.systemTemp.createTempSync('fanclutch_capsule_ui_');
    addTearDown(() {
      try {
        tempDir.deleteSync(recursive: true);
      } catch (_) {}
    });
    final controller = AppController(store: SettingsStore(baseDirectory: tempDir.path));

    await tester.pumpWidget(FanClutchApp(controller: controller));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(seconds: 1));

    // 风扇卡：接管开关为 Material 3 内置 Switch。
    expect(find.byType(Switch), findsWidgets);
    expect(find.text('接管'), findsNothing);
    expect(find.text('释放'), findsNothing);
    expect(find.text('已接管'), findsNothing);
    expect(find.text('未接管'), findsNothing);
    expect(tester.takeException(), isNull);

    controller.addGroup('进风');
    final group = controller.groups.single;
    controller.addGroupMember(group.id, controller.fans.first.id);
    controller.setNavIndex(1);
    await tester.pump();

    expect(find.byType(Switch), findsOneWidget);
    expect(find.text('接管'), findsNothing);
    expect(find.text('释放'), findsNothing);
    expect(find.text('接管群组'), findsNothing);
    expect(find.text('释放群组'), findsNothing);
    expect(find.text('手动 RPM'), findsOneWidget);
    expect(tester.takeException(), isNull);

    // 控制台群组卡片：仅显示不可点击的手动 RPM 提示。
    controller.setNavIndex(0);
    await tester.pump();
    await tester.tap(find.text('进风').first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    final groupCard = find.byType(GroupFanCard);
    expect(groupCard, findsOneWidget);
    expect(find.descendant(of: groupCard, matching: find.byType(Switch)), findsOneWidget);
    expect(
      find.descendant(of: groupCard, matching: find.byWidgetPredicate((widget) => widget is SegmentedButton)),
      findsNothing,
    );
    expect(find.descendant(of: groupCard, matching: find.text('手动 RPM')), findsOneWidget);
    expect(find.text('手动RPM'), findsNothing);
    expect(find.text('手动%'), findsNothing);
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(const SizedBox.shrink());
    controller.dispose();
    await tester.pump();
  });

  testWidgets('构建期异常不再糊成红屏：写日志 + 可读错误说明', (tester) async {
    final tempDir = Directory.systemTemp.createTempSync('fanclutch_error_boundary_');
    addTearDown(() {
      try {
        tempDir.deleteSync(recursive: true);
      } catch (_) {}
    });

    final defaultBuilder = ErrorWidget.builder;
    final defaultOnError = FlutterError.onError;
    installErrorBoundary(logDirectory: tempDir.path);

    await tester.pumpWidget(
      MaterialApp(home: Scaffold(body: Builder(builder: (_) => throw StateError('boom')))),
    );

    // 异常本身仍会被测试框架捕获，但界面替换为可读说明而不是红屏。
    expect(tester.takeException(), isA<StateError>());
    expect(find.text('这块界面渲染出错了'), findsOneWidget);
    expect(find.textContaining('boom'), findsOneWidget);

    final log = File('${tempDir.path}\\app.log');
    expect(log.existsSync(), isTrue);
    expect(log.readAsStringSync(), contains('界面异常'));
    expect(log.readAsStringSync(), contains('boom'));

    // 测试框架要求 ErrorWidget.builder 在用例体内复原（框架会断言它没被改过）。
    ErrorWidget.builder = defaultBuilder;
    FlutterError.onError = defaultOnError;
  });
}
