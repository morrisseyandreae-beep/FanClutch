import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:window_manager/window_manager.dart';

import '../data/settings_store.dart';
import '../state/app_controller.dart';
import 'tray_service.dart';

/// 统一协调窗口关闭/最小化行为、启动位置与大小、托盘生命周期与安全退出。
class WindowCoordinator extends StatefulWidget {
  const WindowCoordinator({super.key, required this.controller, required this.child});

  final AppController controller;
  final Widget child;

  @override
  State<WindowCoordinator> createState() => _WindowCoordinatorState();
}

class _WindowCoordinatorState extends State<WindowCoordinator> with WindowListener {
  TrayService? _tray;
  bool _exiting = false;

  @override
  void initState() {
    super.initState();
    windowManager.addListener(this);
    _startTray();
    unawaited(_restoreWindowState());
  }

  Future<void> _restoreWindowState() async {
    await Future<void>.delayed(const Duration(milliseconds: 120));
    try {
      final bounds = widget.controller.windowBounds;
      if (widget.controller.rememberWindowBounds && bounds != null) {
        await windowManager.setBounds(bounds);
      }
      if (widget.controller.startupMinimized) {
        await windowManager.hide();
        _tray?.setWindowVisible(false);
      }
    } catch (_) {}
  }

  Future<void> _startTray() async {
    final tray = TrayService(
      controller: widget.controller,
      onToggleWindow: _toggleWindow,
      onExit: _performExit,
    );
    _tray = tray;
    await tray.start();
  }

  Future<void> _saveBounds() async {
    try {
      if (await windowManager.isMinimized()) return;
      final bounds = await windowManager.getBounds();
      widget.controller.updateWindowBounds(bounds);
    } catch (_) {}
  }

  Future<void> _toggleWindow() async {
    try {
      if (await windowManager.isVisible()) {
        await _saveBounds();
        await windowManager.hide();
        _tray?.setWindowVisible(false);
      } else {
        await windowManager.show();
        if (await windowManager.isMinimized()) await windowManager.restore();
        await windowManager.focus();
        _tray?.setWindowVisible(true);
      }
    } catch (_) {}
  }

  Future<void> _performExit() async {
    if (_exiting) return;
    _exiting = true;
    await _saveBounds();
    final releaseError = await widget.controller.releaseForExit();
    if (releaseError != null) {
      // 释放失败时保留进程继续运行，避免把接管状态留在硬件上后直接消失。
      _exiting = false;
      try {
        await windowManager.show();
        await windowManager.focus();
        _tray?.setWindowVisible(true);
      } catch (_) {}
      widget.controller.showMessage(releaseError, alert: true);
      return;
    }
    await widget.controller.shutdownBackend();
    await _tray?.dispose();
    _tray = null;
    // 规避 Flutter 3.47 Windows 引擎退出崩溃（flutter_windows.dll +0x1e240）：
    // FlutterWindowsView 析构销毁 AccessibilityBridgeWindows 时窗口过程重入
    // FlutterDesktopViewControllerHandleTopLevelWindowProc → 已失效视图的
    // GetEngine() 空指针访问冲突。此处释放、持久化与托盘清理均已完成，
    // 直接结束进程，不触发 windowManager.destroy()/引擎控制器析构，
    // 同时避免崩溃后残留僵尸进程占用构建目录。
    exit(0);
  }

  @override
  void onWindowClose() {
    if (_exiting) return;
    if (widget.controller.closeWindowAction == CloseWindowAction.tray) {
      unawaited(_hideToTray(firstTimeHint: true));
    } else {
      unawaited(_performExit());
    }
  }

  @override
  void onWindowMinimize() {
    if (widget.controller.minimizeToTray) {
      unawaited(_hideToTray());
    }
  }

  Future<void> _hideToTray({bool firstTimeHint = false}) async {
    final controller = widget.controller;
    if (firstTimeHint && controller.closeToTrayHint && !controller.closeToTrayHintShown) {
      controller.markCloseToTrayHintShown();
      controller.showMessage('FanClutch 已最小化到系统托盘，点击托盘图标可重新打开窗口');
      await Future<void>.delayed(const Duration(milliseconds: 1800));
      if (!mounted) return;
    }
    await _saveBounds();
    try {
      await windowManager.hide();
      _tray?.setWindowVisible(false);
    } catch (_) {}
  }

  @override
  void dispose() {
    windowManager.removeListener(this);
    unawaited(_tray?.dispose());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
