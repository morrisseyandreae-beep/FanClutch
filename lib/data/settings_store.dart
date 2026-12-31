import 'dart:convert';
import 'dart:io';

import '../core/models/group_models.dart';

class ThemeDefinition {
  const ThemeDefinition({
    required this.id,
    required this.name,
    required this.seedHex,
    required this.builtin,
  });

  final String id;
  final String name;
  final String seedHex;
  final bool builtin;

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'seedHex': seedHex,
        'builtin': builtin,
      };

  factory ThemeDefinition.fromJson(Map<String, dynamic> json) => ThemeDefinition(
        id: json['id'] as String? ?? '',
        name: json['name'] as String? ?? '主题',
        seedHex: json['seedHex'] as String? ?? '#00BCD4',
        builtin: json['builtin'] as bool? ?? false,
      );
}

class CardPlacement {
  const CardPlacement(this.x, this.y);

  final double x;
  final double y;

  Map<String, dynamic> toJson() => {'x': x, 'y': y};

  factory CardPlacement.fromJson(Map<String, dynamic> json) => CardPlacement(
        (json['x'] as num?)?.toDouble() ?? 0,
        (json['y'] as num?)?.toDouble() ?? 0,
      );
}

const Set<String> _schemeVariantNames = {
  'tonalSpot',
  'fidelity',
  'monochrome',
  'neutral',
  'vibrant',
  'expressive',
  'content',
  'rainbow',
  'fruitSalad',
};

String validSchemeVariantName(String? name) =>
    _schemeVariantNames.contains(name) ? name! : 'content';

/// 关闭窗口按钮的行为。
enum CloseWindowAction {
  tray,
  exit;

  String get label => this == CloseWindowAction.tray ? '最小化到托盘' : '直接退出';
  static CloseWindowAction fromJson(String? text) =>
      text == 'exit' ? CloseWindowAction.exit : CloseWindowAction.tray;
  String toJson() => this == CloseWindowAction.tray ? 'tray' : 'exit';
}

/// 界面与行为偏好，持久化到 %APPDATA%\FanClutch\ui-settings.json。
class UiSettings {
  UiSettings({
    this.themeId = 'cyan',
    this.isDark = true,
    this.tempRefreshMs = 1000,
    this.rpmRefreshMs = 500,
    this.freeLayoutEnabled = true,
    this.colorIntensity = 0.65,
    this.schemeVariant = 'content',
    this.fontScale = 1.12,
    this.uiScale = 1.0,
    this.autoStart = false,
    this.closeWindowAction = CloseWindowAction.tray,
    this.minimizeToTray = true,
    this.trayAnimation = true,
    this.trayTooltipDetailed = true,
    this.showSensorPills = true,
    this.startupMinimized = false,
    this.rememberWindowBounds = true,
    this.closeToTrayHint = true,
    this.closeToTrayHintShown = false,
    this.autoSaveOnChange = true,
    this.autoSaveOnExit = true,
    this.calibrationConcurrency = 4,
    this.windowX,
    this.windowY,
    this.windowWidth,
    this.windowHeight,
    this.activeProfileId,
    List<String>? sensorPillIds,
    Map<String, CardPlacement>? cardPositions,
    List<ThemeDefinition>? customThemes,
    List<FanGroup>? groups,
  })  : sensorPillIds = sensorPillIds ?? <String>[],
        cardPositions = cardPositions ?? <String, CardPlacement>{},
        customThemes = customThemes ?? <ThemeDefinition>[],
        groups = groups ?? <FanGroup>[];

  String themeId;
  bool isDark;
  int tempRefreshMs;
  int rpmRefreshMs;
  bool freeLayoutEnabled;
  double colorIntensity;
  String schemeVariant;
  double fontScale;
  double uiScale;
  bool autoStart;
  CloseWindowAction closeWindowAction;
  bool minimizeToTray;
  bool trayAnimation;
  bool trayTooltipDetailed;
  bool showSensorPills;
  bool startupMinimized;
  bool rememberWindowBounds;
  bool closeToTrayHint;
  bool closeToTrayHintShown;
  bool autoSaveOnChange;
  bool autoSaveOnExit;
  int calibrationConcurrency;
  double? windowX;
  double? windowY;
  double? windowWidth;
  double? windowHeight;
  String? activeProfileId;
  List<String> sensorPillIds;
  Map<String, CardPlacement> cardPositions;
  List<ThemeDefinition> customThemes;
  List<FanGroup> groups;

  Map<String, dynamic> toJson() => {
        'themeId': themeId,
        'isDark': isDark,
        'tempRefreshMs': tempRefreshMs,
        'rpmRefreshMs': rpmRefreshMs,
        'freeLayoutEnabled': freeLayoutEnabled,
        'colorIntensity': colorIntensity,
        'schemeVariant': schemeVariant,
        'fontScale': fontScale,
        'uiScale': uiScale,
        'autoStart': autoStart,
        'closeWindowAction': closeWindowAction.toJson(),
        'minimizeToTray': minimizeToTray,
        'trayAnimation': trayAnimation,
        'trayTooltipDetailed': trayTooltipDetailed,
        'showSensorPills': showSensorPills,
        'startupMinimized': startupMinimized,
        'rememberWindowBounds': rememberWindowBounds,
        'closeToTrayHint': closeToTrayHint,
        'closeToTrayHintShown': closeToTrayHintShown,
        'autoSaveOnChange': autoSaveOnChange,
        'autoSaveOnExit': autoSaveOnExit,
        'calibrationConcurrency': calibrationConcurrency,
        'windowX': windowX,
        'windowY': windowY,
        'windowWidth': windowWidth,
        'windowHeight': windowHeight,
        'activeProfileId': activeProfileId,
        'sensorPillIds': sensorPillIds,
        'cardPositions': cardPositions.map((key, value) => MapEntry(key, value.toJson())),
        'customThemes': customThemes.map((t) => t.toJson()).toList(),
        'groups': groups.map((g) => g.toJson()).toList(),
      };

  factory UiSettings.fromJson(Map<String, dynamic> json) {
    final positionsRaw = json['cardPositions'];
    final positions = <String, CardPlacement>{};
    if (positionsRaw is Map) {
      positionsRaw.forEach((key, value) {
        if (value is Map) positions[key.toString()] = CardPlacement.fromJson(Map<String, dynamic>.from(value));
      });
    }
    final customRaw = json['customThemes'];
    final customs = <ThemeDefinition>[];
    if (customRaw is List) {
      for (final item in customRaw) {
        if (item is Map) customs.add(ThemeDefinition.fromJson(Map<String, dynamic>.from(item)));
      }
    }
    final groupsRaw = json['groups'];
    final groups = <FanGroup>[];
    if (groupsRaw is List) {
      for (final item in groupsRaw) {
        if (item is Map) groups.add(FanGroup.fromJson(Map<String, dynamic>.from(item)));
      }
    }
    return UiSettings(
      themeId: json['themeId'] as String? ?? 'cyan',
      isDark: json['isDark'] as bool? ?? true,
      tempRefreshMs: ((json['tempRefreshMs'] as num?)?.toInt() ?? 1000).clamp(250, 3000),
      rpmRefreshMs: ((json['rpmRefreshMs'] as num?)?.toInt() ?? 500).clamp(250, 2000),
      freeLayoutEnabled: json['freeLayoutEnabled'] as bool? ?? true,
      colorIntensity: ((json['colorIntensity'] as num?)?.toDouble() ?? 0.65).clamp(0.0, 1.0),
      schemeVariant: validSchemeVariantName(json['schemeVariant'] as String?),
      fontScale: ((json['fontScale'] as num?)?.toDouble() ?? 1.12).clamp(0.85, 1.40),
      uiScale: ((json['uiScale'] as num?)?.toDouble() ?? 1.0).clamp(0.80, 1.25),
      autoStart: json['autoStart'] as bool? ?? false,
      closeWindowAction: CloseWindowAction.fromJson(json['closeWindowAction'] as String?),
      minimizeToTray: json['minimizeToTray'] as bool? ?? true,
      trayAnimation: json['trayAnimation'] as bool? ?? true,
      trayTooltipDetailed: json['trayTooltipDetailed'] as bool? ?? true,
      showSensorPills: json['showSensorPills'] as bool? ?? true,
      startupMinimized: json['startupMinimized'] as bool? ?? false,
      rememberWindowBounds: json['rememberWindowBounds'] as bool? ?? true,
      closeToTrayHint: json['closeToTrayHint'] as bool? ?? true,
      closeToTrayHintShown: json['closeToTrayHintShown'] as bool? ?? false,
      autoSaveOnChange: json['autoSaveOnChange'] as bool? ?? true,
      autoSaveOnExit: json['autoSaveOnExit'] as bool? ?? true,
      calibrationConcurrency: ((json['calibrationConcurrency'] as num?)?.toInt() ?? 4).clamp(1, 8),
      windowX: (json['windowX'] as num?)?.toDouble(),
      windowY: (json['windowY'] as num?)?.toDouble(),
      windowWidth: (json['windowWidth'] as num?)?.toDouble(),
      windowHeight: (json['windowHeight'] as num?)?.toDouble(),
      activeProfileId: json['activeProfileId'] as String?,
      sensorPillIds: (json['sensorPillIds'] as List?)?.map((e) => e.toString()).toList() ?? <String>[],
      cardPositions: positions,
      customThemes: customs,
      groups: groups,
    );
  }
}

class SettingsStore {
  SettingsStore({String? baseDirectory})
      : directoryPath = baseDirectory ?? _defaultDirectory(),
        filePath = '${baseDirectory ?? _defaultDirectory()}\\ui-settings.json';

  final String directoryPath;
  final String filePath;

  static String _defaultDirectory() {
    final appData = Platform.environment['APPDATA'];
    if (appData == null || appData.isEmpty) return Directory.current.path;
    return '$appData\\FanClutch';
  }

  UiSettings load() {
    try {
      final file = File(filePath);
      if (!file.existsSync()) return UiSettings();
      final text = file.readAsStringSync();
      if (text.trim().isEmpty) return UiSettings();
      final decoded = jsonDecode(text);
      if (decoded is Map) return UiSettings.fromJson(Map<String, dynamic>.from(decoded));
      return UiSettings();
    } catch (_) {
      return UiSettings();
    }
  }

  void save(UiSettings settings) {
    try {
      Directory(directoryPath).createSync(recursive: true);
      final tempPath = '$filePath.tmp';
      File(tempPath).writeAsStringSync(const JsonEncoder.withIndent('  ').convert(settings.toJson()));
      File(tempPath).renameSync(filePath);
    } catch (_) {
      // 设置写入失败不阻塞界面运行。
    }
  }
}
