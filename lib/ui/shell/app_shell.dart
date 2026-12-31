import 'package:flutter/material.dart';
import 'package:window_manager/window_manager.dart';

import '../../state/app_controller.dart';
import '../pages/dashboard_page.dart';
import '../pages/groups_page.dart';
import '../pages/profiles_page.dart';
import '../pages/settings_page.dart';
import '../pages/themes_page.dart';
import '../theme/app_theme.dart';

class AppShell extends StatefulWidget {
  const AppShell({super.key, required this.controller});

  final AppController controller;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  int _lastBannerSeq = 0;

  @override
  void initState() {
    super.initState();
    _lastBannerSeq = widget.controller.bannerSeq;
    widget.controller.addListener(_onControllerChanged);
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onControllerChanged);
    super.dispose();
  }

  void _onControllerChanged() {
    final seq = widget.controller.bannerSeq;
    if (seq == _lastBannerSeq) return;
    _lastBannerSeq = seq;
    final message = widget.controller.bannerMessage;
    if (message == null || message.isEmpty) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final messenger = ScaffoldMessenger.of(context);
      messenger.hideCurrentSnackBar();
      messenger.showSnackBar(SnackBar(content: Text(message)));
    });
  }

  Widget _buildActivePage(AppController controller) {
    switch (controller.navIndex) {
      case 1:
        return GroupsPage(controller: controller);
      case 2:
        return ThemesPage(controller: controller);
      case 3:
        return ProfilesPage(controller: controller);
      case 4:
        return SettingsPage(controller: controller);
      default:
        return DashboardPage(controller: controller);
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        return Scaffold(
          body: Column(
            children: [
              const _TitleBar(),
              Expanded(
                child: Row(
                  children: [
                    _Sidebar(controller: controller),
                    Expanded(
                      child: Column(
                        children: [
                          _Header(controller: controller),
                          Expanded(
                            // 不使用 IndexedStack：Flutter 3.47 Windows 引擎存在
                            // IndexedStack + Slider（可见页与离屏页同时含 Slider）触发
                            // AccessibilityBridge 空指针崩溃的问题（flutter#193410）。
                            child: _buildActivePage(controller),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// 图标 PNG 只有两色：底色 rgb(0,106,106) 与白色风扇。用仿射颜色矩阵把底色映射为 [background]、
/// 白色映射为 [foreground]，抗锯齿过渡色随之线性映射，保留透明圆角。
ColorFilter _appIconFilter(Color background, Color foreground) {
  const srcGreenBlue = 106.0;
  double slope(double fg, double bg, double src) => (fg - bg) / (255.0 - src);
  double offset(double fg, double bg, double src) => bg - slope(fg, bg, src) * src;

  final bgR = background.r * 255.0;
  final bgG = background.g * 255.0;
  final bgB = background.b * 255.0;
  final fgR = foreground.r * 255.0;
  final fgG = foreground.g * 255.0;
  final fgB = foreground.b * 255.0;

  final rSlope = slope(fgR, bgR, 0);
  final gSlope = slope(fgG, bgG, srcGreenBlue);
  final bSlope = slope(fgB, bgB, srcGreenBlue);
  final gOffset = offset(fgG, bgG, srcGreenBlue);
  final bOffset = offset(fgB, bgB, srcGreenBlue);

  return ColorFilter.matrix(<double>[
    rSlope, 0, 0, 0, bgR,
    0, gSlope, 0, 0, gOffset,
    0, 0, bSlope, 0, bOffset,
    0, 0, 0, 1, 0,
  ]);
}

/// 侧栏：直接使用 Material 3 内置 NavigationRail（配色/指示器来自 navigationRailTheme）。
class _Sidebar extends StatelessWidget {
  const _Sidebar({required this.controller});

  final AppController controller;

  static const _destinations = [
    (Icons.dashboard, '控制台'),
    (Icons.groups, '群组'),
    (Icons.palette, '主题'),
    (Icons.bookmarks, '档案'),
    (Icons.settings, '设置'),
  ];

  @override
  Widget build(BuildContext context) {
    final scheme = context.scheme;
    final tokens = context.tokens;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: tokens.railBackground,
        border: Border(right: BorderSide(color: tokens.hairline, width: 1)),
      ),
      child: SizedBox(
        width: 72,
        height: double.infinity,
        child: NavigationRail(
          selectedIndex: controller.navIndex,
          onDestinationSelected: controller.setNavIndex,
          backgroundColor: Colors.transparent,
          labelType: NavigationRailLabelType.all,
          leading: Padding(
            padding: const EdgeInsets.only(top: 8, bottom: 12),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: ColorFiltered(
                // 大图标跟随主题：把原图两色（#006A6A 底 + 白色风扇）重映射为主色/主色前景；
                // 窗口标题栏与任务栏的小图标仍用原始 app_icon.ico，不受影响。
                colorFilter: _appIconFilter(scheme.primary, scheme.onPrimary),
                child: Image.asset(
                  'assets/images/app_icon.png',
                  width: 40,
                  height: 40,
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => Icon(Icons.wind_power, size: 24, color: scheme.primary),
                ),
              ),
            ),
          ),
          trailing: Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                CircleAvatar(
                  radius: 20,
                  backgroundColor: scheme.surfaceContainerHigh,
                  foregroundColor: scheme.primary,
                  child: const Icon(Icons.verified_user, size: 22),
                ),
                const SizedBox(height: 4),
                Text('管理员',
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.w500, color: scheme.onSurfaceVariant)),
              ],
            ),
          ),
          destinations: [
            for (final destination in _destinations)
              NavigationRailDestination(
                icon: Icon(destination.$1),
                label: Text(destination.$2),
              ),
          ],
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.controller});

  final AppController controller;

  @override
  Widget build(BuildContext context) {
    final scheme = context.scheme;
    final tokens = context.tokens;
    final header = _headerText(controller);
    final on = controller.masterOn;

    return Padding(
      // 控制台页左侧标题块是「状态点+状态行+大标题+副标题」四行（其他页只有两行），
      // 直接按行数配顶部内边距会让右上角总接管胶囊在各页面离顶部的距离不一致；
      // 改为顶部 12 + 底部 0、再让胶囊自身用底部留白与左侧标题块的视觉重心对齐。
      padding: const EdgeInsets.fromLTRB(24, 12, 24, 0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 7,
                      height: 7,
                      decoration: BoxDecoration(color: scheme.primary, shape: BoxShape.circle),
                    ),
                    const SizedBox(width: 8),
                    Text(header.eyebrow,
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: scheme.primary)),
                  ],
                ),
                const SizedBox(height: 4),
                Text(header.title,
                    style: TextStyle(fontSize: 28, fontWeight: FontWeight.w500, color: scheme.onSurface, height: 1.15)),
                if (header.subtitle.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(header.subtitle, style: TextStyle(fontSize: 14, color: scheme.onSurfaceVariant)),
                ],
              ],
            ),
          ),
          const SizedBox(width: 16),
          // 底部留白使按钮整体上移，与左侧标题块的视觉重心对齐。
          // 使用 Material 3 内置 FilledButton（StadiumBorder 胶囊形）。
          Padding(
            padding: const EdgeInsets.only(bottom: 24),
            child: FilledButton.icon(
              onPressed: controller.toggleMaster,
              icon: const Icon(Icons.power_settings_new, size: 18),
              label: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('总接管', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, height: 1.1)),
                  const SizedBox(height: 1),
                  Text(controller.masterStateText, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w500)),
                ],
              ),
              style: FilledButton.styleFrom(
                fixedSize: const Size(176, 56),
                backgroundColor: on ? scheme.primary : tokens.inputWellBackground,
                foregroundColor: on ? scheme.onPrimary : scheme.onSurface,
                shape: const StadiumBorder(),
                padding: const EdgeInsets.symmetric(horizontal: 14),
              ),
            ),
          ),
        ],
      ),
    );
  }

  static ({String eyebrow, String title, String subtitle}) _headerText(AppController controller) {
    switch (controller.navIndex) {
      case 1:
        return (eyebrow: '群组', title: '群组', subtitle: '');
      case 2:
        return (eyebrow: '外观', title: '主题与外观', subtitle: '');
      case 3:
        return (eyebrow: '配置档案', title: '配置档案', subtitle: '');
      case 4:
        return (eyebrow: '设置', title: '设置', subtitle: '');
      default:
        final eyebrow = controller.isDemoBackend
            ? '演示数据 · 尚未接入硬件'
            : (!controller.isReady
                ? '硬件未就绪'
                : (controller.isReadOnly ? '只读模式' : '硬件已连接'));
        return (eyebrow: eyebrow, title: '风扇控制', subtitle: '${controller.fans.length} 路风扇');
    }
  }
}

/// 自绘 MD3 风格标题栏：替代系统白底标题栏，负责拖动、双击最大化/还原与三个窗口按钮。
class _TitleBar extends StatefulWidget {
  const _TitleBar();

  @override
  State<_TitleBar> createState() => _TitleBarState();
}

class _TitleBarState extends State<_TitleBar> with WindowListener {
  bool _isMaximized = false;

  @override
  void initState() {
    super.initState();
    windowManager.addListener(this);
    _syncMaximized();
  }

  @override
  void dispose() {
    windowManager.removeListener(this);
    super.dispose();
  }

  Future<void> _syncMaximized() async {
    try {
      final maximized = await windowManager.isMaximized();
      if (mounted && maximized != _isMaximized) {
        setState(() => _isMaximized = maximized);
      }
    } catch (_) {
      // 测试环境无原生通道，忽略。
    }
  }

  @override
  void onWindowMaximize() {
    if (mounted) setState(() => _isMaximized = true);
  }

  @override
  void onWindowUnmaximize() {
    if (mounted) setState(() => _isMaximized = false);
  }

  Future<void> _toggleMaximize() async {
    try {
      if (await windowManager.isMaximized()) {
        await windowManager.unmaximize();
      } else {
        await windowManager.maximize();
      }
    } catch (_) {
      // 测试环境无原生通道，忽略。
    }
  }

  Future<void> _run(Future<void> Function() action) async {
    try {
      await action();
    } catch (_) {
      // 测试环境无原生通道，忽略。
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = context.scheme;
    final tokens = context.tokens;
    return Container(
      height: 40,
      decoration: BoxDecoration(
        color: tokens.railBackground,
        border: Border(bottom: BorderSide(color: tokens.hairline, width: 1)),
      ),
      child: Row(
        children: [
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onPanStart: (_) {
                windowManager.startDragging();
              },
              onDoubleTap: _toggleMaximize,
              child: Padding(
                padding: const EdgeInsets.only(left: 16),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'FanClutch',
                    style: TextStyle(
                      fontFamily: kFanFontFamily,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0.2,
                      color: scheme.onSurface,
                    ),
                  ),
                ),
              ),
            ),
          ),
          _WindowControlButton(
            glyph: _WindowGlyph.minimize,
            tooltip: '最小化',
            onTap: () => _run(windowManager.minimize),
          ),
          _WindowControlButton(
            glyph: _isMaximized ? _WindowGlyph.restore : _WindowGlyph.maximize,
            tooltip: _isMaximized ? '还原' : '最大化',
            onTap: _toggleMaximize,
          ),
          _WindowControlButton(
            glyph: _WindowGlyph.close,
            tooltip: '关闭',
            isClose: true,
            onTap: () => _run(windowManager.close),
          ),
          const SizedBox(width: 6),
        ],
      ),
    );
  }
}

enum _WindowGlyph { minimize, maximize, restore, close }

class _WindowControlButton extends StatefulWidget {
  const _WindowControlButton({
    required this.glyph,
    required this.tooltip,
    required this.onTap,
    this.isClose = false,
  });

  final _WindowGlyph glyph;
  final String tooltip;
  final VoidCallback onTap;
  final bool isClose;

  @override
  State<_WindowControlButton> createState() => _WindowControlButtonState();
}

class _WindowControlButtonState extends State<_WindowControlButton> {
  bool _hovered = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final scheme = context.scheme;
    final Color background;
    final Color foreground;
    if (widget.isClose && _hovered) {
      background = scheme.error;
      foreground = scheme.onError;
    } else {
      background = scheme.onSurface.withValues(alpha: _pressed ? 0.14 : (_hovered ? 0.08 : 0.0));
      foreground = scheme.onSurface;
    }
    return Tooltip(
      message: widget.tooltip,
      waitDuration: const Duration(milliseconds: 600),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() {
          _hovered = false;
          _pressed = false;
        }),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (_) => setState(() => _pressed = true),
          onTapUp: (_) => setState(() => _pressed = false),
          onTapCancel: () => setState(() => _pressed = false),
          onTap: widget.onTap,
          child: Container(
            width: 42,
            height: 32,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: background,
              borderRadius: BorderRadius.circular(9),
            ),
            child: SizedBox(
              width: 16,
              height: 16,
              child: CustomPaint(painter: _WindowGlyphPainter(glyph: widget.glyph, color: foreground)),
            ),
          ),
        ),
      ),
    );
  }
}

/// 自绘窗口按钮矢量图标，不依赖字体字形，几何中心严格居中。
class _WindowGlyphPainter extends CustomPainter {
  _WindowGlyphPainter({required this.glyph, required this.color});

  final _WindowGlyph glyph;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.3
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    switch (glyph) {
      case _WindowGlyph.minimize:
        canvas.drawLine(const Offset(3, 8), const Offset(13, 8), paint);
      case _WindowGlyph.maximize:
        canvas.drawRRect(
          RRect.fromRectAndRadius(const Rect.fromLTWH(3, 3, 10, 10), const Radius.circular(1.2)),
          paint,
        );
      case _WindowGlyph.restore:
        // 右上后框（只画露出部分）+ 左下前框。
        final back = Path()
          ..moveTo(5.5, 5.2)
          ..lineTo(5.5, 3.6)
          ..quadraticBezierTo(5.5, 2.9, 6.2, 2.9)
          ..lineTo(12.4, 2.9)
          ..quadraticBezierTo(13.1, 2.9, 13.1, 3.6)
          ..lineTo(13.1, 9.8)
          ..quadraticBezierTo(13.1, 10.5, 12.4, 10.5)
          ..lineTo(10.8, 10.5);
        canvas.drawPath(back, paint);
        canvas.drawRRect(
          RRect.fromRectAndRadius(const Rect.fromLTWH(2.9, 5.5, 7.6, 7.6), const Radius.circular(1.2)),
          paint,
        );
      case _WindowGlyph.close:
        canvas.drawLine(const Offset(3.6, 3.6), const Offset(12.4, 12.4), paint);
        canvas.drawLine(const Offset(12.4, 3.6), const Offset(3.6, 12.4), paint);
    }
  }

  @override
  bool shouldRepaint(covariant _WindowGlyphPainter oldDelegate) =>
      oldDelegate.glyph != glyph || oldDelegate.color != color;
}
