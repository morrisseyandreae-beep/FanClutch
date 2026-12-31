import 'dart:ffi' as ffi;
import 'dart:io';

import 'package:ffi/ffi.dart';
import 'package:flutter/foundation.dart';

/// Windows 管理员权限检测与按需提权（仅 Release 自动提权，Debug 保持非提权以支持热重载）。
class WindowsElevation {
  WindowsElevation._();

  static ffi.DynamicLibrary? _shell32;
  static ffi.DynamicLibrary _lib() => _shell32 ??= ffi.DynamicLibrary.open('shell32.dll');

  static bool isElevated() {
    if (!Platform.isWindows) return false;
    try {
      final fn = _lib().lookupFunction<ffi.Int32 Function(), int Function()>('IsUserAnAdmin');
      return fn() != 0;
    } catch (_) {
      return false;
    }
  }

  /// 以管理员身份重新启动当前程序；成功发起返回 true。
  static bool relaunchElevated({List<String>? arguments}) {
    if (!Platform.isWindows) return false;
    try {
      final fn = _lib().lookupFunction<
          ffi.IntPtr Function(ffi.Pointer<ffi.Void>, ffi.Pointer<Utf16>, ffi.Pointer<Utf16>, ffi.Pointer<Utf16>,
              ffi.Pointer<Utf16>, ffi.Int32),
          int Function(ffi.Pointer<ffi.Void>, ffi.Pointer<Utf16>, ffi.Pointer<Utf16>, ffi.Pointer<Utf16>,
              ffi.Pointer<Utf16>, int)>('ShellExecuteW');
      final verb = 'runas'.toNativeUtf16();
      final file = Platform.resolvedExecutable.toNativeUtf16();
      final params = (arguments ?? const <String>[]).map((a) => '"$a"').join(' ').toNativeUtf16();
      try {
        final result = fn(ffi.nullptr, verb, file, params, ffi.nullptr, 1);
        return result > 32;
      } finally {
        calloc.free(verb);
        calloc.free(file);
        calloc.free(params);
      }
    } catch (_) {
      return false;
    }
  }

  /// Release 版若未提权则自动以管理员重启并返回 true（调用方应立即退出）。
  static bool ensureElevatedForRelease() {
    if (!kReleaseMode || !Platform.isWindows) return false;
    if (isElevated()) return false;
    return relaunchElevated();
  }
}
