import 'dart:convert';
import 'dart:io';

import '../core/models/fan_models.dart';
import '../core/models/group_models.dart';
import 'settings_store.dart';

class FanProfileState {
  const FanProfileState({
    required this.fanId,
    required this.mode,
    this.manualPercent = 50,
    this.manualRpm = 0,
    this.temperatureSourceId,
    required this.curve,
  });

  final String fanId;
  final FanMode mode;
  final double manualPercent;
  final double manualRpm;
  final String? temperatureSourceId;
  final FanCurve curve;

  Map<String, dynamic> toJson() => {
        'fanId': fanId,
        'mode': mode.name,
        'manualPercent': manualPercent,
        'manualRpm': manualRpm,
        'temperatureSourceId': temperatureSourceId,
        'curve': curve.points.map((p) => {'t': p.temperatureC, 'o': p.outputPercent}).toList(),
      };

  static FanProfileState? fromJson(Map<String, dynamic> json) {
    final fanId = json['fanId'] as String?;
    if (fanId == null || fanId.isEmpty) return null;
    final mode = FanMode.values.firstWhere(
      (m) => m.name == json['mode'],
      orElse: () => FanMode.manualPercent,
    );
    final rawCurve = json['curve'];
    FanCurve? curve;
    if (rawCurve is List) {
      curve = FanCurve.tryCreate(rawCurve.whereType<Map>().map((m) => ControlPoint(
            (m['t'] as num?)?.toDouble() ?? 0,
            (m['o'] as num?)?.toDouble() ?? 0,
          )));
    }
    return FanProfileState(
      fanId: fanId,
      mode: mode,
      manualPercent: (json['manualPercent'] as num?)?.toDouble() ?? 50,
      manualRpm: (json['manualRpm'] as num?)?.toDouble() ?? 0,
      temperatureSourceId: json['temperatureSourceId'] as String?,
      curve: curve ?? FanCurve.tryCreate(const [ControlPoint(30, 30), ControlPoint(70, 80)])!,
    );
  }
}

/// 配置档案：保存风扇策略、温度胶囊、卡片位置、群组与主题。
/// 档案永不保存「接管状态」，套用时绝不下发控制。
class ProfileData {
  ProfileData({
    required this.id,
    required this.name,
    required this.updatedAt,
    List<FanProfileState>? fans,
    List<String>? sensorPillIds,
    Map<String, CardPlacement>? cardPositions,
    List<FanGroup>? groups,
    this.themeId = 'cyan',
    this.isDark = true,
    this.colorIntensity = 0.65,
    this.schemeVariant = 'content',
  })  : fans = fans ?? <FanProfileState>[],
        sensorPillIds = sensorPillIds ?? <String>[],
        cardPositions = cardPositions ?? <String, CardPlacement>{},
        groups = groups ?? <FanGroup>[];

  final String id;
  String name;
  DateTime updatedAt;
  List<FanProfileState> fans;
  List<String> sensorPillIds;
  Map<String, CardPlacement> cardPositions;
  List<FanGroup> groups;
  String themeId;
  bool isDark;
  double colorIntensity;
  String schemeVariant;

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'updatedAt': updatedAt.toIso8601String(),
        'fans': fans.map((f) => f.toJson()).toList(),
        'sensorPillIds': sensorPillIds,
        'cardPositions': cardPositions.map((k, v) => MapEntry(k, v.toJson())),
        'groups': groups.map((g) => g.toJson()).toList(),
        'themeId': themeId,
        'isDark': isDark,
        'colorIntensity': colorIntensity,
        'schemeVariant': schemeVariant,
      };

  static ProfileData? fromJson(Map<String, dynamic> json) {
    final id = json['id'] as String?;
    if (id == null || id.isEmpty) return null;
    final rawFans = json['fans'];
    final fans = <FanProfileState>[];
    if (rawFans is List) {
      for (final item in rawFans) {
        if (item is Map) {
          final state = FanProfileState.fromJson(Map<String, dynamic>.from(item));
          if (state != null) fans.add(state);
        }
      }
    }
    final rawPositions = json['cardPositions'];
    final positions = <String, CardPlacement>{};
    if (rawPositions is Map) {
      rawPositions.forEach((key, value) {
        if (value is Map) positions[key.toString()] = CardPlacement.fromJson(Map<String, dynamic>.from(value));
      });
    }
    final rawGroups = json['groups'];
    final groups = <FanGroup>[];
    if (rawGroups is List) {
      for (final item in rawGroups) {
        if (item is Map) groups.add(FanGroup.fromJson(Map<String, dynamic>.from(item)));
      }
    }
    return ProfileData(
      id: id,
      name: json['name'] as String? ?? '档案',
      updatedAt: DateTime.tryParse(json['updatedAt'] as String? ?? '') ?? DateTime.now(),
      fans: fans,
      sensorPillIds: (json['sensorPillIds'] as List?)?.map((e) => e.toString()).toList() ?? <String>[],
      cardPositions: positions,
      groups: groups,
      themeId: json['themeId'] as String? ?? 'cyan',
      isDark: json['isDark'] as bool? ?? true,
      colorIntensity: ((json['colorIntensity'] as num?)?.toDouble() ?? 0.65).clamp(0.0, 1.0),
      schemeVariant: validSchemeVariantName(json['schemeVariant'] as String?),
    );
  }
}

class ProfileStore {
  ProfileStore({String? directoryPath})
      : directoryPath = directoryPath ?? SettingsStore().directoryPath,
        filePath = '${directoryPath ?? SettingsStore().directoryPath}\\profiles.json';

  final String directoryPath;
  final String filePath;

  List<ProfileData> load() {
    try {
      final file = File(filePath);
      if (!file.existsSync()) return <ProfileData>[];
      final decoded = jsonDecode(file.readAsStringSync());
      if (decoded is! List) return <ProfileData>[];
      return decoded
          .whereType<Map>()
          .map((e) => ProfileData.fromJson(Map<String, dynamic>.from(e)))
          .whereType<ProfileData>()
          .toList();
    } catch (_) {
      return <ProfileData>[];
    }
  }

  void save(List<ProfileData> profiles) {
    try {
      Directory(directoryPath).createSync(recursive: true);
      final tempPath = '$filePath.tmp';
      File(tempPath).writeAsStringSync(
            const JsonEncoder.withIndent('  ').convert(profiles.map((p) => p.toJson()).toList()),
          );
      File(tempPath).renameSync(filePath);
    } catch (_) {
      // 档案写入失败不阻塞界面运行。
    }
  }
}
