import 'dart:ffi' as ffi;
import 'dart:io';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';

/// 通过 Win32 advapi32 注册表 API 管理当前用户的开机自启动项。
/// 仅写 HKCU\...\CurrentVersion\Run，不需要管理员权限，也不依赖 reg.exe。
class WindowsAutoStart {
  WindowsAutoStart._();

  static const _subKey = r'Software\Microsoft\Windows\CurrentVersion\Run';
  static const _valueName = 'FanClutch';

  static const int _hkeyCurrentUser = 0x80000001;
  static const int _keyQueryValue = 0x0001;
  static const int _keySetValue = 0x0002;
  static const int _regSz = 1;
  static const int _errorSuccess = 0;
  static const int _errorFileNotFound = 2;

  static bool get isSupported => Platform.isWindows;

  static ffi.DynamicLibrary? _library;
  static ffi.DynamicLibrary _advapi32() {
    return _library ??= ffi.DynamicLibrary.open('advapi32.dll');
  }

  static int _regOpenKey(int samDesired, ffi.Pointer<ffi.Pointer<ffi.Void>> outKey) {
    final lib = _advapi32();
    final open = lib.lookupFunction<
        ffi.Int32 Function(ffi.IntPtr, ffi.Pointer<Utf16>, ffi.Uint32, ffi.Uint32, ffi.Pointer<ffi.Pointer<ffi.Void>>),
        int Function(int, ffi.Pointer<Utf16>, int, int, ffi.Pointer<ffi.Pointer<ffi.Void>>)>('RegOpenKeyExW');
    final subKey = _subKey.toNativeUtf16();
    try {
      return open(_hkeyCurrentUser, subKey, 0, samDesired, outKey);
    } finally {
      calloc.free(subKey);
    }
  }

  static void _regCloseKey(ffi.Pointer<ffi.Void> key) {
    final close = _advapi32().lookupFunction<ffi.Int32 Function(ffi.IntPtr), int Function(int)>('RegCloseKey');
    close(key.address);
  }

  static String? _queryValue(ffi.Pointer<ffi.Void> key) {
    final lib = _advapi32();
    final query = lib.lookupFunction<
        ffi.Int32 Function(
            ffi.IntPtr,
            ffi.Pointer<Utf16>,
            ffi.Pointer<ffi.Uint32>,
            ffi.Pointer<ffi.Uint32>,
            ffi.Pointer<ffi.Uint8>,
            ffi.Pointer<ffi.Uint32>),
        int Function(
            int,
            ffi.Pointer<Utf16>,
            ffi.Pointer<ffi.Uint32>,
            ffi.Pointer<ffi.Uint32>,
            ffi.Pointer<ffi.Uint8>,
            ffi.Pointer<ffi.Uint32>)>('RegQueryValueExW');
    final name = _valueName.toNativeUtf16();
    final sizePtr = calloc<ffi.Uint32>();
    final typePtr = calloc<ffi.Uint32>();
    ffi.Pointer<ffi.Uint8>? data;
    try {
      var result = query(key.address, name, ffi.nullptr, typePtr, ffi.nullptr, sizePtr);
      if (result != _errorSuccess || sizePtr.value == 0) return null;
      final bytes = sizePtr.value;
      data = calloc<ffi.Uint8>(bytes);
      result = query(key.address, name, ffi.nullptr, typePtr, data, sizePtr);
      if (result != _errorSuccess) return null;
      final view = data.asTypedList(sizePtr.value);
      final units = Uint16List(view.length ~/ 2);
      for (var i = 0; i < units.length; i++) {
        units[i] = view[i * 2] | (view[i * 2 + 1] << 8);
      }
      final end = units.indexOf(0);
      return String.fromCharCodes(end >= 0 ? units.sublist(0, end) : units);
    } finally {
      calloc.free(name);
      calloc.free(sizePtr);
      calloc.free(typePtr);
      if (data != null) calloc.free(data);
    }
  }

  static int _setValue(ffi.Pointer<ffi.Void> key, String command) {
    final set = _advapi32().lookupFunction<
        ffi.Int32 Function(ffi.IntPtr, ffi.Pointer<Utf16>, ffi.Uint32, ffi.Uint32, ffi.Pointer<ffi.Uint8>, ffi.Uint32),
        int Function(int, ffi.Pointer<Utf16>, int, int, ffi.Pointer<ffi.Uint8>, int)>('RegSetValueExW');
    final name = _valueName.toNativeUtf16();
    final units = Uint16List.fromList(command.codeUnits)..add(0);
    final bytes = Uint8List(units.length * 2);
    for (var i = 0; i < units.length; i++) {
      bytes[i * 2] = units[i] & 0xFF;
      bytes[i * 2 + 1] = (units[i] >> 8) & 0xFF;
    }
    final data = calloc<ffi.Uint8>(bytes.length);
    try {
      data.asTypedList(bytes.length).setAll(0, bytes);
      return set(key.address, name, 0, _regSz, data, bytes.length);
    } finally {
      calloc.free(name);
      calloc.free(data);
    }
  }

  static int _deleteValue(ffi.Pointer<ffi.Void> key) {
    final delete =
        _advapi32().lookupFunction<ffi.Int32 Function(ffi.IntPtr, ffi.Pointer<Utf16>), int Function(int, ffi.Pointer<Utf16>)>(
            'RegDeleteValueW');
    final name = _valueName.toNativeUtf16();
    try {
      return delete(key.address, name);
    } finally {
      calloc.free(name);
    }
  }

  static const _taskName = 'FanClutch';

  static String executableCommand() => '"${Platform.resolvedExecutable}"';

  static bool _taskExists() {
    try {
      final result = Process.runSync('schtasks', ['/Query', '/TN', _taskName]);
      return result.exitCode == 0;
    } catch (_) {
      return false;
    }
  }

  static bool _registryHasValue() {
    final keyPtr = calloc<ffi.Pointer<ffi.Void>>();
    try {
      final result = _regOpenKey(_keyQueryValue, keyPtr);
      if (result != _errorSuccess) return false;
      try {
        final value = _queryValue(keyPtr.value);
        return value != null && value.trim().isNotEmpty;
      } finally {
        _regCloseKey(keyPtr.value);
      }
    } catch (_) {
      return false;
    } finally {
      calloc.free(keyPtr);
    }
  }

  static bool _registryEnabled() {
    try {
      return _registryHasValue();
    } catch (_) {
      return false;
    }
  }

  static bool isEnabled() {
    if (!isSupported) return false;
    return _taskExists() || _registryEnabled();
  }

  static String? _registrySetEnabled(bool enabled) {
    final keyPtr = calloc<ffi.Pointer<ffi.Void>>();
    try {
      if (!enabled) {
        final result = _regOpenKey(_keySetValue, keyPtr);
        if (result == _errorFileNotFound) return null;
        if (result != _errorSuccess) return '打开自启动项失败（Win32 错误 $result）。';
        try {
          final del = _deleteValue(keyPtr.value);
          if (del != _errorSuccess && del != _errorFileNotFound) return '删除自启动项失败（Win32 错误 $del）。';
          return null;
        } finally {
          _regCloseKey(keyPtr.value);
        }
      }
      final result = _regOpenKey(_keySetValue, keyPtr);
      if (result != _errorSuccess) return '打开自启动项失败（Win32 错误 $result）。';
      try {
        final set = _setValue(keyPtr.value, executableCommand());
        if (set != _errorSuccess) return '写入自启动项失败（Win32 错误 $set）。';
        return null;
      } finally {
        _regCloseKey(keyPtr.value);
      }
    } catch (error) {
      return '设置开机自启动异常：$error';
    } finally {
      calloc.free(keyPtr);
    }
  }

  /// 优先使用「登录时触发、最高权限」的计划任务（Release 下不弹 UAC），
  /// 无权限创建计划任务时回退到当前用户注册表启动项。
  static String? setEnabled(bool enabled) {
    if (!isSupported) return '开机自启动仅支持 Windows。';
    if (!enabled) {
      try {
        if (_taskExists()) Process.runSync('schtasks', ['/Delete', '/TN', _taskName, '/F']);
      } catch (_) {}
      final regError = _registrySetEnabled(false);
      if (_taskExists()) return '删除开机自启动计划任务失败。';
      return regError;
    }

    try {
      final create = Process.runSync(
        'schtasks',
        ['/Create', '/F', '/TN', _taskName, '/SC', 'ONLOGON', '/RL', 'HIGHEST', '/TR', executableCommand()],
      );
      if (create.exitCode == 0) {
        _registrySetEnabled(false);
        return null;
      }
    } catch (_) {}
    return _registrySetEnabled(true);
  }
}
