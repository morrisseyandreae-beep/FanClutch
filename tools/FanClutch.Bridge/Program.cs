using System.Text.Json;
using System.Text.Json.Nodes;
using LibreHardwareMonitor.Hardware;

namespace FanClutch.Bridge;

/// <summary>
/// FanClutch 硬件桥：通过标准输入/输出逐行交换 JSON，封装 LibreHardwareMonitorLib（PawnIO Super I/O + GPU）。
/// 所有硬件访问在单线程顺序执行，任何退出路径都会先释放全部接管。
/// </summary>
internal static class Program
{
    private static int Main()
    {
        var host = new HardwareHost();
        try
        {
            string? line;
            while ((line = Console.In.ReadLine()) != null)
            {
                if (string.IsNullOrWhiteSpace(line)) continue;
                var response = host.Handle(line);
                Console.Out.WriteLine(response);
                Console.Out.Flush();
            }
        }
        catch (Exception ex)
        {
            try { Console.Error.WriteLine("bridge fatal: " + ex); } catch { }
        }
        finally
        {
            host.Shutdown();
        }
        return 0;
    }
}

internal sealed class HardwareHost
{
    private readonly List<Channel> _channels = new();
    private readonly List<TemperatureBinding> _temperatures = new();
    private Computer? _computer;
    private bool _ready;
    private string? _lastError;

    private sealed class Channel
    {
        public required string Id;
        public required string Name;
        public required string Kind;
        public required string HardwareName;
        public required string ChannelLabel;
        public required bool Writable;
        public bool ReadOnly;
        public string? DefaultTemperatureSourceId;
        public ISensor? ControlSensor;
        public IControl? Control;
        public List<ISensor> FanSensors = new();
    }

    private sealed record TemperatureBinding(string Id, ISensor Sensor, string HardwareName, string HardwareType);

    public string Handle(string line)
    {
        JsonNode? idNode = null;
        try
        {
            var request = JsonNode.Parse(line)?.AsObject() ?? throw new InvalidOperationException("请求不是 JSON 对象。");
            idNode = request["id"]?.DeepClone();
            var cmd = request["cmd"]?.GetValue<string>() ?? "";
            var result = cmd switch
            {
                "init" => Init(),
                "read" => Read(),
                "apply" => Apply(request),
                "release" => Release(request),
                "releaseAll" => ReleaseAll(),
                "shutdown" => ReleaseAll(),
                _ => Error("未知命令：" + cmd),
            };
            if (idNode != null) result["id"] = idNode;
            return result.ToJsonString();
        }
        catch (Exception ex)
        {
            var error = Error(ex.Message);
            if (idNode != null) error["id"] = idNode;
            return error.ToJsonString();
        }
    }

    private static JsonObject Error(string message) => new() { ["ok"] = false, ["error"] = message };

    private JsonObject Ok() => new() { ["ok"] = true };

    private JsonObject Init()
    {
        CloseComputer();
        _channels.Clear();
        _temperatures.Clear();
        _lastError = null;
        _ready = false;

        var computer = new Computer
        {
            IsCpuEnabled = true,
            IsMotherboardEnabled = true,
            IsControllerEnabled = true,
            IsGpuEnabled = true,
        };
        try
        {
            computer.Open();
            UpdateAll(computer.Hardware);
            _computer = computer;
            Discover(computer);
            _ready = true;
        }
        catch (Exception ex)
        {
            _lastError = ex.Message;
            try { computer.Close(); } catch { }
            _computer = null;
        }

        var result = Ok();
        result["ready"] = _ready;
        result["error"] = _lastError;
        if (_ready)
        {
            result["channels"] = ChannelsJson();
            result["sources"] = SourcesJson();
        }
        return result;
    }

    private JsonArray ChannelsJson()
    {
        var array = new JsonArray();
        foreach (var c in _channels)
        {
            array.Add(new JsonObject
            {
                ["id"] = c.Id,
                ["name"] = c.Name,
                ["kind"] = c.Kind,
                ["hardwareName"] = c.HardwareName,
                ["channelLabel"] = c.ChannelLabel,
                ["isWritable"] = c.Writable && !c.ReadOnly && c.Control != null,
                ["hardwareMaxRpm"] = null,
                ["hardwareMinRpm"] = null,
                ["defaultTemperatureSourceId"] = c.DefaultTemperatureSourceId,
            });
        }
        return array;
    }

    private JsonArray SourcesJson()
    {
        var array = new JsonArray();
        foreach (var t in _temperatures)
        {
            array.Add(new JsonObject
            {
                ["id"] = t.Id,
                ["name"] = t.Sensor.Name,
                ["hardwareName"] = t.HardwareName,
                ["hardwareType"] = t.HardwareType,
            });
        }
        return array;
    }

    private JsonObject Read()
    {
        if (!_ready || _computer == null) return Error(_lastError ?? "硬件初始化失败。");
        try
        {
            UpdateAll(_computer.Hardware);
        }
        catch (Exception ex)
        {
            _lastError = "刷新失败：" + ex.Message;
            return Error(_lastError);
        }

        var temps = new JsonObject();
        foreach (var t in _temperatures)
        {
            var value = t.Sensor.Value;
            if (value is { } v && !double.IsNaN(v) && !double.IsInfinity(v))
            {
                temps[t.Id] = Math.Round(v, 2);
            }
        }

        var fans = new JsonObject();
        foreach (var c in _channels)
        {
            double? rpm = null;
            var fanSensor = c.FanSensors.FirstOrDefault();
            if (fanSensor?.Value is { } fv && !double.IsNaN(fv)) rpm = Math.Round(fv, 1);

            var takeover = c.Control != null && c.Control.ControlMode == ControlMode.Software;
            double? percent = null;
            if (takeover && c.Control != null)
            {
                percent = Math.Round(c.Control.SoftwareValue, 1);
            }
            else if (c.ControlSensor?.Value is { } av && !double.IsNaN(av))
            {
                percent = Math.Round(av, 1);
            }

            fans[c.Id] = new JsonObject
            {
                ["ownership"] = takeover ? "takeover" : "released",
                ["rpm"] = rpm,
                ["percent"] = percent,
            };
        }

        var result = Ok();
        result["temps"] = temps;
        result["fans"] = fans;
        return result;
    }

    private JsonObject Apply(JsonObject request)
    {
        if (!_ready) return Error(_lastError ?? "硬件初始化失败。");
        var channel = Find(request["channel"]?.GetValue<string>() ?? "");
        if (channel == null) return Error("未找到风扇通道。");
        if (channel.ReadOnly || !channel.Writable || channel.Control == null) return Error("该通道只读，无法写入。");

        var percent = request["percent"]?.GetValue<double>() ?? double.NaN;
        if (double.IsNaN(percent) || double.IsInfinity(percent)) return Error("输出百分比无效。");
        var value = (float)Math.Clamp(percent, 0, 100);
        try
        {
            channel.Control.SetSoftware(value);
        }
        catch (Exception ex)
        {
            try { channel.Control.SetDefault(); } catch { }
            SafeUpdate();
            channel.ReadOnly = true;
            return Error("写入失败，已释放并标记只读：" + ex.Message);
        }
        SafeUpdate();
        var accept = channel.Control.ControlMode == ControlMode.Software;
        var result = Ok();
        result["percent"] = value;
        if (!accept)
        {
            result["ok"] = false;
            result["error"] = "写入后控制模式未进入软件模式。";
        }
        return result;
    }

    private JsonObject Release(JsonObject request)
    {
        if (!_ready) return Ok();
        var channel = Find(request["channel"]?.GetValue<string>() ?? "");
        if (channel == null) return Error("未找到风扇通道。");
        var errors = ReleaseChannel(channel);
        SafeUpdate();
        return errors.Count == 0 ? Ok() : Error(string.Join("; ", errors));
    }

    private JsonObject ReleaseAll()
    {
        if (!_ready || _computer == null) return Ok();
        var errors = new List<string>();
        foreach (var channel in _channels)
        {
            if (channel.Control == null) continue;
            if (!channel.Control.ControlMode.Equals(ControlMode.Software) && !IsChannelTaken(channel)) continue;
            errors.AddRange(ReleaseChannel(channel, verify: false));
        }
        SafeUpdate();
        foreach (var channel in _channels)
        {
            if (channel.Control == null) continue;
            if (channel.Control.ControlMode != ControlMode.Default)
            {
                errors.Add($"{channel.Name}: 控制权未回到 Default（当前 {channel.Control.ControlMode}）");
            }
        }
        return errors.Count == 0 ? Ok() : Error("释放控制失败：" + string.Join("; ", errors));
    }

    private bool IsChannelTaken(Channel channel) => channel.Control?.ControlMode == ControlMode.Software;

    private List<string> ReleaseChannel(Channel channel, bool verify = true)
    {
        var errors = new List<string>();
        if (channel.Control == null) return errors;
        try
        {
            channel.Control.SetDefault();
        }
        catch (Exception ex)
        {
            errors.Add($"{channel.Name}: {ex.Message}");
        }
        if (verify)
        {
            SafeUpdate();
            if (channel.Control.ControlMode != ControlMode.Default)
            {
                errors.Add($"{channel.Name}: 控制权未回到 Default（当前 {channel.Control.ControlMode}）");
            }
        }
        return errors;
    }

    private Channel? Find(string id) => _channels.FirstOrDefault(c => c.Id == id);

    public void Shutdown()
    {
        try { ReleaseAll(); } catch { }
        CloseComputer();
    }

    private void CloseComputer()
    {
        if (_computer == null) return;
        try { _computer.Close(); } catch { }
        _computer = null;
        _ready = false;
    }

    private void SafeUpdate()
    {
        if (_computer == null) return;
        try { UpdateAll(_computer.Hardware); } catch { }
    }

    private static void UpdateAll(IEnumerable<IHardware> hardware)
    {
        foreach (var hw in hardware)
        {
            hw.Update();
            UpdateAll(hw.SubHardware);
        }
    }

    private static IEnumerable<IHardware> Flatten(IEnumerable<IHardware> roots)
    {
        foreach (var hw in roots)
        {
            yield return hw;
            foreach (var sub in Flatten(hw.SubHardware))
            {
                yield return sub;
            }
        }
    }

    private void Discover(Computer computer)
    {
        var hardware = Flatten(computer.Hardware).ToList();
        var cpu = hardware.FirstOrDefault(h => h.HardwareType == HardwareType.Cpu);
        var superIo = hardware.FirstOrDefault(h => h.HardwareType == HardwareType.SuperIO);
        var gpu = hardware.FirstOrDefault(h => h.HardwareType is HardwareType.GpuNvidia or HardwareType.GpuAmd or HardwareType.GpuIntel);

        DiscoverTemperatures(cpu);
        DiscoverTemperatures(superIo);
        DiscoverTemperatures(gpu);
        foreach (var controller in hardware.Where(h => h.HardwareType == HardwareType.Cooler || h.HardwareType == HardwareType.EmbeddedController))
        {
            DiscoverTemperatures(controller);
        }

        var cpuDefaultTemp = FindTemperatureId(cpu, "Tctl/Tdie")
            ?? _temperatures.FirstOrDefault(t => t.Id.StartsWith("/amdcpu", StringComparison.OrdinalIgnoreCase))?.Id
            ?? _temperatures.FirstOrDefault(t => t.HardwareType == nameof(HardwareType.Cpu))?.Id;
        var sysDefaultTemp = FindTemperatureId(superIo, "System");
        var gpuDefaultTemp = FindTemperatureId(gpu, "GPU Core")
            ?? _temperatures.FirstOrDefault(t => t.Id.StartsWith("/gpu", StringComparison.OrdinalIgnoreCase))?.Id;

        if (superIo != null)
        {
            var controls = superIo.Sensors.Where(s => s.SensorType == SensorType.Control && s.Control != null).OrderBy(s => s.Index).ToList();
            var controlNames = new HashSet<string>(controls.Select(c => c.Name), StringComparer.OrdinalIgnoreCase);
            foreach (var sensor in controls)
            {
                var fanSensor = superIo.Sensors.FirstOrDefault(s => s.SensorType == SensorType.Fan && s.Name == sensor.Name);
                var isCpu = sensor.Name.Contains("CPU", StringComparison.OrdinalIgnoreCase);
                var present = isCpu || (fanSensor?.Value ?? 0) > 50;
                if (!present) continue;

                var kind = isCpu ? "cpu"
                    : sensor.Name.Contains("Pump", StringComparison.OrdinalIgnoreCase) ? "pump"
                    : sensor.Name.Contains("VRM", StringComparison.OrdinalIgnoreCase) ? "vrm"
                    : "system";

                _channels.Add(new Channel
                {
                    Id = sensor.Identifier.ToString(),
                    Name = sensor.Name,
                    Kind = kind,
                    HardwareName = superIo.Name,
                    ChannelLabel = sensor.Name,
                    Writable = true,
                    DefaultTemperatureSourceId = kind == "cpu" ? cpuDefaultTemp : sysDefaultTemp,
                    ControlSensor = sensor,
                    Control = sensor.Control,
                    FanSensors = fanSensor != null ? new List<ISensor> { fanSensor } : new List<ISensor>(),
                });
            }

            foreach (var fanSensor in superIo.Sensors.Where(s => s.SensorType == SensorType.Fan).OrderBy(s => s.Index))
            {
                if (controlNames.Contains(fanSensor.Name)) continue;
                if ((fanSensor.Value ?? 0) <= 50) continue;
                _channels.Add(new Channel
                {
                    Id = fanSensor.Identifier.ToString(),
                    Name = fanSensor.Name,
                    Kind = "system",
                    HardwareName = superIo.Name,
                    ChannelLabel = fanSensor.Name,
                    Writable = false,
                    ReadOnly = true,
                    DefaultTemperatureSourceId = sysDefaultTemp,
                    FanSensors = new List<ISensor> { fanSensor },
                });
            }
        }

        if (gpu != null)
        {
            var controls = gpu.Sensors.Where(s => s.SensorType == SensorType.Control && s.Control != null).OrderBy(s => s.Index).ToList();
            var controlNames = new HashSet<string>(controls.Select(c => c.Name), StringComparer.OrdinalIgnoreCase);
            foreach (var sensor in controls)
            {
                var fanSensor = gpu.Sensors.FirstOrDefault(f => f.SensorType == SensorType.Fan && f.Index == sensor.Index)
                    ?? gpu.Sensors.FirstOrDefault(f => f.SensorType == SensorType.Fan && f.Name == sensor.Name);
                _channels.Add(new Channel
                {
                    Id = sensor.Identifier.ToString(),
                    Name = $"{gpu.Name} - {sensor.Name}",
                    Kind = "gpu",
                    HardwareName = gpu.Name,
                    ChannelLabel = sensor.Name,
                    Writable = true,
                    DefaultTemperatureSourceId = gpuDefaultTemp,
                    ControlSensor = sensor,
                    Control = sensor.Control,
                    FanSensors = fanSensor != null ? new List<ISensor> { fanSensor } : new List<ISensor>(),
                });
            }
            foreach (var fanSensor in gpu.Sensors.Where(s => s.SensorType == SensorType.Fan).OrderBy(s => s.Index))
            {
                if (controlNames.Contains(fanSensor.Name)) continue;
                if ((fanSensor.Value ?? 0) <= 50) continue;
                _channels.Add(new Channel
                {
                    Id = fanSensor.Identifier.ToString(),
                    Name = $"{gpu.Name} - {fanSensor.Name}",
                    Kind = "gpu",
                    HardwareName = gpu.Name,
                    ChannelLabel = fanSensor.Name,
                    Writable = false,
                    ReadOnly = true,
                    DefaultTemperatureSourceId = gpuDefaultTemp,
                    FanSensors = new List<ISensor> { fanSensor },
                });
            }
        }
    }

    private void DiscoverTemperatures(IHardware? hardware)
    {
        if (hardware == null) return;
        foreach (var sensor in hardware.Sensors.Where(s => s.SensorType == SensorType.Temperature).OrderBy(s => s.Index))
        {
            var id = sensor.Identifier.ToString();
            if (_temperatures.Any(t => t.Id == id)) continue;
            _temperatures.Add(new TemperatureBinding(id, sensor, hardware.Name, hardware.HardwareType.ToString()));
        }
    }

    private string? FindTemperatureId(IHardware? hardware, string nameContains)
    {
        if (hardware == null) return null;
        return hardware.Sensors
            .Where(s => s.SensorType == SensorType.Temperature && s.Name.Contains(nameContains, StringComparison.OrdinalIgnoreCase))
            .Select(s => s.Identifier.ToString())
            .FirstOrDefault();
    }
}
