import 'dart:math' as math;

import '../core/models/fan_models.dart';

/// 硬件后端抽象：后续接入真实驱动/服务时替换实现，界面与状态层只依赖本接口。
abstract class HardwareBackend {
  bool get isReady;
  bool get isReadOnly;
  String? get lastError;

  List<FanChannelInfo> get channels;
  List<TemperatureSourceInfo> get temperatureSources;

  Future<void> initialize();
  Future<HardwareSnapshot> read();
  Future<ControlOperationResult> applyOutput(String channelId, double percent);
  Future<ControlOperationResult> release(String channelId);
  Future<ControlOperationResult> releaseAll();
}

/// 仅用于界面预览的演示后端：不访问任何硬件，数据为模拟值。
class DemoHardwareBackend implements HardwareBackend {
  bool _ready = false;
  final bool _readOnly = false;

  final Set<String> _takeover = <String>{};
  final Map<String, double> _software = <String, double>{};
  final Map<String, FanChannelInfo> _channels = <String, FanChannelInfo>{
    '/lpc/it8686e/control/cpu_fan': const FanChannelInfo(
      id: '/lpc/it8686e/control/cpu_fan',
      name: 'CPU Fan',
      kind: FanKind.cpu,
      hardwareName: 'ITE IT8686E',
      channelLabel: 'CPU Fan',
      isWritable: true,
      hardwareMaxRpm: 1900,
      hardwareMinRpm: 520,
      defaultTemperatureSourceId: '/amdcpu/0/temperature/2',
    ),
    '/lpc/it8686e/control/system_fan_1': const FanChannelInfo(
      id: '/lpc/it8686e/control/system_fan_1',
      name: 'System Fan #1',
      kind: FanKind.system,
      hardwareName: 'ITE IT8686E',
      channelLabel: 'System Fan #1',
      isWritable: true,
      hardwareMaxRpm: 1400,
      hardwareMinRpm: 480,
      defaultTemperatureSourceId: '/lpc/it8686e/temperature/system',
    ),
    '/gpu/0/control/fan': const FanChannelInfo(
      id: '/gpu/0/control/fan',
      name: 'NVIDIA GeForce RTX 2070 Fan',
      kind: FanKind.gpu,
      hardwareName: 'NVIDIA GeForce RTX 2070',
      channelLabel: 'GPU Fan',
      isWritable: true,
      hardwareMaxRpm: 2300,
      hardwareMinRpm: 850,
      defaultTemperatureSourceId: '/gpu/0/temperature/core',
    ),
  };

  final List<TemperatureSourceInfo> _sources = const [
    TemperatureSourceInfo(id: '/amdcpu/0/temperature/2', name: 'Core (Tctl/Tdie)', hardwareName: 'AMD Ryzen 5 3600', hardwareType: 'Cpu'),
    TemperatureSourceInfo(id: '/amdcpu/0/temperature/0', name: 'CCD1 (Tdie)', hardwareName: 'AMD Ryzen 5 3600', hardwareType: 'Cpu'),
    TemperatureSourceInfo(id: '/lpc/it8686e/temperature/system', name: 'System', hardwareName: 'ITE IT8686E', hardwareType: 'SuperIO'),
    TemperatureSourceInfo(id: '/lpc/it8686e/temperature/vrm', name: 'VRM', hardwareName: 'ITE IT8686E', hardwareType: 'SuperIO'),
    TemperatureSourceInfo(id: '/gpu/0/temperature/core', name: 'GPU Core', hardwareName: 'NVIDIA GeForce RTX 2070', hardwareType: 'GpuNvidia'),
    TemperatureSourceInfo(id: '/gpu/0/temperature/hotspot', name: 'GPU Hot Spot', hardwareName: 'NVIDIA GeForce RTX 2070', hardwareType: 'GpuNvidia'),
  ];

  @override
  bool get isReady => _ready;

  @override
  bool get isReadOnly => _readOnly;

  @override
  String? get lastError => null;

  @override
  List<FanChannelInfo> get channels => _channels.values.toList(growable: false);

  @override
  List<TemperatureSourceInfo> get temperatureSources => _sources;

  @override
  Future<void> initialize() async {
    await Future<void>.delayed(const Duration(milliseconds: 250));
    _ready = true;
  }

  @override
  Future<HardwareSnapshot> read() async {
    final t = DateTime.now().millisecondsSinceEpoch / 1000.0;
    double wave(double base, double amp, double period, double phase) => base + amp * math.sin(t * 2 * math.pi / period + phase);

    final temps = <String, double>{
      '/amdcpu/0/temperature/2': _round(wave(54, 5, 23, 0.4) + 0.4 * math.sin(t * 1.7), 2),
      '/amdcpu/0/temperature/0': _round(wave(51, 4.5, 23, 0.2), 2),
      '/lpc/it8686e/temperature/system': _round(wave(38, 1.5, 31, 1.0), 2),
      '/lpc/it8686e/temperature/vrm': _round(wave(46, 3, 27, 2.1), 2),
      '/gpu/0/temperature/core': _round(wave(43, 4, 19, 0.9) + 0.3 * math.sin(t * 2.3), 2),
      '/gpu/0/temperature/hotspot': _round(wave(54, 5, 19, 0.9), 2),
    };

    final fans = <String, FanChannelState>{};
    for (final channel in _channels.values) {
      final maxRpm = channel.hardwareMaxRpm ?? 2000;
      final minRpm = channel.hardwareMinRpm ?? 0;
      final takeover = _takeover.contains(channel.id);
      final autoTemp = temps[channel.defaultTemperatureSourceId] ?? 40;
      final autoPercent = (20 + (autoTemp - 30) * 1.8).clamp(20.0, 100.0).toDouble();
      final percent = takeover ? (_software[channel.id] ?? 0) : autoPercent;
      final rpm = minRpm + percent / 100 * (maxRpm - minRpm);
      fans[channel.id] = FanChannelState(
        channelId: channel.id,
        ownership: takeover ? ControlOwnership.takeover : ControlOwnership.released,
        rpm: _round(rpm + 0.5 * math.sin(t * 3 + channel.id.length), 1),
        outputPercent: _round(percent, 1),
      );
    }

    return HardwareSnapshot(timestamp: DateTime.now(), temperatures: temps, fans: fans);
  }

  @override
  Future<ControlOperationResult> applyOutput(String channelId, double percent) async {
    if (!_ready) return ControlOperationResult.fail('硬件后端尚未初始化。');
    final channel = _channels[channelId];
    if (channel == null) return ControlOperationResult.fail('未找到风扇通道：$channelId');
    if (!channel.isWritable) return ControlOperationResult.fail('该通道只读，无法写入。');
    if (percent.isNaN || percent.isInfinite) return ControlOperationResult.fail('输出百分比无效。');
    final value = percent.clamp(0.0, 100.0).toDouble();
    _takeover.add(channelId);
    _software[channelId] = value;
    return ControlOperationResult(success: true, appliedPercent: value);
  }

  @override
  Future<ControlOperationResult> release(String channelId) async {
    if (!_channels.containsKey(channelId)) {
      return ControlOperationResult.fail('未找到风扇通道：$channelId');
    }
    _takeover.remove(channelId);
    _software.remove(channelId);
    return ControlOperationResult.ok;
  }

  @override
  Future<ControlOperationResult> releaseAll() async {
    _takeover.clear();
    _software.clear();
    return ControlOperationResult.ok;
  }

  static double _round(double value, int digits) {
    final m = math.pow(10, digits);
    return (value * m).round() / m;
  }
}
