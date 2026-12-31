import 'dart:convert';
import 'dart:ffi' as ffi;
import 'dart:io';

import 'package:ffi/ffi.dart';
import 'package:flutter/services.dart';

const String kPawnIoMinVersion = '2.2.0.0';
const String kPawnIoBundledSha256 = '1f519a22e47187f70a1379a48ca604981c4fcf694f4e65b734aaa74a9fba3032';
const String kPawnIoAssetPath = 'assets/pawnio/PawnIO_setup.exe';

class PawnIoStatus {
  const PawnIoStatus({
    required this.installed,
    this.version,
    this.installLocation,
    required this.meetsMinimum,
  });

  final bool installed;
  final String? version;
  final String? installLocation;
  final bool meetsMinimum;

  String get summary {
    if (!installed) return '未安装';
    if (!meetsMinimum) return '已安装 ${version ?? '未知版本'}（需要 $kPawnIoMinVersion 或更高）';
    return '已安装 ${version ?? '未知版本'}';
  }
}

class PawnIoInstallResult {
  const PawnIoInstallResult({required this.success, required this.message, this.status});

  final bool success;
  final String message;
  final PawnIoStatus? status;
}

/// PawnIO 检测、内嵌安装包校验与引导安装。
class PawnIoService {
  PawnIoService({String? tempDirectory})
      : tempDirectory = tempDirectory ?? '${Directory.systemTemp.path}\\FanClutch_pawnio';

  final String tempDirectory;

  static bool get isSupported => Platform.isWindows;

  static ffi.DynamicLibrary? _advapi32;
  static ffi.DynamicLibrary _lib() => _advapi32 ??= ffi.DynamicLibrary.open('advapi32.dll');

  static const int _hkeyLocalMachine = 0x80000002;
  static const int _keyRead = 0x20019;
  static const int _keyWow64_64 = 0x0100;
  static const int _errorSuccess = 0;
  static const int _regSz = 1;

  static String? _readRegistryValue(String subKey, String valueName) {
    final lib = _lib();
    final open = lib.lookupFunction<
        ffi.Int32 Function(ffi.IntPtr, ffi.Pointer<Utf16>, ffi.Uint32, ffi.Uint32, ffi.Pointer<ffi.Pointer<ffi.Void>>),
        int Function(int, ffi.Pointer<Utf16>, int, int, ffi.Pointer<ffi.Pointer<ffi.Void>>)>('RegOpenKeyExW');
    final query = lib.lookupFunction<
        ffi.Int32 Function(
            ffi.IntPtr,
            ffi.Pointer<Utf16>,
            ffi.Pointer<ffi.Uint32>,
            ffi.Pointer<ffi.Uint32>,
            ffi.Pointer<ffi.Uint8>,
            ffi.Pointer<ffi.Uint32>),
        int Function(int, ffi.Pointer<Utf16>, ffi.Pointer<ffi.Uint32>, ffi.Pointer<ffi.Uint32>, ffi.Pointer<ffi.Uint8>,
            ffi.Pointer<ffi.Uint32>)>('RegQueryValueExW');
    final close = lib.lookupFunction<ffi.Int32 Function(ffi.IntPtr), int Function(int)>('RegCloseKey');

    final keyPtr = calloc<ffi.Pointer<ffi.Void>>();
    final keyName = subKey.toNativeUtf16();
    try {
      final opened = open(_hkeyLocalMachine, keyName, 0, _keyRead | _keyWow64_64, keyPtr);
      if (opened != _errorSuccess) return null;
      try {
        final namePtr = valueName.toNativeUtf16();
        final sizePtr = calloc<ffi.Uint32>();
        final typePtr = calloc<ffi.Uint32>();
        ffi.Pointer<ffi.Uint8>? data;
        try {
          var result = query(keyPtr.value.address, namePtr, ffi.nullptr, typePtr, ffi.nullptr, sizePtr);
          if (result != _errorSuccess || sizePtr.value == 0) return null;
          data = calloc<ffi.Uint8>(sizePtr.value);
          result = query(keyPtr.value.address, namePtr, ffi.nullptr, typePtr, data, sizePtr);
          if (result != _errorSuccess || typePtr.value != _regSz) return null;
          final bytes = data.asTypedList(sizePtr.value);
          final units = <int>[];
          for (var i = 0; i + 1 < bytes.length; i += 2) {
            final unit = bytes[i] | (bytes[i + 1] << 8);
            if (unit == 0) break;
            units.add(unit);
          }
          return String.fromCharCodes(units);
        } finally {
          calloc.free(namePtr);
          calloc.free(sizePtr);
          calloc.free(typePtr);
          if (data != null) calloc.free(data);
        }
      } finally {
        close(keyPtr.value.address);
      }
    } catch (_) {
      return null;
    } finally {
      calloc.free(keyPtr);
      calloc.free(keyName);
    }
  }

  static PawnIoStatus detect() {
    if (!isSupported) return const PawnIoStatus(installed: false, meetsMinimum: false);
    const key = r'SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\PawnIO';
    final version = _readRegistryValue(key, 'DisplayVersion');
    final location = _readRegistryValue(key, 'InstallLocation');
    final installed = version != null && version.trim().isNotEmpty;
    final meets = installed && _versionAtLeast(version.trim(), kPawnIoMinVersion);
    return PawnIoStatus(installed: installed, version: version, installLocation: location, meetsMinimum: meets);
  }

  static bool _versionAtLeast(String version, String minimum) {
    List<int> parse(String text) {
      final parts = text.split('.').map((e) => int.tryParse(e.trim()) ?? 0).toList();
      while (parts.length < 4) {
        parts.add(0);
      }
      return parts.take(4).toList();
    }

    final a = parse(version);
    final b = parse(minimum);
    for (var i = 0; i < 4; i++) {
      if (a[i] != b[i]) return a[i] > b[i];
    }
    return true;
  }

  Future<String?> _verifyBundledInstaller() async {
    Directory(tempDirectory).createSync(recursive: true);
    final file = File('$tempDirectory\\PawnIO_setup.exe');
    if (file.existsSync()) file.deleteSync();
    final data = await rootBundle.load(kPawnIoAssetPath);
    await file.writeAsBytes(data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes), flush: true);
    final hash = await _sha256(file.path);
    if (hash == null) return '无法校验内嵌 PawnIO 安装包（certutil 不可用或执行失败）。';
    if (hash.toLowerCase() != kPawnIoBundledSha256) {
      return '内嵌 PawnIO 安装包校验失败，已中止安装（SHA-256 不匹配）。';
    }
    return null;
  }

  static Future<String?> _sha256(String path) async {
    try {
      final result = await Process.run('certutil', ['-hashfile', path, 'SHA256']);
      if (result.exitCode != 0) return null;
      final lines = (result.stdout as String).split(RegExp(r'\r?\n'));
      for (final line in lines) {
        final cleaned = line.replaceAll(RegExp(r'\s'), '');
        if (RegExp(r'^[0-9a-fA-F]{64}$').hasMatch(cleaned)) return cleaned;
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  /// 解压并校验内嵌安装包，随后启动官方安装程序等待用户完成；结束后复检并清理临时文件。
  Future<PawnIoInstallResult> install() async {
    if (!isSupported) {
      return const PawnIoInstallResult(success: false, message: 'PawnIO 仅支持 Windows。');
    }
    try {
      final verifyError = await _verifyBundledInstaller();
      if (verifyError != null) {
        _cleanup();
        return PawnIoInstallResult(success: false, message: verifyError, status: detect());
      }
      final installer = '$tempDirectory\\PawnIO_setup.exe';
      final process = await Process.start(installer, const []);
      final exitCode = await process.exitCode;
      final status = detect();
      _cleanup();
      if (status.meetsMinimum) {
        return PawnIoInstallResult(success: true, message: 'PawnIO ${status.version} 安装完成。', status: status);
      }
      if (exitCode != 0) {
        return PawnIoInstallResult(
          success: false,
          message: '安装程序已退出（代码 $exitCode），PawnIO 仍未安装。可以稍后重试，当前保持只读。',
          status: status,
        );
      }
      return PawnIoInstallResult(
        success: false,
        message: '安装程序已结束，但未检测到 PawnIO $kPawnIoMinVersion 或更高版本。',
        status: status,
      );
    } catch (error) {
      _cleanup();
      return PawnIoInstallResult(success: false, message: '启动 PawnIO 安装程序失败：$error', status: detect());
    }
  }

  void _cleanup() {
    try {
      final dir = Directory(tempDirectory);
      if (dir.existsSync()) dir.deleteSync(recursive: true);
    } catch (_) {
      // 清理失败不影响结果。
    }
  }

  static String? describeError(Object error) {
    try {
      return jsonEncode({'error': error.toString()});
    } catch (_) {
      return null;
    }
  }
}
