import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/models/fan_models.dart';
import '../core/models/group_models.dart';
import '../data/profile_store.dart';
import '../data/calibration_store.dart';
import '../data/settings_store.dart';
import '../services/bridge_hardware_backend.dart';
import '../services/fan_calibrator.dart';
import '../services/hardware_backend.dart';
import '../services/windows_autostart.dart';
import '../ui/theme/app_theme.dart';
import 'fan_controller.dart';

class SensorPill {
  SensorPill({
    required this.label,
    required this.hardwareName,
    required this.hardwareType,
    this.sourceId,
    this.valueText = '—',
  });

  final String label;
  final String hardwareName;
  final String hardwareType;
  final String? sourceId;
  String valueText;
}

class CalibrationRow {
  CalibrationRow({
    required this.id,
    required this.name,
    required this.channelLine,
    required this.kind,
    required this.statusText,
    required this.canStart,
    this.isDone = false,
    this.isActive = false,
    this.progress = 0,
  });

  final String id;
  final String name;
  final String channelLine;
  final FanKind kind;
  String statusText;
  bool canStart;
  bool isDone;
  bool isActive;
  double progress;
}

/// 应用级状态：主题、导航、风扇卡片、温度胶囊、校准、群组、档案与持久化。
class AppController extends ChangeNotifier {
  AppController({
    HardwareBackend? backend,
    SettingsStore? store,
    ProfileStore? profileStore,
    CalibrationStore? calibrationStore,
  })  : backend = backend ?? DemoHardwareBackend(),
        _store = store ?? SettingsStore(),
        _profileStore = profileStore ?? ProfileStore(directoryPath: store?.directoryPath),
        _calibrationStore = calibrationStore ?? CalibrationStore(directoryPath: store?.directoryPath) {
    final saved = _store.load();
    _customThemes = [...saved.customThemes];
    _themeId = saved.themeId;
    _isDark = saved.isDark;
    _tempRefreshMs = saved.tempRefreshMs;
    _rpmRefreshMs = saved.rpmRefreshMs;
    _freeLayoutEnabled = saved.freeLayoutEnabled;
    _colorIntensity = saved.colorIntensity;
    _schemeVariant = schemeVariantFromName(saved.schemeVariant);
    _fontScale = saved.fontScale;
    _uiScale = saved.uiScale;
    _autoStart = saved.autoStart;
    _closeWindowAction = saved.closeWindowAction;
    _minimizeToTray = saved.minimizeToTray;
    _trayAnimation = saved.trayAnimation;
    _trayTooltipDetailed = saved.trayTooltipDetailed;
    _showSensorPills = saved.showSensorPills;
    _startupMinimized = saved.startupMinimized;
    _rememberWindowBounds = saved.rememberWindowBounds;
    _closeToTrayHint = saved.closeToTrayHint;
    _closeToTrayHintShown = saved.closeToTrayHintShown;
    _autoSaveOnChange = saved.autoSaveOnChange;
    _autoSaveOnExit = saved.autoSaveOnExit;
    _calibrationConcurrency = saved.calibrationConcurrency;
    _windowBounds = (saved.windowX != null &&
            saved.windowY != null &&
            saved.windowWidth != null &&
            saved.windowHeight != null)
        ? Rect.fromLTWH(saved.windowX!, saved.windowY!, saved.windowWidth!, saved.windowHeight!)
        : null;
    _calibrations = _calibrationStore.load();
    _activeProfileId = saved.activeProfileId;
    _sensorPillIds = [...saved.sensorPillIds];
    _savedPositions = {...saved.cardPositions};
    _groups = saved.groups.map((g) => g.copy()).toList();
    _profiles = _profileStore.load();
    if (!allThemes.any((t) => t.id == _themeId)) {
      _themeId = kBuiltInThemes.first.id;
      _isDark = true;
    }
    if (WindowsAutoStart.isSupported) {
      _autoStart = WindowsAutoStart.isEnabled();
    }
    _rebuildTheme();
  }

  final HardwareBackend backend;
  final SettingsStore _store;
  final ProfileStore _profileStore;
  final CalibrationStore _calibrationStore;

  late ThemeData _theme;
  ThemeData get theme => _theme;

  String _themeId = 'cyan';
  bool _isDark = true;
  late List<ThemeDefinition> _customThemes;
  late int _tempRefreshMs;
  late int _rpmRefreshMs;
  late bool _freeLayoutEnabled;
  late double _colorIntensity;
  late DynamicSchemeVariant _schemeVariant;
  late double _fontScale;
  late double _uiScale;
  late bool _autoStart;
  late CloseWindowAction _closeWindowAction;
  late bool _minimizeToTray;
  late bool _trayAnimation;
  late bool _trayTooltipDetailed;
  late bool _showSensorPills;
  late bool _startupMinimized;
  late bool _rememberWindowBounds;
  late bool _closeToTrayHint;
  late bool _closeToTrayHintShown;
  late bool _autoSaveOnChange;
  late bool _autoSaveOnExit;
  late int _calibrationConcurrency;
  Rect? _windowBounds;
  late Map<String, CalibrationEntry> _calibrations;
  Timer? _autoSaveTimer;
  String? _activeProfileId;
  late List<String> _sensorPillIds;
  late Map<String, CardPlacement> _savedPositions;
  late List<FanGroup> _groups;
  late List<ProfileData> _profiles;

  int _navIndex = 0;
  bool _initialized = false;
  bool _refreshing = false;
  bool _masterOn = false;
  String? _backendError;
  DateTime _lastTempRead = DateTime.fromMillisecondsSinceEpoch(0);
  DateTime _lastTickAt = DateTime.now();
  DateTime _lastRpmRead = DateTime.fromMillisecondsSinceEpoch(0);
  Timer? _tickTimer;
  HardwareSnapshot? _lastSnapshot;
  DateTime? _trayAlertUntil;

  final List<FanController> fans = [];
  final List<SensorPill> sensorPills = [];
  final List<SensorPill> sensorCandidates = [];
  final List<CalibrationRow> calibrationRows = [];
  List<TemperatureSourceInfo> _allSources = const [];
  int _zCounter = 10;

  bool _calibrationPanelOpen = false;
  int _calibrationActiveCount = 0;
  FanCalibrator? _activeCalibrator;

  /// 校准进行中（用于「中止」按钮置灰/点亮）。
  bool get isCalibratingActive => _calibrationActiveCount > 0;

  String? _bannerMessage;
  int _bannerSeq = 0;
  String? get bannerMessage => _bannerMessage;
  int get bannerSeq => _bannerSeq;

  int get navIndex => _navIndex;
  bool get initialized => _initialized;
  bool get isReady => backend.isReady;
  bool get isReadOnly => backend.isReadOnly;
  String? get backendError => _backendError;
  bool get isDemoBackend => backend is DemoHardwareBackend;
  bool get masterOn => _masterOn;
  bool get isDark => _isDark;
  bool get freeLayoutEnabled => _freeLayoutEnabled;
  double get colorIntensity => _colorIntensity;
  DynamicSchemeVariant get schemeVariant => _schemeVariant;
  double get fontScale => _fontScale;
  double get uiScale => _uiScale;
  bool get autoStart => _autoStart;
  CloseWindowAction get closeWindowAction => _closeWindowAction;
  bool get minimizeToTray => _minimizeToTray;
  bool get trayAnimation => _trayAnimation;
  bool get trayTooltipDetailed => _trayTooltipDetailed;
  bool get showSensorPills => _showSensorPills;
  bool get startupMinimized => _startupMinimized;
  bool get rememberWindowBounds => _rememberWindowBounds;
  bool get closeToTrayHint => _closeToTrayHint;
  bool get closeToTrayHintShown => _closeToTrayHintShown;
  bool get autoSaveOnChange => _autoSaveOnChange;
  bool get autoSaveOnExit => _autoSaveOnExit;
  Rect? get windowBounds => _windowBounds;
  String get backendName => backend is DemoHardwareBackend
      ? '演示后端（模拟数据）'
      : backend is BridgeHardwareBackend
          ? 'LibreHardwareMonitor + PawnIO'
          : backend.runtimeType.toString();
  int get temperatureSourceCount => backend.temperatureSources.length;
  int get channelCount => backend.channels.length;
  int get tempRefreshMs => _tempRefreshMs;
  int get rpmRefreshMs => _rpmRefreshMs;
  bool get calibrationPanelOpen => _calibrationPanelOpen;
  bool get canStartCalibration => _calibrationActiveCount == 0;
  int get calibrationConcurrency => _calibrationConcurrency;
  bool get hasTrayAlert => _trayAlertUntil != null && DateTime.now().isBefore(_trayAlertUntil!);
  List<FanGroup> get groups => List.unmodifiable(_groups);
  List<ProfileData> get profiles => List.unmodifiable(_profiles);
  String? get activeProfileId => _activeProfileId;
  ProfileData? get activeProfile => _profiles.where((p) => p.id == _activeProfileId).firstOrNull;

  String get masterStateText {
    if (!_masterOn) return '已释放';
    final taken = fans.where((f) => f.isTakeover).length;
    return '已接管 $taken/${fans.length}';
  }

  String get currentSeedHex => currentTheme.seedHex;
  String get currentThemeName => currentTheme.name;
  String get currentThemeModeText => _isDark ? '深色模式' : '浅色模式';

  ThemeDefinition get currentTheme =>
      allThemes.firstWhere((t) => t.id == _themeId, orElse: () => kBuiltInThemes.first);

  List<ThemeDefinition> get allThemes => [...kBuiltInThemes, ..._customThemes];

  void markTrayAlert({Duration duration = const Duration(seconds: 12)}) {
    _trayAlertUntil = DateTime.now().add(duration);
    notifyListeners();
  }

  // ---------- 导航 ----------

  void setNavIndex(int index) {
    if (index == _navIndex) return;
    _navIndex = index;
    notifyListeners();
  }

  // ---------- 初始化与刷新 ----------

  Future<void> initialize() async {
    if (_initialized) return;
    _initialized = true;
    try {
      await backend.initialize();
      if (backend.isReady) {
        _backendError = null;
        _reconcileChannels(backend.channels, backend.temperatureSources);
        _restoreActiveProfile();
        _applyAllGroups();
        await _refreshHardware(temp: true, rpm: true, applyOwnership: false);
        _rebuildCalibrationRows();
        _tickTimer?.cancel();
        _tickTimer = Timer.periodic(const Duration(milliseconds: 100), (_) => _onTick());
      } else {
        _backendError = backend.lastError ?? '硬件后端初始化失败。';
        showMessage(_backendError!, alert: true);
      }
    } catch (error) {
      _backendError = '硬件初始化异常：$error';
      showMessage(_backendError!, alert: true);
    }
    notifyListeners();
  }

  void _onTick() {
    final now = DateTime.now();
    // 系统休眠/唤醒会让定时器出现明显跳变：立即停止干预并释放全部接管。
    if (now.difference(_lastTickAt).inMilliseconds > 3000 && _masterOn) {
      unawaited(releaseAllForSafety(message: '检测到系统休眠/唤醒，已释放全部风扇回系统管理。'));
    }
    _lastTickAt = now;
    final tempDue = now.difference(_lastTempRead).inMilliseconds >= _tempRefreshMs;
    final rpmDue = now.difference(_lastRpmRead).inMilliseconds >= _rpmRefreshMs;
    if (!tempDue && !rpmDue) return;
    unawaited(_refreshHardware(temp: tempDue, rpm: rpmDue));
  }

  Future<void> _refreshHardware({bool temp = true, bool rpm = true, bool applyOwnership = true}) async {
    if (_refreshing || !backend.isReady) return;
    _refreshing = true;
    try {
      final now = DateTime.now();
      if (temp) _lastTempRead = now;
      if (rpm) _lastRpmRead = now;
      final snapshot = await backend.read();
      // 校准期间接管状态由校准流程自己维护，避免刷新把临时接管当成用户接管。
      applySnapshot(snapshot,
          updateTemp: temp, updateRpm: rpm, applyOwnership: applyOwnership && _calibrationActiveCount == 0);
      if (rpm && _calibrationActiveCount == 0) {
        for (final fan in List<FanController>.of(fans)) {
          await fan.applyCurveOutputIfChanged();
        }
      }
    } catch (error) {
      // 读取失败：尝试释放全部接管并清除本地接管状态，绝不把设定值留在硬件上。
      showMessage('读取硬件失败，已释放全部风扇：$error', alert: true);
      try {
        await backend.releaseAll();
      } catch (_) {}
      for (final fan in fans) {
        fan.forceReleaseLocal();
      }
      _masterOn = false;
      notifyListeners();
    } finally {
      _refreshing = false;
    }
  }

  void applySnapshot(HardwareSnapshot snapshot, {bool updateTemp = true, bool updateRpm = true, bool applyOwnership = true}) {
    _lastSnapshot = snapshot;
    for (final fan in List<FanController>.of(fans)) {
      fan.applySnapshot(snapshot, updateTemperature: updateTemp, updateRpm: updateRpm, applyOwnership: applyOwnership);
    }
    if (updateTemp) {
      for (final pill in sensorPills) {
        final id = pill.sourceId;
        if (id != null && snapshot.temperatures.containsKey(id)) {
          pill.valueText = '${snapshot.temperatures[id]!.toStringAsFixed(1)}°C';
        } else {
          pill.valueText = '—';
        }
      }
    }
    _masterOn = fans.any((f) => f.isTakeover);
    notifyListeners();
  }

  void _reconcileChannels(List<FanChannelInfo> channels, List<TemperatureSourceInfo> sources) {
    _allSources = List.unmodifiable(sources);
    final liveIds = channels.map((c) => c.id).toSet();
    final obsolete = fans.where((f) => !liveIds.contains(f.id)).toList();
    for (final fan in obsolete) {
      fans.remove(fan);
      fan.dispose();
    }

    for (final channel in channels) {
      final existingIndex = fans.indexWhere((f) => f.id == channel.id);
      if (existingIndex >= 0) {
        fans[existingIndex].updateChannelInfo(channel, sources);
        _applyStoredCalibration(fans[existingIndex]);
      } else {
        final fan = FanController(
          backend: backend,
          channel: channel,
          temperatureSources: sources,
          onChanged: _onFanChanged,
          onError: showMessage,
        );
        final saved = _savedPositions[channel.id];
        if (saved != null) {
          fan.setCanvasPosition(saved.x, saved.y);
        } else {
          final pos = _defaultCardPosition(fans.length);
          fan.setCanvasPosition(pos.dx, pos.dy);
        }
        fans.add(fan);
        _applyStoredCalibration(fan);
      }
    }

    _buildSensorPills(sources);
    _rebuildCalibrationRows();
  }

  void _onFanChanged() {
    final nextMaster = fans.any((f) => f.isTakeover);
    if (nextMaster != _masterOn) _masterOn = nextMaster;
    _scheduleProfileAutoSave();
    notifyListeners();
  }

  void _applyStoredCalibration(FanController fan) {
    final entry = _calibrations[fan.id];
    if (entry != null) {
      fan.updateCalibration(entry.minRpm, entry.maxRpm);
    }
  }

  void _scheduleProfileAutoSave() {
    if (!_autoSaveOnChange || _activeProfileId == null) return;
    _autoSaveTimer?.cancel();
    _autoSaveTimer = Timer(const Duration(milliseconds: 900), () {
      autoSaveActiveProfile();
    });
  }

  // ---------- 总开关与安全释放 ----------

  Future<void> toggleMaster() async {
    if (_calibrationActiveCount > 0) {
      showMessage('转速校准进行中，请等校准结束后再操作总开关。');
      return;
    }
    if (!backend.isReady) {
      showMessage('硬件后端未就绪，无法接管。', alert: true);
      return;
    }
    if (_masterOn) {
      await releaseAllForSafety(showSuccess: true);
      return;
    }

    final targets = fans.where((f) => f.isWritable && !f.isCalibrating).toList();
    if (targets.isEmpty) {
      showMessage('没有可接管的通道。');
      return;
    }
    var failed = false;
    String? failure;
    for (final fan in targets) {
      final ok = await fan.setTakeoverAsync(true);
      if (!ok) {
        failed = true;
        failure ??= fan.name;
        break;
      }
    }
    if (failed) {
      await releaseAllForSafety(message: '接管失败（$failure），已释放全部风扇。');
      return;
    }
    _masterOn = fans.any((f) => f.isTakeover);
    notifyListeners();
    showMessage('已接管全部风扇');
  }

  Future<void> releaseAllForSafety({bool showSuccess = false, String? message}) async {
    final result = await backend.releaseAll();
    if (backend.isReady) {
      try {
        final snapshot = await backend.read();
        applySnapshot(snapshot);
      } catch (_) {}
    }
    _masterOn = fans.any((f) => f.isTakeover);
    notifyListeners();
    if (message != null) {
      showMessage(result.success ? message : '释放失败：${result.error ?? '未知错误'}', alert: true);
    } else if (showSuccess) {
      showMessage(result.success ? '已释放全部风扇' : '释放失败：${result.error ?? '未知错误'}',
          alert: !result.success);
    } else if (!result.success) {
      showMessage('释放失败：${result.error ?? '未知错误'}', alert: true);
    }
  }

  /// 通知真实硬件桥关闭（退出时释放后调用）。
  Future<void> shutdownBackend() async {
    final b = backend;
    if (b is BridgeHardwareBackend) {
      await b.shutdown();
    }
  }

  /// 退出前释放全部风扇；返回非空字符串表示释放失败。
  Future<String?> releaseForExit() async {
    _tickTimer?.cancel();
    _tickTimer = null;
    _autoSaveTimer?.cancel();
    if (_autoSaveOnExit) autoSaveActiveProfile();
    // 未接管任何通道时跳过释放流程：硬件上没有本应用写入的设定值，
    // 且硬件桥对未操作通道的 Default 控制权校验可能返回无关错误，
    // 不应阻止窗口关闭。
    if (!_masterOn && !fans.any((f) => f.isTakeover)) return null;
    try {
      final result = await backend.releaseAll();
      if (!result.success) {
        final error = '退出释放失败：${result.error ?? '未知错误'}';
        _appendErrorLog(error);
        markTrayAlert();
        return error;
      }
      return null;
    } catch (error) {
      final text = '退出释放异常：$error';
      _appendErrorLog(text);
      markTrayAlert();
      return text;
    }
  }

  void _appendErrorLog(String message) {
    try {
      final dir = Directory(_store.directoryPath)..createSync(recursive: true);
      final file = File('${dir.path}\\app.log');
      file.writeAsStringSync('${DateTime.now().toIso8601String()} $message\n', mode: FileMode.append);
    } catch (_) {}
  }

  // ---------- 校准 ----------

  void openCalibrationPanel() {
    _calibrationPanelOpen = true;
    _rebuildCalibrationRows();
    notifyListeners();
  }

  void closeCalibrationPanel() {
    if (_calibrationActiveCount > 0) return;
    _calibrationPanelOpen = false;
    notifyListeners();
  }

  void _rebuildCalibrationRows() {
    final existing = {for (final row in calibrationRows) row.id: row};
    calibrationRows.clear();
    for (final fan in fans) {
      final prev = existing[fan.id];
      final max = fan.hardwareMaxRpm;
      final min = fan.hardwareMinRpm;
      final calibratable = _canCalibrate(fan);
      final status = !calibratable
          ? (fan.isWritable ? '无转速反馈，不可校准' : '只读通道，不可校准')
          : (max != null && max > 0
              ? (min != null ? '${_formatInt(min)}–${_formatInt(max)} RPM' : '${_formatInt(max)} RPM')
              : '待校准');
      calibrationRows.add(CalibrationRow(
        id: fan.id,
        name: fan.name,
        channelLine: fan.channelLine,
        kind: fan.kind,
        statusText: prev?.isActive == true ? prev!.statusText : status,
        canStart: _calibrationActiveCount == 0 && calibratable,
        isDone: calibratable && max != null && max > 0,
        isActive: prev?.isActive ?? false,
        progress: prev?.isActive == true ? prev!.progress : 0,
      ));
    }
  }

  /// 可校准 = 可写且当前能读到转速反馈。
  bool _canCalibrate(FanController fan) => fan.isWritable && fan.liveRpm != null;

  CalibrationRow? _calibrationRow(String channelId) =>
      calibrationRows.where((row) => row.id == channelId).firstOrNull;

  Future<void> calibrateChannelById(String id) async {
    if (_calibrationActiveCount > 0) return;
    final fan = fans.where((f) => f.id == id).firstOrNull;
    if (fan == null) return;
    if (!_canCalibrate(fan)) {
      showMessage('${fan.name} 无法校准：${fan.isWritable ? '没有转速反馈' : '通道只读'}。', alert: true);
      return;
    }
    await _runCalibration([id]);
  }

  Future<void> calibrateAll() async {
    if (_calibrationActiveCount > 0) return;
    final targets = [for (final fan in fans) if (_canCalibrate(fan)) fan.id];
    if (targets.isEmpty) {
      showMessage('没有可校准的通道：需要可写且有转速反馈。', alert: true);
      return;
    }
    await _runCalibration(targets);
  }

  /// 分批并发校准：每批同时全力加速保持 5 秒取样最高速，再同时降到最低保持 5 秒取样最低速，
  /// 之后把这批释放回系统自动管理再测下一批。
  Future<void> _runCalibration(List<String> channelIds) async {
    if (backend.isReadOnly) {
      showMessage(backend.lastError ?? '只读模式，无法校准。', alert: true);
      return;
    }
    if (!backend.isReady) {
      showMessage('硬件后端未就绪，无法校准。', alert: true);
      return;
    }

    final targets = [
      for (final id in channelIds) fans.where((f) => f.id == id).firstOrNull,
    ].whereType<FanController>().toList();

    _calibrationActiveCount++;
    for (final fan in targets) {
      if (fan.isTakeover) await fan.setTakeoverAsync(false);
      fan.beginCalibration();
    }
    for (final fan in targets) {
      final row = _calibrationRow(fan.id);
      row?.isActive = true;
      row?.isDone = false;
      row?.progress = 0;
      row?.statusText = '排队中';
      row?.canStart = false;
    }
    notifyListeners();

    List<FanCalibrationSample> samples;
    final calibrator = FanCalibrator(backend: backend, concurrency: _calibrationConcurrency);
    _activeCalibrator = calibrator;
    try {
      samples = await calibrator.run(
        targets.map((fan) => fan.id).toList(),
        onProgress: (id, phase, percent) {
          fans.where((f) => f.id == id).firstOrNull?.updateCalibrationProgress(percent);
          final row = _calibrationRow(id);
          if (row != null) {
            row.progress = percent;
            row.statusText =
                '${phase == CalibrationPhase.spinUp ? '加速' : '减速'}采样 ${percent.round()}%';
          }
          notifyListeners();
        },
      );
    } catch (error) {
      samples = const [];
      showMessage('转速校准异常：$error', alert: true);
    } finally {
      _activeCalibrator = null;
      for (final fan in targets) {
        fan.endCalibration();
      }
    }

    var calibrated = 0;
    var failed = 0;
    final aborted = calibrator.isAbortRequested;
    try {
      for (final sample in samples) {
        final fan = fans.where((f) => f.id == sample.channelId).firstOrNull;
        final row = _calibrationRow(sample.channelId);
        if (row != null) {
          row.isActive = false;
          row.isDone = sample.success;
          row.progress = sample.success ? 100 : 0;
        }
        if (sample.success) {
          final min = sample.minRpm ?? 0;
          final max = sample.maxRpm!;
          fan?.updateCalibration(min, max);
          _calibrations[sample.channelId] = CalibrationEntry(minRpm: min, maxRpm: max);
          row?.statusText = '${_formatInt(min)}–${_formatInt(max)} RPM';
          calibrated++;
        } else {
          failed++;
          row?.statusText = '校准失败';
          showMessage('${fan?.name ?? sample.channelId} 校准失败：${sample.error ?? '未获得稳定转速。'}', alert: true);
        }
        if (sample.releaseError != null) {
          showMessage('${fan?.name ?? sample.channelId} 校准后恢复系统自动管理失败：${sample.releaseError}', alert: true);
        }
      }
      if (calibrated > 0) _calibrationStore.save(_calibrations);
    } finally {
      _calibrationActiveCount--;
      // 中止后把未轮到/未完成的目标复位回未校准（界面回「待校准」），避免残留「校准中」蒙版。
      if (aborted) {
        for (final fan in targets) {
          if (!_calibrations.containsKey(fan.id)) {
            fan.resetCalibration();
          }
        }
      }
      _rebuildCalibrationRows();
      _applyAllGroups();
      notifyListeners();
    }

    if (aborted) {
      showMessage('已中止校准：已完成 $calibrated 路，其余通道已释放回系统自动管理', alert: true);
    } else if (calibrated > 0 && failed == 0) {
      showMessage('转速校准完成：$calibrated 路通道，已恢复系统自动管理');
    }
  }

  /// 中止正在进行的校准：置位后当前批次在 finally 里照常释放回系统/BIOS 自动管理，
  /// 然后立即停止、不再开下一批；未完成的通道界面复位回未校准状态。
  void abortCalibration() {
    final calibrator = _activeCalibrator;
    if (calibrator == null) return;
    calibrator.requestAbort();
    showMessage('正在中止校准，释放当前批次…');
  }

  // ---------- 温度胶囊 ----------

  bool get hasSensorCandidates => sensorCandidates.isNotEmpty;

  void _buildSensorPills(List<TemperatureSourceInfo> sources) {
    var ids = [..._sensorPillIds];
    if (ids.isEmpty && sources.isNotEmpty) {
      final cpu = _firstWhereOrNull(sources, (s) => s.name.toLowerCase().contains('tctl/tdie')) ??
          _firstWhereOrNull(sources, (s) => s.hardwareType == 'Cpu');
      final gpu = _firstWhereOrNull(sources, (s) => s.name.toLowerCase().contains('gpu core'));
      final sys = _firstWhereOrNull(
          sources, (s) => s.hardwareType == 'SuperIO' && s.name.toLowerCase().contains('system'));
      ids = [if (cpu != null) cpu.id, if (gpu != null) gpu.id, if (sys != null) sys.id];
      _sensorPillIds = [...ids];
      _persist();
    }

    sensorPills.clear();
    for (final id in ids) {
      final source = _firstWhereOrNull(sources, (s) => s.id == id);
      if (source == null) continue;
      final pill = SensorPill(
        label: _shortLabel(source),
        hardwareName: source.hardwareName,
        hardwareType: source.hardwareType,
        sourceId: source.id,
      );
      final value = _lastSnapshot?.temperatures[source.id];
      if (value != null) pill.valueText = '${value.toStringAsFixed(1)}°C';
      sensorPills.add(pill);
    }

    sensorCandidates.clear();
    for (final source in sources) {
      if (_sensorPillIds.contains(source.id)) continue;
      sensorCandidates.add(SensorPill(
        label: source.name,
        hardwareName: source.hardwareName,
        hardwareType: source.hardwareType,
        sourceId: source.id,
      ));
    }
  }

  void addSensorPill(SensorPill candidate) {
    final id = candidate.sourceId;
    if (id == null || _sensorPillIds.contains(id)) return;
    _sensorPillIds.add(id);
    final source = _firstWhereOrNull(_allSources, (s) => s.id == id);
    if (source != null) {
      final pill = SensorPill(
        label: _shortLabel(source),
        hardwareName: source.hardwareName,
        hardwareType: source.hardwareType,
        sourceId: source.id,
      );
      final value = _lastSnapshot?.temperatures[source.id];
      if (value != null) pill.valueText = '${value.toStringAsFixed(1)}°C';
      sensorPills.add(pill);
    }
    sensorCandidates.removeWhere((c) => c.sourceId == id);
    _persist();
    notifyListeners();
  }

  static String _shortLabel(TemperatureSourceInfo source) {
    if (source.name.toLowerCase().contains('tctl/tdie')) return 'CPU';
    if (source.name.toLowerCase().contains('gpu core')) return 'GPU';
    final name = source.name;
    return name.length > 8 ? name.substring(0, 8) : name;
  }

  // ---------- 卡片布局 ----------

  static const double cardWidth = 264;
  static const double cardGap = 12;
  // 自由摆放默认每行占位高度：卡片加高（曲线图区域 176）后同步抬高，避免默认两行重叠。
  static const double defaultCardHeight = 500;

  static Offset _defaultCardPosition(int index) {
    const columns = 4;
    final col = index % columns;
    final row = index ~/ columns;
    return Offset(col * (cardWidth + cardGap), row * (defaultCardHeight + cardGap));
  }

  void bringFanToFront(FanController fan) {
    fan.setZIndex(++_zCounter);
  }

  void moveFan(FanController fan, double x, double y) {
    fan.setCanvasPosition(x, y);
  }

  void commitLayout() {
    _persist();
  }

  void resetCardPositions() {
    _savedPositions.clear();
    for (var i = 0; i < fans.length; i++) {
      final pos = _defaultCardPosition(i);
      fans[i].setCanvasPosition(pos.dx, pos.dy);
      fans[i].setZIndex(0);
    }
    _persist();
    notifyListeners();
    showMessage('已恢复默认卡片位置');
  }

  // ---------- 主题 ----------

  void selectTheme(String id) {
    if (id == _themeId) return;
    if (!allThemes.any((t) => t.id == id)) return;
    _themeId = id;
    _rebuildTheme();
    _persist();
    notifyListeners();
  }

  void setDark(bool isDark) {
    if (_isDark == isDark) return;
    _isDark = isDark;
    _rebuildTheme();
    _persist();
    notifyListeners();
  }

  void setColorIntensity(double value) {
    final clamped = value.clamp(0.0, 1.0).toDouble();
    if ((_colorIntensity - clamped).abs() < 1e-4) return;
    _colorIntensity = clamped;
    _rebuildTheme();
    _persist();
    notifyListeners();
  }

  void setSchemeVariant(DynamicSchemeVariant value) {
    if (_schemeVariant == value) return;
    _schemeVariant = value;
    _rebuildTheme();
    _persist();
    notifyListeners();
  }

  void addCustomTheme(String name, String seedHex) {
    final id = 'custom-${DateTime.now().microsecondsSinceEpoch.toRadixString(16)}';
    _customThemes.add(ThemeDefinition(id: id, name: name.trim(), seedHex: seedHex.toUpperCase(), builtin: false));
    _themeId = id;
    _rebuildTheme();
    _persist();
    notifyListeners();
    showMessage('已添加主题 ${name.trim()}');
  }

  void _rebuildTheme() {
    _theme = buildAppTheme(
      seedHex: currentTheme.seedHex,
      brightness: _isDark ? Brightness.dark : Brightness.light,
      colorIntensity: _colorIntensity,
      variant: _schemeVariant,
    );
  }

  // ---------- 设置 ----------

  void setFreeLayoutEnabled(bool value) {
    if (_freeLayoutEnabled == value) return;
    _freeLayoutEnabled = value;
    _persist();
    notifyListeners();
    showMessage(value ? '已开启卡片自由摆放' : '已关闭卡片自由摆放，恢复自动换行');
  }

  void setTempRefreshMs(int value) {
    final clamped = value.clamp(250, 3000);
    if (_tempRefreshMs == clamped) return;
    _tempRefreshMs = clamped;
    _persist();
    notifyListeners();
  }

  void setRpmRefreshMs(int value) {
    final clamped = value.clamp(250, 2000);
    if (_rpmRefreshMs == clamped) return;
    _rpmRefreshMs = clamped;
    _persist();
    notifyListeners();
  }

  void setFontScale(double value) {
    final clamped = (value * 100).roundToDouble() / 100.0;
    final next = clamped.clamp(0.85, 1.40).toDouble();
    if ((_fontScale - next).abs() < 1e-4) return;
    _fontScale = next;
    _persist();
    notifyListeners();
  }

  void setUiScale(double value) {
    final clamped = (value * 100).roundToDouble() / 100.0;
    final next = clamped.clamp(0.80, 1.25).toDouble();
    if ((_uiScale - next).abs() < 1e-4) return;
    _uiScale = next;
    _persist();
    notifyListeners();
  }

  Future<void> setAutoStart(bool value) async {
    if (!WindowsAutoStart.isSupported) {
      showMessage('开机自启动仅支持 Windows。', alert: true);
      return;
    }
    final error = WindowsAutoStart.setEnabled(value);
    if (error != null) {
      _autoStart = WindowsAutoStart.isEnabled();
      showMessage(error, alert: true);
      notifyListeners();
      return;
    }
    _autoStart = value;
    _persist();
    notifyListeners();
    showMessage(value ? '已开启开机自启动' : '已关闭开机自启动');
  }

  void setCloseWindowAction(CloseWindowAction value) {
    if (_closeWindowAction == value) return;
    _closeWindowAction = value;
    _persist();
    notifyListeners();
    showMessage('关闭窗口：${value.label}');
  }

  void setMinimizeToTray(bool value) {
    if (_minimizeToTray == value) return;
    _minimizeToTray = value;
    _persist();
    notifyListeners();
  }

  void setTrayAnimation(bool value) {
    if (_trayAnimation == value) return;
    _trayAnimation = value;
    _persist();
    notifyListeners();
  }

  void setTrayTooltipDetailed(bool value) {
    if (_trayTooltipDetailed == value) return;
    _trayTooltipDetailed = value;
    _persist();
    notifyListeners();
  }

  void setShowSensorPills(bool value) {
    if (_showSensorPills == value) return;
    _showSensorPills = value;
    _persist();
    notifyListeners();
    showMessage(value ? '已显示控制台温度胶囊' : '已隐藏控制台温度胶囊');
  }

  void setStartupMinimized(bool value) {
    if (_startupMinimized == value) return;
    _startupMinimized = value;
    _persist();
    notifyListeners();
  }

  void setRememberWindowBounds(bool value) {
    if (_rememberWindowBounds == value) return;
    _rememberWindowBounds = value;
    if (!value) _windowBounds = null;
    _persist();
    notifyListeners();
  }

  void setCloseToTrayHint(bool value) {
    if (_closeToTrayHint == value) return;
    _closeToTrayHint = value;
    _persist();
    notifyListeners();
  }

  void markCloseToTrayHintShown() {
    if (_closeToTrayHintShown) return;
    _closeToTrayHintShown = true;
    _persist();
  }

  void setAutoSaveOnChange(bool value) {
    if (_autoSaveOnChange == value) return;
    _autoSaveOnChange = value;
    _persist();
    notifyListeners();
  }

  void setAutoSaveOnExit(bool value) {
    if (_autoSaveOnExit == value) return;
    _autoSaveOnExit = value;
    _persist();
    notifyListeners();
  }

  void updateWindowBounds(Rect bounds) {
    if (!_rememberWindowBounds) return;
    if (_windowBounds != null &&
        (_windowBounds!.left - bounds.left).abs() < 1 &&
        (_windowBounds!.top - bounds.top).abs() < 1 &&
        (_windowBounds!.width - bounds.width).abs() < 1 &&
        (_windowBounds!.height - bounds.height).abs() < 1) {
      return;
    }
    _windowBounds = bounds;
    _persist();
  }

  /// 重新探测硬件（重新初始化后端并核对通道/温度源）。
  Future<void> redetectHardware() async {
    try {
      await backend.initialize();
      if (backend.isReady) {
        _backendError = null;
        _reconcileChannels(backend.channels, backend.temperatureSources);
        await _refreshHardware(temp: true, rpm: true, applyOwnership: false);
        _rebuildCalibrationRows();
        showMessage('硬件重新探测完成：${backend.channels.length} 路风扇，${backend.temperatureSources.length} 个温度源');
      } else {
        _backendError = backend.lastError ?? '硬件后端初始化失败。';
        showMessage(_backendError!, alert: true);
      }
    } catch (error) {
      _backendError = '硬件探测异常：$error';
      showMessage(_backendError!, alert: true);
    }
    notifyListeners();
  }

  /// 清除全部校准数据并恢复通道原始转速范围。
  void clearCalibrationData() {
    _calibrations.clear();
    _calibrationStore.clear();
    for (final fan in fans) {
      fan.resetCalibration();
    }
    _rebuildCalibrationRows();
    _applyAllGroups();
    notifyListeners();
    showMessage('已清除校准数据');
  }

  void setCalibrationConcurrency(int value) {
    final clamped = value.clamp(1, 8);
    if (_calibrationConcurrency == clamped) return;
    _calibrationConcurrency = clamped;
    _persist();
    notifyListeners();
  }

  /// 重置界面与行为设置；保留主题自定义、配置档案、群组与校准数据。
  void resetUiSettings() {
    _tempRefreshMs = 1000;
    _rpmRefreshMs = 500;
    _freeLayoutEnabled = true;
    _fontScale = 1.12;
    _uiScale = 1.0;
    _closeWindowAction = CloseWindowAction.tray;
    _minimizeToTray = true;
    _trayAnimation = true;
    _trayTooltipDetailed = true;
    _showSensorPills = true;
    _startupMinimized = false;
    _rememberWindowBounds = true;
    _closeToTrayHint = true;
    _closeToTrayHintShown = false;
    _autoSaveOnChange = true;
    _autoSaveOnExit = true;
    _calibrationConcurrency = 4;
    resetCardPositions();
    _persist();
    notifyListeners();
    showMessage('已重置界面与行为设置');
  }

  void resetAllSettings() {
    final autoStartError = WindowsAutoStart.isSupported ? WindowsAutoStart.setEnabled(false) : null;
    _themeId = kBuiltInThemes.first.id;
    _isDark = true;
    _colorIntensity = 0.65;
    _schemeVariant = kDefaultSchemeVariant;
    _tempRefreshMs = 1000;
    _rpmRefreshMs = 500;
    _freeLayoutEnabled = true;
    _fontScale = 1.12;
    _uiScale = 1.0;
    _autoStart = false;
    _closeWindowAction = CloseWindowAction.tray;
    _minimizeToTray = true;
    _trayAnimation = true;
    _trayTooltipDetailed = true;
    _showSensorPills = true;
    _startupMinimized = false;
    _rememberWindowBounds = true;
    _closeToTrayHint = true;
    _closeToTrayHintShown = false;
    _autoSaveOnChange = true;
    _autoSaveOnExit = true;
    _calibrationConcurrency = 4;
    _windowBounds = null;
    _customThemes.clear();
    _groups.clear();
    _activeProfileId = null;
    resetCardPositions();
    _rebuildTheme();
    _persist();
    notifyListeners();
    showMessage(autoStartError == null ? '已恢复默认设置' : '已恢复默认设置（自启动清理失败：$autoStartError）',
        alert: autoStartError != null);
  }

  // ---------- 群组 ----------

  FanGroup? _groupById(String id) => _groups.where((g) => g.id == id).firstOrNull;

  FanGroup? groupForFan(String fanId) {
    for (final group in _groups) {
      if (group.memberIds.contains(fanId)) return group;
    }
    return null;
  }

  List<FanController> groupMembers(String groupId) {
    final group = _groupById(groupId);
    if (group == null) return const [];
    return fans.where((f) => group.memberIds.contains(f.id)).toList();
  }

  /// 群组手动 RPM 的可调区间：上限取成员中最高的转速上限，下限取成员中最高的转速下限。
  /// 下发时每台风扇再按自身可达区间收敛，因此这个区间只用于描述滑条范围。
  ({double min, double max}) groupRpmRange(String groupId) {
    final withRpm = groupMembers(groupId).where((f) => f.effectiveMaxRpm > 0).toList();
    if (withRpm.isEmpty) return (min: 0, max: 0);
    final max = withRpm.map((f) => f.effectiveMaxRpm).reduce(math.max);
    final min = withRpm.map((f) => f.effectiveMinRpm).reduce(math.max);
    return (min: math.min(min, max), max: max);
  }

  /// 群组当前目标转速；尚未设定时取区间中点。
  double groupManualRpm(String groupId) {
    final range = groupRpmRange(groupId);
    final fallback = range.max > range.min ? (range.min + range.max) / 2 : range.max;
    final raw = _groupById(groupId)?.manualRpm ?? fallback;
    return raw.clamp(range.min, range.max).toDouble();
  }

  void addGroup(String name) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return;
    final group = FanGroup(
      id: 'group-${DateTime.now().microsecondsSinceEpoch.toRadixString(16)}',
      name: trimmed,
    );
    _groups.add(group);
    _persist();
    notifyListeners();
    showMessage('已创建群组「$trimmed」');
  }

  void renameGroup(String id, String name) {
    final group = _groupById(id);
    final trimmed = name.trim();
    if (group == null || trimmed.isEmpty || group.name == trimmed) return;
    group.name = trimmed;
    _persist();
    notifyListeners();
  }

  void deleteGroup(String id) {
    final index = _groups.indexWhere((g) => g.id == id);
    if (index < 0) return;
    _groups.removeAt(index);
    _persist();
    notifyListeners();
    showMessage('已删除群组');
  }

  void addGroupMember(String groupId, String fanId) {
    final group = _groupById(groupId);
    if (group == null || !fans.any((f) => f.id == fanId)) return;
    final previous = groupForFan(fanId);
    if (previous != null && previous.id != groupId) {
      previous.memberIds.remove(fanId);
    }
    if (!group.memberIds.contains(fanId)) group.memberIds.add(fanId);
    _applyGroup(group);
    _persist();
    notifyListeners();
  }

  void removeGroupMember(String groupId, String fanId) {
    final group = _groupById(groupId);
    if (group == null) return;
    group.memberIds.remove(fanId);
    _persist();
    notifyListeners();
  }

  /// 设定群组统一目标转速（群组只有手动 RPM 一种输出模式）。
  void setGroupManualRpm(String groupId, double rpm) {
    final group = _groupById(groupId);
    if (group == null) return;
    final range = groupRpmRange(groupId);
    final next = (range.max > range.min ? rpm.clamp(range.min, range.max) : rpm).roundToDouble();
    group.manualRpm = next;
    _applyGroup(group);
    _persist();
    notifyListeners();
  }

  void _applyAllGroups() {
    for (final group in _groups) {
      _applyGroup(group);
    }
  }

  /// 把群组设定下发给成员：写入手动 RPM 目标转速，
  /// 每台风扇按自身可达区间收敛（目标 2000 而该风扇最高 1800 时保持 1800）。
  void _applyGroup(FanGroup group) {
    final rpm = groupManualRpm(group.id);
    for (final fan in fans.where((f) => group.memberIds.contains(f.id) && f.isWritable && !f.isCalibrating)) {
      if (!fan.canUseRpm) continue;
      if (fan.mode != FanMode.manualRpm) unawaited(fan.setModeAsync(FanMode.manualRpm));
      fan.manualRpm = rpm;
    }
  }

  /// 切换群组接管。返回值仅表示操作是否成功（用于开关乐观状态回弹），
  /// 不改变“接管成功后才算接管、失败必须释放”的规则。
  Future<bool> toggleGroupTakeover(String groupId) async {
    final group = _groupById(groupId);
    if (group == null) return false;
    final members = groupMembers(groupId).where((f) => f.isWritable && !f.isCalibrating).toList();
    if (members.isEmpty) {
      showMessage('该群组没有可接管的通道。');
      return false;
    }
    final shouldRelease = members.any((f) => f.isTakeover);
    if (shouldRelease) {
      var ok = true;
      for (final fan in members) {
        ok = await fan.setTakeoverAsync(false) && ok;
      }
      _masterOn = fans.any((f) => f.isTakeover);
      notifyListeners();
      showMessage(ok ? '已释放群组「${group.name}」' : '群组释放失败，请检查硬件状态。', alert: !ok);
      return ok;
    }
    var failed = false;
    String? failure;
    for (final fan in members) {
      if (!await fan.setTakeoverAsync(true)) {
        failed = true;
        failure ??= fan.name;
        break;
      }
    }
    if (failed) {
      await releaseAllForSafety(message: '群组接管失败（$failure），已释放全部风扇。');
      return false;
    }
    _masterOn = fans.any((f) => f.isTakeover);
    notifyListeners();
    showMessage('已接管群组「${group.name}」');
    return true;
  }

  // ---------- 配置档案 ----------

  ProfileData _buildProfile({String? id, required String name}) {
    return ProfileData(
      id: id ?? 'profile-${DateTime.now().microsecondsSinceEpoch.toRadixString(16)}',
      name: name.trim().isEmpty ? '默认档案' : name.trim(),
      updatedAt: DateTime.now(),
      fans: fans.map((fan) => FanProfileState(
            fanId: fan.id,
            mode: fan.mode,
            manualPercent: fan.mode == FanMode.manualPercent ? fan.resolveOutput().percent : 50,
            manualRpm: fan.mode == FanMode.manualRpm ? (fan.resolveOutput().rpm ?? 0) : 0,
            temperatureSourceId: fan.selectedTemperatureSource?.id,
            curve: fan.curve,
          )).toList(),
      sensorPillIds: [..._sensorPillIds],
      cardPositions: {
        for (final fan in fans) fan.id: CardPlacement(fan.canvasX.roundToDouble(), fan.canvasY.roundToDouble()),
      },
      groups: _groups.map((g) => g.copy()).toList(),
      themeId: _themeId,
      isDark: _isDark,
      colorIntensity: _colorIntensity,
      schemeVariant: _schemeVariant.name,
    );
  }

  void _writeProfiles() {
    _profileStore.save(_profiles);
  }

  ProfileData saveProfile({String? name, bool asNew = false}) {
    final existing = asNew ? null : activeProfile;
    final profileName = name?.trim().isNotEmpty == true ? name!.trim() : (existing?.name ?? '默认档案');
    final snapshot = _buildProfile(id: asNew ? null : existing?.id, name: profileName);
    if (existing != null) {
      final index = _profiles.indexWhere((p) => p.id == existing.id);
      if (index >= 0) _profiles[index] = snapshot;
    } else {
      _profiles.add(snapshot);
    }
    _activeProfileId = snapshot.id;
    _writeProfiles();
    _persist();
    notifyListeners();
    showMessage('已保存档案「${snapshot.name}」');
    return snapshot;
  }

  void autoSaveActiveProfile() {
    if (_activeProfileId == null || !_profiles.any((p) => p.id == _activeProfileId)) return;
    final index = _profiles.indexWhere((p) => p.id == _activeProfileId);
    _profiles[index] = _buildProfile(id: _activeProfileId, name: _profiles[index].name);
    _writeProfiles();
  }

  void applyProfile(String id) {
    if (_masterOn) {
      showMessage('请先释放全部风扇，再套用档案。', alert: true);
      return;
    }
    final profile = _profiles.where((p) => p.id == id).firstOrNull;
    if (profile == null) return;
    _activeProfileId = profile.id;
    for (final state in profile.fans) {
      final fan = fans.where((f) => f.id == state.fanId).firstOrNull;
      if (fan == null || !fan.isWritable) continue;
      fan.setCurve(state.curve);
      final source = _firstWhereOrNull(fan.temperatureSourcesList, (s) => s.id == state.temperatureSourceId);
      if (source != null) fan.selectTemperatureSource(source);
      fan.outputPercent = state.manualPercent;
      fan.setModeAsync(state.mode);
    }
    _sensorPillIds = [...profile.sensorPillIds];
    _buildSensorPills(_allSources);
    _savedPositions = {...profile.cardPositions};
    for (final fan in fans) {
      final pos = _savedPositions[fan.id];
      if (pos != null) fan.setCanvasPosition(pos.x, pos.y);
    }
    _groups = profile.groups.map((g) => g.copy()).toList();
    if (allThemes.any((t) => t.id == profile.themeId)) _themeId = profile.themeId;
    _isDark = profile.isDark;
    _colorIntensity = profile.colorIntensity;
    _schemeVariant = schemeVariantFromName(profile.schemeVariant);
    _rebuildTheme();
    _applyAllGroups();
    _persist();
    notifyListeners();
    showMessage('已套用档案「${profile.name}」');
  }

  void _restoreActiveProfile() {
    final profile = _profiles.where((p) => p.id == _activeProfileId).firstOrNull;
    if (profile == null) return;
    for (final state in profile.fans) {
      final fan = fans.where((f) => f.id == state.fanId).firstOrNull;
      if (fan == null || !fan.isWritable) continue;
      fan.setCurve(state.curve);
      final source = _firstWhereOrNull(fan.temperatureSourcesList, (s) => s.id == state.temperatureSourceId);
      if (source != null) fan.selectTemperatureSource(source);
      fan.outputPercent = state.manualPercent;
      fan.setModeAsync(state.mode);
    }
    _sensorPillIds = [...profile.sensorPillIds];
    _buildSensorPills(_allSources);
    _groups = profile.groups.map((g) => g.copy()).toList();
    for (final fan in fans) {
      final pos = profile.cardPositions[fan.id];
      if (pos != null) fan.setCanvasPosition(pos.x, pos.y);
    }
    if (allThemes.any((t) => t.id == profile.themeId)) _themeId = profile.themeId;
    _isDark = profile.isDark;
    _colorIntensity = profile.colorIntensity;
    _schemeVariant = schemeVariantFromName(profile.schemeVariant);
    _rebuildTheme();
  }

  void renameProfile(String id, String name) {
    final profile = _profiles.where((p) => p.id == id).firstOrNull;
    final trimmed = name.trim();
    if (profile == null || trimmed.isEmpty || profile.name == trimmed) return;
    profile.name = trimmed;
    _writeProfiles();
    notifyListeners();
  }

  void deleteProfile(String id) {
    final index = _profiles.indexWhere((p) => p.id == id);
    if (index < 0) return;
    _profiles.removeAt(index);
    if (_activeProfileId == id) _activeProfileId = null;
    _writeProfiles();
    _persist();
    notifyListeners();
    showMessage('已删除档案');
  }

  // ---------- 持久化 ----------

  void _persist() {
    final positions = <String, CardPlacement>{};
    for (final fan in fans) {
      positions[fan.id] = CardPlacement(fan.canvasX.roundToDouble(), fan.canvasY.roundToDouble());
    }
    _savedPositions = positions;
    _store.save(UiSettings(
      themeId: _themeId,
      isDark: _isDark,
      tempRefreshMs: _tempRefreshMs,
      rpmRefreshMs: _rpmRefreshMs,
      freeLayoutEnabled: _freeLayoutEnabled,
      colorIntensity: _colorIntensity,
      schemeVariant: _schemeVariant.name,
      fontScale: _fontScale,
      uiScale: _uiScale,
      autoStart: _autoStart,
      closeWindowAction: _closeWindowAction,
      minimizeToTray: _minimizeToTray,
      trayAnimation: _trayAnimation,
      trayTooltipDetailed: _trayTooltipDetailed,
      showSensorPills: _showSensorPills,
      startupMinimized: _startupMinimized,
      rememberWindowBounds: _rememberWindowBounds,
      closeToTrayHint: _closeToTrayHint,
      closeToTrayHintShown: _closeToTrayHintShown,
      autoSaveOnChange: _autoSaveOnChange,
      autoSaveOnExit: _autoSaveOnExit,
      calibrationConcurrency: _calibrationConcurrency,
      windowX: _windowBounds?.left,
      windowY: _windowBounds?.top,
      windowWidth: _windowBounds?.width,
      windowHeight: _windowBounds?.height,
      activeProfileId: _activeProfileId,
      sensorPillIds: [..._sensorPillIds],
      cardPositions: positions,
      customThemes: [..._customThemes],
      groups: _groups.map((g) => g.copy()).toList(),
    ));
  }

  // ---------- 轻提示 ----------

  void showMessage(String message, {bool alert = false}) {
    _bannerMessage = message;
    _bannerSeq++;
    if (alert) markTrayAlert();
    notifyListeners();
  }

  static T? _firstWhereOrNull<T>(Iterable<T> items, bool Function(T) test) {
    for (final item in items) {
      if (test(item)) return item;
    }
    return null;
  }

  static String _formatInt(double value) {
    final text = value.round().toString();
    final buffer = StringBuffer();
    for (var i = 0; i < text.length; i++) {
      if (i > 0 && (text.length - i) % 3 == 0) buffer.write(',');
      buffer.write(text[i]);
    }
    return buffer.toString();
  }

  @override
  void dispose() {
    _tickTimer?.cancel();
    _autoSaveTimer?.cancel();
    final b = backend;
    if (b is BridgeHardwareBackend) {
      unawaited(b.shutdown());
    }
    for (final fan in fans) {
      fan.dispose();
    }
    super.dispose();
  }
}
