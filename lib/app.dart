import 'package:flutter/material.dart';

import 'state/app_controller.dart';
import 'ui/shell/app_shell.dart';

class FanClutchApp extends StatefulWidget {
  const FanClutchApp({super.key, this.controller});

  final AppController? controller;

  @override
  State<FanClutchApp> createState() => _FanClutchAppState();
}

class _FanClutchAppState extends State<FanClutchApp> {
  late final AppController _controller;
  late final bool _ownsController;

  @override
  void initState() {
    super.initState();
    _ownsController = widget.controller == null;
    _controller = widget.controller ?? AppController();
    _controller.initialize();
  }

  @override
  void dispose() {
    if (_ownsController) _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        return MaterialApp(
          title: 'FanClutch',
          debugShowCheckedModeBanner: false,
          theme: _controller.theme,
          builder: (context, child) => _buildScaledContent(context, child),
          home: AppShell(controller: _controller),
        );
      },
    );
  }

  /// 页面缩放：按 1/scale 的逻辑尺寸重新布局，再整体缩放到窗口大小，
  /// 内容始终铺满窗口并随缩放重排（避免 Transform.scale 产生的黑边或裁切）。
  /// 字体大小仅通过 textScaler 影响文字，与页面缩放独立叠加。
  ///
  /// 外层 ExcludeSemantics：规避 Flutter 3.47 Windows 引擎在无障碍桥
  /// CreateRemoveReparentedNodesUpdate 中的空指针崩溃（点击或拖动即触发）。
  Widget _buildScaledContent(BuildContext context, Widget? child) {
    final content = ExcludeSemantics(child: child ?? const SizedBox.shrink());
    final media = MediaQuery.of(context);
    final textScaler = TextScaler.linear(_controller.fontScale);
    final scale = _controller.uiScale;
    if ((scale - 1.0).abs() < 1e-4) {
      return MediaQuery(
        data: media.copyWith(textScaler: textScaler),
        child: content,
      );
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        final logicalSize = Size(constraints.maxWidth / scale, constraints.maxHeight / scale);
        return FittedBox(
          fit: BoxFit.fill,
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: logicalSize.width,
            height: logicalSize.height,
            child: MediaQuery(
              data: media.copyWith(size: logicalSize, textScaler: textScaler),
              child: content,
            ),
          ),
        );
      },
    );
  }
}
