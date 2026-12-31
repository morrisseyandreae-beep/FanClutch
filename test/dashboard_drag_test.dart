import 'dart:io';

import 'package:fanclutch/app.dart';
import 'package:fanclutch/data/settings_store.dart';
import 'package:fanclutch/state/app_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // 回归：拖动卡片触发上下边缘自动滚动时，画布/内容高度收缩会夹回滚动位置；
  // 若不补偿锚点，卡片会相对光标跳动。
  testWidgets('自由摆放：上下拖拽 + 边缘自动滚动时卡片始终贴着光标', (tester) async {
    tester.view.physicalSize = const Size(1200, 740);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final tempDir = Directory.systemTemp.createTempSync('fanclutch_drag_');
    addTearDown(() {
      try {
        tempDir.deleteSync(recursive: true);
      } catch (_) {}
    });

    final controller = AppController(store: SettingsStore(baseDirectory: tempDir.path));
    await tester.pumpWidget(FanClutchApp(controller: controller));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(seconds: 1));

    controller.setFreeLayoutEnabled(true);
    await tester.pump();

    final fan = controller.fans.firstWhere((f) => f.name.contains('System'));
    final cardFinder = find.byKey(ValueKey(fan.id));
    expect(cardFinder, findsOneWidget);

    final scrollableFinder = find.descendant(of: find.byType(ListView), matching: find.byType(Scrollable));
    double offset() => tester.state<ScrollableState>(scrollableFinder.first).position.pixels;

    final startTop = tester.getTopLeft(cardFinder).dy;
    // 卡片顶部 14px 是拖拽把手。
    final gesture = await tester.startGesture(tester.getTopLeft(cardFinder) + const Offset(60, 8));
    await tester.pump();

    var dy = 0.0;
    Future<void> checkTracking(String phase) async {
      final actual = tester.getTopLeft(cardFinder).dy;
      expect((actual - (startTop + dy)).abs(), lessThan(2.0),
          reason: '$phase：卡片脱离光标，实际 ${actual.toStringAsFixed(1)} 期望 ${(startTop + dy).toStringAsFixed(1)}');
    }

    Future<void> moveBy(double delta, String phase) async {
      await gesture.moveBy(Offset(0, delta));
      dy += delta;
      await tester.pump(const Duration(milliseconds: 20));
      await checkTracking(phase);
    }

    Future<void> hold(int ticks, String phase) async {
      for (var i = 0; i < ticks; i++) {
        await tester.pump(const Duration(milliseconds: 20));
        await checkTracking(phase);
      }
    }

    // 1) 往下拖进视口下边缘的自动滚动区，并停留让自动滚动累计。
    for (var i = 0; i < 50; i++) {
      await moveBy(10, '向下拖拽第 $i 步');
    }
    await hold(15, '下边缘停留');
    final scrolledDown = offset();
    expect(scrolledDown, greaterThan(0), reason: '向下拖到底部应触发自动滚动');

    // 2) 往回（往上）拖，进入视口上边缘触发反向自动滚动。
    for (var i = 0; i < 50; i++) {
      await moveBy(-10, '向上拖拽第 $i 步');
    }
    await hold(15, '上边缘停留');
    expect(offset(), lessThan(scrolledDown), reason: '向上拖到顶部应触发反向自动滚动');

    await gesture.up();
    await tester.pump();

    await tester.pumpWidget(const SizedBox.shrink());
    controller.dispose();
    await tester.pump();
  });
}
