import 'dart:async';

import 'package:fanclutch/ui/widgets/takeover_switch.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('接管开关点击立即翻转，后端失败后回弹', (tester) async {
    final completer = Completer<bool>();
    var takenOver = false;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: StatefulBuilder(
          builder: (context, setState) => TakeoverSwitch(
            takenOver: takenOver,
            onTap: () async {
              final ok = await completer.future;
              if (ok) setState(() => takenOver = true);
              return ok;
            },
          ),
        ),
      ),
    ));

    expect(tester.widget<Switch>(find.byType(Switch)).value, isFalse);

    // 缩放后的布局尺寸与视觉尺寸一致，左缘不产生额外缩进。
    expect(tester.getSize(find.byType(TakeoverSwitch)), const Size(41.6, 32));

    await tester.tap(find.byType(Switch));
    await tester.pump();
    // 后端尚未返回，开关已按目标状态翻转。
    expect(tester.widget<Switch>(find.byType(Switch)).value, isTrue);

    completer.complete(false);
    await tester.pump();
    await tester.pump();
    expect(tester.widget<Switch>(find.byType(Switch)).value, isFalse);
  });

  testWidgets('接管开关后端成功时保持乐观状态', (tester) async {
    final completer = Completer<bool>();
    var takenOver = false;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: StatefulBuilder(
          builder: (context, setState) => TakeoverSwitch(
            takenOver: takenOver,
            onTap: () async {
              final ok = await completer.future;
              if (ok) setState(() => takenOver = true);
              return ok;
            },
          ),
        ),
      ),
    ));

    await tester.tap(find.byType(Switch));
    await tester.pump();
    expect(tester.widget<Switch>(find.byType(Switch)).value, isTrue);

    completer.complete(true);
    await tester.pump();
    await tester.pump();
    expect(tester.widget<Switch>(find.byType(Switch)).value, isTrue);
  });

  testWidgets('接管开关请求进行中忽略重复点击', (tester) async {
    final completer = Completer<bool>();
    var calls = 0;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: TakeoverSwitch(
          takenOver: false,
          onTap: () {
            calls++;
            return completer.future;
          },
        ),
      ),
    ));

    await tester.tap(find.byType(Switch));
    await tester.pump();
    await tester.tap(find.byType(Switch));
    await tester.pump();
    expect(calls, 1);

    completer.complete(false);
    await tester.pump();
    await tester.pump();
    expect(tester.widget<Switch>(find.byType(Switch)).value, isFalse);
  });
}
