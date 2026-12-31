import 'dart:convert';
import 'dart:io';

import 'settings_store.dart';

class CalibrationEntry {
  const CalibrationEntry({required this.minRpm, required this.maxRpm});

  final double minRpm;
  final double maxRpm;

  Map<String, dynamic> toJson() => {'min': minRpm, 'max': maxRpm};
}

/// 转速校准结果，持久化到 %APPDATA%\FanClutch\calibrations.json。
class CalibrationStore {
  CalibrationStore({String? directoryPath})
      : directoryPath = directoryPath ?? SettingsStore().directoryPath,
        filePath = '${directoryPath ?? SettingsStore().directoryPath}\\calibrations.json';

  final String directoryPath;
  final String filePath;

  Map<String, CalibrationEntry> load() {
    final result = <String, CalibrationEntry>{};
    try {
      final file = File(filePath);
      if (!file.existsSync()) return result;
      final decoded = jsonDecode(file.readAsStringSync());
      if (decoded is! Map) return result;
      decoded.forEach((key, value) {
        if (value is Map) {
          final min = (value['min'] as num?)?.toDouble();
          final max = (value['max'] as num?)?.toDouble();
          if (min != null && max != null && max > 0 && min >= 0) {
            result[key.toString()] = CalibrationEntry(minRpm: min, maxRpm: max);
          }
        }
      });
    } catch (_) {
      // 读取失败视为无校准数据。
    }
    return result;
  }

  void save(Map<String, CalibrationEntry> data) {
    try {
      Directory(directoryPath).createSync(recursive: true);
      final tempPath = '$filePath.tmp';
      File(tempPath).writeAsStringSync(
        const JsonEncoder.withIndent('  ').convert(data.map((k, v) => MapEntry(k, v.toJson()))),
      );
      File(tempPath).renameSync(filePath);
    } catch (_) {
      // 写入失败不阻塞界面。
    }
  }

  void clear() {
    try {
      final file = File(filePath);
      if (file.existsSync()) file.deleteSync();
    } catch (_) {}
  }
}
