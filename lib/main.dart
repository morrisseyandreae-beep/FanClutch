import 'dart:io';

import 'package:flutter/material.dart';
import 'package:window_manager/window_manager.dart';

import 'app.dart';
import 'services/bridge_hardware_backend.dart';
import 'services/error_boundary.dart';
import 'services/window_coordinator.dart';
import 'services/windows_elevation.dart';
import 'state/app_controller.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  installErrorBoundary();

  // 正式版（Release）以管理员身份运行以访问 PawnIO；Debug 保持普通权限，便于 flutter run 热重载。
  if (WindowsElevation.ensureElevatedForRelease()) {
    exit(0);
  }

  await windowManager.ensureInitialized();

  const options = WindowOptions(
    size: Size(1200, 740),
    minimumSize: Size(960, 620),
    center: true,
    title: 'FanClutch',
    titleBarStyle: TitleBarStyle.hidden,
  );

  // 隐藏系统标题栏，由界面内的自绘 MD3 标题栏接管窗口按钮与拖动。
  // preventClose 让关闭按钮/Alt+F4 先经过 WindowCoordinator 决定隐藏到托盘还是安全释放后退出。
  windowManager.waitUntilReadyToShow(options, () async {
    await windowManager.setPreventClose(true);
    await windowManager.show();
    await windowManager.focus();
  });

  // 正式运行使用内嵌 .NET 硬件桥（LibreHardwareMonitor + PawnIO）读取传感器并控制风扇。
  final controller = AppController(backend: BridgeHardwareBackend());
  runApp(WindowCoordinator(
    controller: controller,
    child: FanClutchApp(controller: controller),
  ));
}
