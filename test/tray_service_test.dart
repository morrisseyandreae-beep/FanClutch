import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:fanclutch/services/tray_service.dart';
import 'package:flutter_test/flutter_test.dart';

class _DecodedFrame {
  _DecodedFrame(this.width, this.height, this.pixels);

  final int width;
  final int height;
  final Uint8List pixels;

  int channel(int x, int y, int c) => pixels[(y * width + x) * 4 + c];
  int alpha(int x, int y) => channel(x, y, 3);
}

Future<_DecodedFrame> _decodeFrame(String dataUrl) async {
  final bytes = base64Decode(dataUrl.split(',').last);
  final codec = await ui.instantiateImageCodec(bytes);
  final frame = await codec.getNextFrame();
  final image = frame.image;
  final raw = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
  final decoded = _DecodedFrame(image.width, image.height, raw!.buffer.asUint8List());
  image.dispose();
  codec.dispose();
  return decoded;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('静止帧是铺满画布的绿底白扇图标，且不含灰/红异常色', () async {
    final renderer = TrayIconRenderer();
    await renderer.prepare();

    // 应用图标 256x256，内容 232x232（四周 12px 透明留白）。裁剪区应去掉留白铺满。
    final rect = renderer.contentRect;
    expect(rect.width, closeTo(232, 0.01));
    expect(rect.height, closeTo(232, 0.01));
    expect(rect.left, closeTo(12, 0.01));
    expect(rect.top, closeTo(12, 0.01));

    final staticFrame = await renderer.frame(0);
    final image = await _decodeFrame(staticFrame);
    expect(image.width, renderer.renderSize);
    expect(image.height, renderer.renderSize);

    // 图标内容贴边：靠近顶部（第 3 行）即是不透明绿色底。
    // 若未裁掉 12px 透明留白，缩到 128 后顶部约 6 行都是透明的。
    final topX = image.width ~/ 2;
    expect(image.alpha(topX, 3), greaterThan(200));
    final r = image.channel(topX, 3, 0);
    final g = image.channel(topX, 3, 1);
    final b = image.channel(topX, 3, 2);
    expect(r, lessThan(40));
    expect(g, inInclusiveRange(85, 130));
    expect(b, inInclusiveRange(85, 130));

    // 存在足量白色风扇叶片像素（原图白色风扇占中央区域）。
    var whitePixels = 0;
    for (var i = 0; i < image.pixels.length; i += 4) {
      if (image.pixels[i + 3] > 200 &&
          image.pixels[i] > 230 &&
          image.pixels[i + 1] > 230 &&
          image.pixels[i + 2] > 230) {
        whitePixels++;
      }
    }
    expect(whitePixels, greaterThan(image.width * image.height ~/ 10));

    // 整帧不得出现异常红色。
    var redPixels = 0;
    for (var i = 0; i < image.pixels.length; i += 4) {
      if (image.pixels[i + 3] > 0 &&
          image.pixels[i] > 150 &&
          image.pixels[i + 1] < 110 &&
          image.pixels[i + 2] < 110) {
        redPixels++;
      }
    }
    expect(redPixels, 0);

    // 整帧不得是灰显：存在大量绿色像素。
    var greenPixels = 0;
    for (var i = 0; i < image.pixels.length; i += 4) {
      final pr = image.pixels[i];
      final pg = image.pixels[i + 1];
      final pb = image.pixels[i + 2];
      if (image.pixels[i + 3] > 0 && pr < 40 && pg > 80 && pb > 80) greenPixels++;
    }
    expect(greenPixels, greaterThan(image.width * image.height ~/ 4));

    await renderer.dispose();
  });

  test('接管时旋转帧不同，转满一圈回到静止帧', () async {
    final renderer = TrayIconRenderer();
    await renderer.prepare();
    final staticFrame = await renderer.frame(0);
    final first = await renderer.frame(1);
    final quarter = await renderer.frame(renderer.frameCount ~/ 4);
    final full = await renderer.frame(renderer.frameCount);

    expect(first, isNot(equals(staticFrame)));
    expect(quarter, isNot(equals(staticFrame)));
    expect(first, isNot(equals(quarter)));
    expect(full, equals(staticFrame));

    await renderer.dispose();
  });

  test('托盘帧选择：未接管静止，接管才旋转', () {
    expect(trayIconFrameIndex(masterOn: false, animation: true, frame: 7, frameCount: 16), 0);
    expect(trayIconFrameIndex(masterOn: false, animation: false, frame: 7, frameCount: 16), 0);
    expect(trayIconFrameIndex(masterOn: true, animation: true, frame: 7, frameCount: 16), 7);
    expect(trayIconFrameIndex(masterOn: true, animation: false, frame: 7, frameCount: 16), 0);
  });

  test('右键菜单项齐全且文案随状态切换', () {
    Future<void> noop() async {}

    final menu = buildTrayMenu(
      windowVisible: true,
      masterOn: false,
      onToggleWindow: noop,
      onToggleMaster: noop,
      onExit: noop,
    );
    final keys = menu.items!.map((item) => item.key ?? item.type).toList();
    expect(keys, ['toggle', 'separator', 'master', 'separator', 'exit']);
    expect(menu.getMenuItem('toggle')!.label, '隐藏主窗口');
    expect(menu.getMenuItem('master')!.label, '接管全部风扇');
    expect(menu.getMenuItem('exit')!.label, '退出 FanClutch');

    final hidden = buildTrayMenu(
      windowVisible: false,
      masterOn: true,
      onToggleWindow: noop,
      onToggleMaster: noop,
      onExit: noop,
    );
    expect(hidden.getMenuItem('toggle')!.label, '显示主窗口');
    expect(hidden.getMenuItem('master')!.label, '释放全部风扇');
  });
}
