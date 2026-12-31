import 'dart:io';

import 'package:flutter/material.dart';

/// 顶层异常边界：将构建/绘制期异常从默认的红色错误屏（Debug）/ 灰色占位（Release）
/// 改为「写入日志 + 在出错位置显示可读说明」。
///
/// 保留原有 [FlutterError.onError] 行为（控制台输出、测试捕获等），
/// 同时将异常追加到 app.log，并用 [_ErrorPanel] 替换 [ErrorWidget]。
///
/// [logDirectory] 仅用于测试注入，默认 `%APPDATA%\FanClutch`。
void installErrorBoundary({String? logDirectory}) {
  final directory = logDirectory ?? _defaultLogDirectory();
  final previousOnError = FlutterError.onError;
  FlutterError.onError = (details) {
    previousOnError?.call(details);
    _appendErrorLog(directory, '界面异常：${details.exceptionAsString()}\n${details.stack ?? ''}');
  };
  ErrorWidget.builder = (details) => _ErrorPanel(summary: details.exceptionAsString());
}

String? _defaultLogDirectory() {
  final appData = Platform.environment['APPDATA'];
  if (appData == null || appData.isEmpty) return null;
  return '$appData\\FanClutch';
}

String? _lastLoggedError;
DateTime _lastLoggedAt = DateTime.fromMillisecondsSinceEpoch(0);

void _appendErrorLog(String? directory, String message) {
  if (directory == null) return;
  final now = DateTime.now();
  // 同一异常每帧都会重复上报，节流避免日志大量重复。
  if (message == _lastLoggedError && now.difference(_lastLoggedAt).inSeconds < 5) return;
  _lastLoggedError = message;
  _lastLoggedAt = now;
  try {
    final dir = Directory(directory)..createSync(recursive: true);
    File('${dir.path}\\app.log').writeAsStringSync('${now.toIso8601String()} $message\n', mode: FileMode.append);
  } catch (_) {
    // 日志写入失败不影响主流程。
  }
}

/// 替代默认错误页的占位面板。
///
/// 出错位置可能在 MaterialApp / MediaQuery / Theme 之上，因此这里不读取任何
/// InheritedWidget：文字缩放显式给值，避免 Text 反查 MediaQuery 时再抛一次异常。
class _ErrorPanel extends StatelessWidget {
  const _ErrorPanel({required this.summary});

  final String summary;

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.ltr,
      child: Container(
        color: const Color(0xFF1C1B1F),
        padding: const EdgeInsets.all(20),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                '这块界面渲染出错了',
                textScaler: TextScaler.noScaling,
                style: TextStyle(color: Color(0xFFFFB4AB), fontSize: 14, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 8),
              Text(
                summary,
                textScaler: TextScaler.noScaling,
                style: const TextStyle(color: Color(0xFFE6E1E5), fontSize: 12, height: 1.5),
              ),
              const SizedBox(height: 10),
              const Text(
                '详细堆栈已写入 %APPDATA%\\FanClutch\\app.log',
                textScaler: TextScaler.noScaling,
                style: TextStyle(color: Color(0xFFCAC4D0), fontSize: 11.5),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
