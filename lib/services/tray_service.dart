// ignore_for_file: deprecated_member_use, deprecated_member_use_from_same_package

import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:tray_manager/legacy.dart';
import 'package:tray_manager/tray_manager.dart' show ContextMenuTrigger;

import '../state/app_controller.dart';

/// 托盘图标帧渲染：把应用图标（绿底白色风扇）四周的透明留白裁掉后铺满画布，
/// 生成静止帧（index 0）与旋转帧（index 1..frameCount-1）。
///
/// 只有两种外观：未接管时显示静止帧，接管时循环旋转帧。没有灰显、没有红色异常态。
class TrayIconRenderer {
  TrayIconRenderer({
    this.assetKey = 'assets/images/app_icon.png',
    this.renderSize = 128,
    this.frameCount = 16,
  });

  final String assetKey;

  /// 渲染分辨率。通知区域固定按系统小图标尺寸显示，这里先按高分辨率绘制，
  /// 让系统缩放后的边缘更清晰。
  final int renderSize;

  /// 旋转一圈的帧数。
  final int frameCount;

  /// 风扇底色，取自应用图标本身（#006A6A）。
  static const int backgroundColor = 0x006A6A;
  static const double _twoPi = 2 * math.pi;

  ui.Image? _baseImage;
  ui.Image? _fanImage;
  ui.Rect? _contentRect;
  final Map<int, String> _cache = <int, String>{};

  bool get isReady => _baseImage != null;

  /// 源图中不透明内容的正方形裁剪区（去掉四周透明留白，铺满画布）。
  ui.Rect get contentRect {
    final rect = _contentRect;
    if (rect == null) throw StateError('TrayIconRenderer.prepare() 尚未完成');
    return rect;
  }

  Future<void> prepare() async {
    if (isReady) return;
    final data = await rootBundle.load(assetKey);
    final png = data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
    final codec = await ui.instantiateImageCodec(png);
    final frame = await codec.getNextFrame();
    final source = frame.image;
    final width = source.width;
    final height = source.height;
    final raw = await source.toByteData(format: ui.ImageByteFormat.rawRgba);
    source.dispose();
    codec.dispose();
    final pixels = raw!.buffer.asUint8List();

    _contentRect = _measureContent(pixels, width, height);

    // 底图：风扇叶片位置填底色，保留原圆角透明区域。
    // 风扇蒙版：白色叶片及其抗锯齿边缘，旋转时叠在底图上。
    final base = Uint8List(width * height * 4);
    final fan = Uint8List(width * height * 4);
    for (var i = 0; i < pixels.length; i += 4) {
      final a = pixels[i + 3];
      if (a == 0) continue;
      final r = pixels[i];
      final g = pixels[i + 1];
      final b = pixels[i + 2];
      final minChannel = r < g ? (r < b ? r : b) : (g < b ? g : b);
      final whiteness = ((minChannel - 130) / 90.0).clamp(0.0, 1.0);
      if (whiteness > 0) {
        base[i] = (backgroundColor >> 16) & 0xFF;
        base[i + 1] = (backgroundColor >> 8) & 0xFF;
        base[i + 2] = backgroundColor & 0xFF;
        base[i + 3] = 255;
        fan[i] = 255;
        fan[i + 1] = 255;
        fan[i + 2] = 255;
        fan[i + 3] = (whiteness * 255).round();
      } else {
        base.setRange(i, i + 4, pixels, i);
      }
    }

    _baseImage = await _decodePixels(base, width, height);
    _fanImage = await _decodePixels(fan, width, height);
  }

  /// 取一帧，返回 `data:image/png;base64,...`。index 为 0 时是静止的绿底白扇图标。
  Future<String> frame(int index) async {
    if (!isReady) throw StateError('TrayIconRenderer.prepare() 尚未调用');
    final cached = _cache[index];
    if (cached != null) return cached;
    final step = index % frameCount;
    final data = await _render(rotation: step == 0 ? 0 : step * (_twoPi / frameCount));
    _cache[index] = data;
    return data;
  }

  Future<void> dispose() async {
    _baseImage?.dispose();
    _fanImage?.dispose();
    _baseImage = null;
    _fanImage = null;
    _contentRect = null;
    _cache.clear();
  }

  /// 计算不透明内容的边界并扩成正方形裁剪区（推回图内，避免采样到图外）。
  static ui.Rect _measureContent(Uint8List pixels, int width, int height) {
    var minX = width;
    var minY = height;
    var maxX = -1;
    var maxY = -1;
    for (var y = 0; y < height; y++) {
      final rowStart = y * width * 4;
      for (var x = 0; x < width; x++) {
        if (pixels[rowStart + x * 4 + 3] > 8) {
          if (x < minX) minX = x;
          if (x > maxX) maxX = x;
          if (y < minY) minY = y;
          if (y > maxY) maxY = y;
        }
      }
    }
    if (maxX < minX || maxY < minY) {
      return ui.Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble());
    }
    final side = math.max(maxX - minX + 1, maxY - minY + 1).toDouble();
    final centerX = (minX + maxX + 1) / 2;
    final centerY = (minY + maxY + 1) / 2;
    final left = (centerX - side / 2).clamp(0.0, width - side).toDouble();
    final top = (centerY - side / 2).clamp(0.0, height - side).toDouble();
    return ui.Rect.fromLTWH(left, top, side, side);
  }

  static Future<ui.Image> _decodePixels(Uint8List bytes, int width, int height) {
    final completer = Completer<ui.Image>();
    ui.decodeImageFromPixels(bytes, width, height, ui.PixelFormat.rgba8888, completer.complete);
    return completer.future;
  }

  Future<String> _render({required double rotation}) async {
    final size = renderSize.toDouble();
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    final paint = ui.Paint()
      ..isAntiAlias = true
      ..filterQuality = ui.FilterQuality.high;
    final src = contentRect;
    final dst = ui.Rect.fromLTWH(0, 0, size, size);
    canvas.drawImageRect(_baseImage!, src, dst, paint);
    // 白色风扇叶片始终叠加在底图上（rotation 为 0 时就是静止图标）。
    canvas.save();
    canvas.translate(size / 2, size / 2);
    canvas.rotate(rotation);
    canvas.translate(-size / 2, -size / 2);
    canvas.drawImageRect(_fanImage!, src, dst, paint);
    canvas.restore();
    final picture = recorder.endRecording();
    final image = await picture.toImage(renderSize, renderSize);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    picture.dispose();
    image.dispose();
    return 'data:image/png;base64,${base64Encode(bytes!.buffer.asUint8List())}';
  }
}

/// 托盘右键菜单项：显示/隐藏主窗口、接管/释放全部风扇、退出。
@visibleForTesting
Menu buildTrayMenu({
  required bool windowVisible,
  required bool masterOn,
  required Future<void> Function() onToggleWindow,
  required Future<void> Function() onToggleMaster,
  required Future<void> Function() onExit,
}) {
  return Menu(
    items: [
      MenuItem(
        key: 'toggle',
        label: windowVisible ? '隐藏主窗口' : '显示主窗口',
        onClick: (_) => unawaited(onToggleWindow()),
      ),
      MenuItem.separator(),
      MenuItem(
        key: 'master',
        label: masterOn ? '释放全部风扇' : '接管全部风扇',
        onClick: (_) => unawaited(onToggleMaster()),
      ),
      MenuItem.separator(),
      MenuItem(key: 'exit', label: '退出 FanClutch', onClick: (_) => unawaited(onExit())),
    ],
  );
}

/// 未接管时用静止帧（index 0），接管且开启动画时按 [_frame] 旋转。
@visibleForTesting
int trayIconFrameIndex({
  required bool masterOn,
  required bool animation,
  required int frame,
  required int frameCount,
}) {
  if (!masterOn || !animation) return 0;
  return frame % frameCount;
}

/// Windows 托盘：应用图标（绿底白色风扇）。
/// 未接管时静止，接管时旋转叶片（随平均转速变速）。右键弹出菜单。
class TrayService with TrayListener {
  TrayService({required this.controller, required this.onToggleWindow, required this.onExit});

  final AppController controller;
  final Future<void> Function() onToggleWindow;
  final Future<void> Function() onExit;

  static const int _frameCount = 16;
  static const double _iconSize = 128;

  final TrayIconRenderer _renderer = TrayIconRenderer(renderSize: _iconSize.toInt(), frameCount: _frameCount);

  Timer? _timer;
  bool _started = false;
  bool _windowVisible = true;
  int _frame = 0;
  String _lastIconKey = '';
  String _lastMenuKey = '';
  DateTime _lastTooltipAt = DateTime.fromMillisecondsSinceEpoch(0);
  DateTime _lastTick = DateTime.fromMillisecondsSinceEpoch(0);
  DateTime _lastMouseUp = DateTime.fromMillisecondsSinceEpoch(0);

  bool get _renderReady => _renderer.isReady;

  Future<void> start() async {
    if (_started) return;
    _started = true;
    try {
      controller.addListener(_onControllerChanged);
      trayManager.addListener(this);
      await _renderer.prepare();
      await _rebuildMenu(force: true);
      await _paintIcon(force: true);
      await _updateTooltip(force: true);
      _timer = Timer.periodic(const Duration(milliseconds: 50), (_) => _onTick());
    } catch (error) {
      debugPrint('TrayService.start failed: $error');
    }
  }

  void setWindowVisible(bool visible) {
    _windowVisible = visible;
    unawaited(_rebuildMenu());
  }

  void _onControllerChanged() {
    if (!_started) return;
    unawaited(_rebuildMenu());
    unawaited(_updateTooltip());
    unawaited(_paintIcon());
  }

  double get _averageRpm {
    final writable = controller.fans.where((f) => f.isWritable).toList();
    if (writable.isEmpty) return 0;
    final total = writable.map((f) => f.liveRpm ?? 0).reduce((a, b) => a + b);
    return total / writable.length;
  }

  void _onTick() {
    if (!_renderReady || !controller.masterOn || !controller.trayAnimation) return;
    final now = DateTime.now();
    final intervalMs = (260 - (_averageRpm.clamp(0, 3000) / 3000) * 200).round();
    if (now.difference(_lastTick).inMilliseconds < intervalMs) return;
    _lastTick = now;
    _frame = (_frame + 1) % _frameCount;
    unawaited(_paintIcon());
  }

  Future<void> _paintIcon({bool force = false}) async {
    if (!_started || !_renderReady) return;
    try {
      final index = trayIconFrameIndex(
        masterOn: controller.masterOn,
        animation: controller.trayAnimation,
        frame: _frame,
        frameCount: _frameCount,
      );
      final key = 'icon$index';
      if (!force && key == _lastIconKey) return;
      final data = await _renderer.frame(index);
      await trayManager.setIcon(data);
      _lastIconKey = key;
    } catch (error) {
      debugPrint('TrayService.setIcon failed: $error');
    }
  }

  // ---------- 右键菜单 / 提示文字 ----------

  Future<void> _rebuildMenu({bool force = false}) async {
    if (!_started) return;
    final key = '${controller.masterOn}:$_windowVisible';
    if (!force && key == _lastMenuKey) return;
    _lastMenuKey = key;

    final menu = buildTrayMenu(
      windowVisible: _windowVisible,
      masterOn: controller.masterOn,
      onToggleWindow: onToggleWindow,
      onToggleMaster: controller.toggleMaster,
      onExit: onExit,
    );
    try {
      await trayManager.setContextMenu(menu);
      // tray_manager 0.8 的 Windows 后端默认不自动弹出右键菜单（trigger=none），
      // 必须显式指定右键触发，否则菜单设了也不会弹。
      final trayIcon = trayManager.trayIcon;
      trayIcon?.setContextMenuTrigger(ContextMenuTrigger.rightClicked);
      debugPrint(
        'TrayService context menu ready: trigger=${trayIcon?.getContextMenuTrigger()}, items=${menu.items?.length}',
      );
    } catch (error) {
      debugPrint('TrayService.setContextMenu failed: $error');
    }
  }

  Future<void> _updateTooltip({bool force = false}) async {
    if (!_started) return;
    final now = DateTime.now();
    if (!force && now.difference(_lastTooltipAt).inMilliseconds < 1500) return;
    _lastTooltipAt = now;
    String text;
    if (controller.trayTooltipDetailed) {
      final master = controller.masterStateText;
      final temps = controller.sensorPills.map((p) => p.valueText).where((t) => t != '—').take(2).join(' · ');
      final rpm = _averageRpm;
      final rpmText = controller.masterOn && rpm > 0 ? ' · ${rpm.round()} RPM' : '';
      text = 'FanClutch · $master$rpmText${temps.isEmpty ? '' : ' · $temps'}';
    } else {
      text = 'FanClutch';
    }
    try {
      await trayManager.setToolTip(text);
    } catch (_) {}
  }

  @override
  void onTrayIconMouseUp() {
    final now = DateTime.now();
    if (now.difference(_lastMouseUp).inMilliseconds < 220) return;
    _lastMouseUp = now;
    unawaited(onToggleWindow());
  }

  @override
  void onTrayIconRightMouseDown() {
    // 右键弹出由原生 contextMenuTrigger（见 _rebuildMenu）处理，这里只留日志便于确认点击到达。
    debugPrint('TrayService: tray right-click received');
  }

  Future<void> dispose() async {
    _timer?.cancel();
    _timer = null;
    if (!_started) return;
    _started = false;
    controller.removeListener(_onControllerChanged);
    try {
      trayManager.removeListener(this);
      await trayManager.destroy();
    } catch (_) {}
    await _renderer.dispose();
  }
}
