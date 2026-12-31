import 'dart:io';

import 'package:flutter/material.dart';

import '../../data/settings_store.dart';
import '../../services/pawnio_service.dart';
import '../../services/windows_autostart.dart';
import '../../services/windows_elevation.dart';
import '../../state/app_controller.dart';
import '../theme/app_theme.dart';

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key, required this.controller});

  final AppController controller;

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  static const _categories = <(IconData, String)>[
    (Icons.palette_outlined, '外观'),
    (Icons.dashboard_outlined, '控制台'),
    (Icons.desktop_windows_outlined, '窗口与托盘'),
    (Icons.settings_suggest_outlined, '系统'),
    (Icons.memory_outlined, '硬件'),
    (Icons.folder_outlined, '配置与数据'),
    (Icons.info_outline, '关于'),
  ];

  int _category = 0;
  final PawnIoService _pawnIoService = PawnIoService();
  PawnIoStatus _pawnIo = PawnIoService.detect();
  bool _pawnIoBusy = false;
  bool _redetecting = false;

  AppController get controller => widget.controller;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        return Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(width: 196, child: _buildCategoryList(context)),
            Expanded(
              child: ListView(
                key: PageStorageKey('settings_page_$_category'),
                padding: const EdgeInsets.fromLTRB(8, 4, 24, 28),
                children: _buildCategoryContent(context),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildCategoryList(BuildContext context) {
    final scheme = context.scheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 4, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Card(
            margin: EdgeInsets.zero,
            child: Padding(
              padding: const EdgeInsets.all(6),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (var i = 0; i < _categories.length; i++)
                    _CategoryTile(
                      icon: _categories[i].$1,
                      label: _categories[i].$2,
                      selected: _category == i,
                      onTap: () => setState(() => _category = i),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Text(
              '设置保存在 %APPDATA%\\FanClutch\\ui-settings.json',
              style: TextStyle(fontSize: 11, height: 1.4, color: scheme.onSurfaceVariant),
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _buildCategoryContent(BuildContext context) {
    switch (_category) {
      case 0:
        return _appearance();
      case 1:
        return _dashboard();
      case 2:
        return _windowAndTray();
      case 3:
        return _system();
      case 4:
        return _hardware();
      case 5:
        return _profilesAndData();
      default:
        return _about();
    }
  }

  // ---------- 1 外观 ----------

  List<Widget> _appearance() {
    return [
      _SectionCard(
        title: '字体大小',
        children: [
          _SliderRow(
            label: '界面字号',
            subtitle: '只调整文字大小，与页面缩放独立叠加；修改后立即生效',
            value: controller.fontScale,
            min: 0.85,
            max: 1.30,
            divisions: 45,
            valueText: '${(controller.fontScale * 100).round()}%',
            onChanged: controller.setFontScale,
          ),
          const SizedBox(height: 6),
          _PreviewBox(
            child: Text(
              'FanClutch 风扇控制 0123456789 — 当前字号 ${(controller.fontScale * 100).round()}%',
              style: TextStyle(fontSize: 13, color: context.scheme.onSurface),
            ),
          ),
        ],
      ),
      const SizedBox(height: 12),
      _SectionCard(
        title: '页面缩放',
        children: [
          _SliderRow(
            label: '缩放比例',
            subtitle: '整体缩放标题栏、侧栏、卡片与间距，可与字体大小叠加',
            value: controller.uiScale,
            min: 0.80,
            max: 1.25,
            divisions: 9,
            valueText: '${(controller.uiScale * 100).round()}%',
            onChanged: controller.setUiScale,
          ),
          const SizedBox(height: 4),
          _InfoRow('缩放后窗口最小尺寸仍为 960×620；若放大后内容超出窗口，可滚动查看。'),
        ],
      ),
      const SizedBox(height: 12),
      _SectionCard(
        title: '主题与配色',
        children: [
          _ActionRow(
            title: '当前主题：${controller.currentThemeName} · ${controller.currentThemeModeText}',
            subtitle: '深浅色、预设主题、自定义主题与色彩浓度在主题页调整',
            buttonLabel: '前往主题页',
            onTap: () => controller.setNavIndex(2),
          ),
        ],
      ),
    ];
  }

  // ---------- 2 控制台 ----------

  List<Widget> _dashboard() {
    return [
      _SectionCard(
        title: '卡片布局',
        children: [
          _SwitchRow(
            title: '卡片自由摆放',
            subtitle: '开启后卡片顶部出现拖动条，可重叠摆放；关闭后自动换行排列',
            value: controller.freeLayoutEnabled,
            onChanged: controller.setFreeLayoutEnabled,
          ),
          _ActionRow(
            title: '重置卡片位置',
            subtitle: '清除已保存的拖动坐标并恢复自动换行位置',
            buttonLabel: '恢复默认',
            onTap: controller.resetCardPositions,
          ),
        ],
      ),
      const SizedBox(height: 12),
      _SectionCard(
        title: '温度胶囊条',
        children: [
          _SwitchRow(
            title: '在控制台顶部显示温度胶囊',
            subtitle: '隐藏后不影响卡片温度源，可在「更多 → 添加温度胶囊」管理显示项',
            value: controller.showSensorPills,
            onChanged: controller.setShowSensorPills,
          ),
          _InfoRow('当前已显示 ${controller.sensorPills.length} 个温度胶囊。'),
        ],
      ),
    ];
  }

  // ---------- 3 窗口与托盘 ----------

  List<Widget> _windowAndTray() {
    final elevated = WindowsElevation.isElevated();
    return [
      _SectionCard(
        title: '窗口行为',
        children: [
          _ChoiceRow<CloseWindowAction>(
            title: '关闭主窗口时',
            subtitle: '点击标题栏关闭按钮或按 Alt+F4 时执行；退出前会先释放全部风扇',
            value: controller.closeWindowAction,
            options: const [
              (CloseWindowAction.tray, '最小化到托盘'),
              (CloseWindowAction.exit, '直接退出'),
            ],
            onChanged: controller.setCloseWindowAction,
          ),
          _SwitchRow(
            title: '最小化时进入托盘',
            subtitle: '点击标题栏最小化按钮时隐藏到托盘，不停留在任务栏',
            value: controller.minimizeToTray,
            onChanged: controller.setMinimizeToTray,
          ),
          _SwitchRow(
            title: '启动时最小化到托盘',
            subtitle: '开机自启动或手动启动后直接隐藏到系统托盘',
            value: controller.startupMinimized,
            onChanged: controller.setStartupMinimized,
          ),
          _SwitchRow(
            title: '记住窗口位置与大小',
            subtitle: '退出或隐藏到托盘时保存窗口边界，下次启动恢复',
            value: controller.rememberWindowBounds,
            onChanged: controller.setRememberWindowBounds,
          ),
          _SwitchRow(
            title: '首次关闭到托盘时提示一次',
            subtitle: '首次隐藏到托盘时在窗口内提示如何重新打开，仅提示一次',
            value: controller.closeToTrayHint,
            onChanged: controller.setCloseToTrayHint,
          ),
        ],
      ),
      const SizedBox(height: 12),
      _SectionCard(
        title: '托盘图标',
        children: [
          _SwitchRow(
            title: '托盘图标动画',
            subtitle: '应用图标（绿底白扇）：已接管时旋转并按平均转速变速，未接管时静止',
            value: controller.trayAnimation,
            onChanged: controller.setTrayAnimation,
          ),
          _ChoiceRow<bool>(
            title: '托盘提示文字',
            subtitle: '鼠标悬停在托盘图标上时显示的内容',
            value: controller.trayTooltipDetailed,
            options: const [
              (true, '温度与转速'),
              (false, '仅应用名'),
            ],
            onChanged: controller.setTrayTooltipDetailed,
          ),
          const _InfoRow('左键单击显示/隐藏主窗口；右键菜单：显示/隐藏主窗口、接管/释放全部风扇、退出。'),
          if (!elevated) const _InfoRow('当前以普通权限运行（调试模式）：托盘与窗口行为正常，硬件写入将在提权后可用。'),
        ],
      ),
    ];
  }

  // ---------- 4 系统 ----------

  List<Widget> _system() {
    final scheme = context.scheme;
    final elevated = WindowsElevation.isElevated();
    final status = _pawnIo;
    final statusColor = !status.installed
        ? scheme.error
        : (status.meetsMinimum ? scheme.primary : scheme.tertiary);
    return [
      _SectionCard(
        title: '开机自启动',
        children: [
          _SwitchRow(
            title: '登录 Windows 后自动启动 FanClutch',
            subtitle: WindowsAutoStart.isSupported
                ? '正式版使用最高权限计划任务（不弹 UAC）；无权限时回退当前用户启动项'
                : '仅支持 Windows 桌面',
            value: controller.autoStart,
            onChanged: controller.setAutoStart,
          ),
          const _InfoRow('启动后的窗口行为由「窗口与托盘 → 启动时最小化到托盘」决定。'),
        ],
      ),
      const SizedBox(height: 12),
      _SectionCard(
        title: '管理员权限',
        children: [
          Row(
            children: [
              Icon(elevated ? Icons.verified_user : Icons.shield_outlined, size: 18, color: scheme.primary),
              const SizedBox(width: 8),
              Text(
                elevated ? '当前以管理员权限运行' : '当前以普通权限运行（调试模式）',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: scheme.onSurface),
              ),
            ],
          ),
          const SizedBox(height: 4),
          const _InfoRow('正式版（Release）启动时自动申请管理员权限，用于通过 PawnIO 读取传感器并控制风扇；'
              '调试版（flutter run）保持普通权限以便热重载，读取可正常工作，写入风扇若被驱动拒绝会自动报错并保持只读。'),
          if (!elevated) ...[
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton.icon(
                onPressed: () async {
                  await controller.shutdownBackend();
                  final ok = WindowsElevation.relaunchElevated();
                  controller.showMessage(ok ? '已以管理员身份启动新实例，请关闭当前调试窗口' : '提权启动失败', alert: !ok);
                },
                icon: const Icon(Icons.admin_panel_settings_outlined, size: 18),
                label: const Text('以管理员身份重启'),
              ),
            ),
          ],
        ],
      ),
      const SizedBox(height: 12),
      _SectionCard(
        title: 'PawnIO 驱动',
        children: [
          Row(
            children: [
              Container(
                width: 9,
                height: 9,
                decoration: BoxDecoration(color: statusColor, shape: BoxShape.circle),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('PawnIO 状态：${status.summary}',
                        style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: scheme.onSurface)),
                    const SizedBox(height: 1),
                    Text(
                      status.installLocation?.isNotEmpty == true
                          ? '安装位置：${status.installLocation}'
                          : 'FanClutch 通过内核驱动 PawnIO 访问主板 Super I/O 与 GPU 控制通道',
                      style: TextStyle(fontSize: 11, color: scheme.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (_pawnIoBusy) ...[
            const LinearProgressIndicator(minHeight: 3),
            const SizedBox(height: 6),
            _InfoRow('正在等待 PawnIO 安装程序完成，请在弹出的安装窗口中完成安装…'),
            const SizedBox(height: 6),
          ],
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton.icon(
                onPressed: _pawnIoBusy ? null : _installPawnIo,
                icon: const Icon(Icons.download_for_offline_outlined, size: 18),
                label: Text(status.meetsMinimum ? '重新安装 PawnIO' : '安装 PawnIO'),
              ),
              OutlinedButton.icon(
                onPressed: _pawnIoBusy ? null : _recheckPawnIo,
                icon: const Icon(Icons.refresh, size: 18),
                label: const Text('重新检测'),
              ),
              TextButton(
                onPressed: _showPawnIoLicense,
                child: const Text('查看许可'),
              ),
            ],
          ),
          const SizedBox(height: 6),
          const _InfoRow('安装包已内嵌于程序（PawnIO_setup.exe，安装前校验 SHA-256）。'
              '拒绝安装或安装失败不会阻止使用：软件以只读模式运行，可稍后再次安装。'),
        ],
      ),
    ];
  }

  Future<void> _recheckPawnIo() async {
    final status = PawnIoService.detect();
    if (!mounted) return;
    setState(() => _pawnIo = status);
    controller.showMessage('PawnIO 检测结果：${status.summary}');
  }

  Future<void> _installPawnIo() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('安装 PawnIO'),
        content: const Text(
          '将从程序内嵌资源解压官方安装包 PawnIO_setup.exe，校验 SHA-256 后启动安装程序（需要管理员权限，可能出现 UAC 提示）。\n\n'
          '安装完成后会自动复检并清理临时文件。若取消安装，FanClutch 仍可运行，但硬件控制保持只读。',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('取消')),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('开始安装')),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _pawnIoBusy = true);
    final result = await _pawnIoService.install();
    if (!mounted) return;
    setState(() {
      _pawnIoBusy = false;
      _pawnIo = result.status ?? PawnIoService.detect();
    });
    controller.showMessage(result.message, alert: !result.success);
    if (result.success) await controller.redetectHardware();
  }

  void _showPawnIoLicense() {
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('PawnIO 许可与声明'),
        content: const SizedBox(
          width: 460,
          child: SingleChildScrollView(
            child: Text(
              'PawnIO 由 namazso 开发，以 GPL-2.0 许可发布，用于在 Windows 上安全地访问底层硬件。\n\n'
              'FanClutch 内嵌的是官网原始未修改安装包 PawnIO_setup.exe（v2.2.0），'
              '安装前校验 SHA-256：\n$kPawnIoBundledSha256\n\n'
              '源码获取：https://github.com/namazso/PawnIO\n\n'
              '界面字体思源黑体 Source Han Sans SC 采用 SIL Open Font License 1.1。',
              style: TextStyle(fontSize: 12.5, height: 1.5),
            ),
          ),
        ),
        actions: [FilledButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('关闭'))],
      ),
    );
  }

  // ---------- 5 硬件 ----------

  List<Widget> _hardware() {
    final scheme = context.scheme;
    final ready = controller.isReady;
    final error = controller.backendError;
    return [
      _SectionCard(
        title: '硬件后端',
        children: [
          Row(
            children: [
              Container(
                width: 9,
                height: 9,
                decoration: BoxDecoration(
                  color: !ready ? scheme.error : (controller.isReadOnly ? scheme.tertiary : scheme.primary),
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  !ready
                      ? '未就绪：${error ?? '未知原因'}'
                      : (controller.isReadOnly ? '只读模式（可读取传感器，不能写入风扇）' : '就绪'),
                  style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: scheme.onSurface),
                ),
              ),
              const SizedBox(width: 12),
              OutlinedButton.icon(
                onPressed: _redetecting ? null : _redetect,
                icon: _redetecting
                    ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.search, size: 17),
                label: const Text('重新探测硬件'),
              ),
            ],
          ),
          const SizedBox(height: 8),
          _InfoRow('后端：${controller.backendName}'),
          _InfoRow('风扇通道：${controller.channelCount} 路 · 温度传感器：${controller.temperatureSourceCount} 个'),
          if (controller.isDemoBackend)
            const _InfoRow('当前为演示后端，数据为模拟值；接入真实硬件后端后此处显示实际探测结果。'),
          if (error != null) _InfoRow('错误：$error'),
        ],
      ),
      const SizedBox(height: 12),
      _SectionCard(
        title: '数据刷新',
        children: [
          _SliderRow(
            label: '温度刷新间隔',
            value: controller.tempRefreshMs.toDouble(),
            min: 250,
            max: 3000,
            divisions: 11,
            valueText: '${controller.tempRefreshMs} ms',
            onChanged: (value) => controller.setTempRefreshMs(value.round()),
          ),
          _SliderRow(
            label: '转速刷新间隔',
            value: controller.rpmRefreshMs.toDouble(),
            min: 250,
            max: 2000,
            divisions: 7,
            valueText: '${controller.rpmRefreshMs} ms',
            onChanged: (value) => controller.setRpmRefreshMs(value.round()),
          ),
        ],
      ),
      const SizedBox(height: 12),
      _SectionCard(
        title: '转速校准',
        children: [
          _SliderRow(
            label: '同时校准通道数',
            subtitle: '每批通道同时加速/减速，各保持 5 秒取样；下次校准生效',
            value: controller.calibrationConcurrency.toDouble(),
            min: 1,
            max: 8,
            divisions: 7,
            valueText: '${controller.calibrationConcurrency} 路',
            onChanged: (value) => controller.setCalibrationConcurrency(value.round()),
          ),
          _ActionRow(
            title: '清除校准数据',
            subtitle: '删除已保存的转速上下限，恢复通道原始范围',
            buttonLabel: '清除',
            destructive: true,
            onTap: _confirmClearCalibration,
          ),
        ],
      ),
      const SizedBox(height: 12),
      _SectionCard(
        title: '接管与安全（固定约束）',
        children: const [
          _InfoRow('启动时不自动接管风扇，接管后才下发控制'),
          _InfoRow('关闭总开关、单卡开关、退出、读取失败或休眠唤醒时自动释放回系统 / BIOS 自动管理'),
          _InfoRow('接管任一通道失败时立即释放全部并明确提示；不可写通道标为只读'),
        ],
      ),
    ];
  }

  Future<void> _redetect() async {
    setState(() => _redetecting = true);
    await controller.redetectHardware();
    if (!mounted) return;
    setState(() => _redetecting = false);
  }

  Future<void> _confirmClearCalibration() async {
    final confirmed = await _confirm(
      title: '清除校准数据',
      content: '将删除 %APPDATA%\\FanClutch\\calibrations.json 中所有通道的转速校准结果，并恢复为探测到的原始范围。继续吗？',
      confirmLabel: '清除',
      destructive: true,
    );
    if (confirmed == true) controller.clearCalibrationData();
  }

  // ---------- 6 配置与数据 ----------

  List<Widget> _profilesAndData() {
    return [
      _SectionCard(
        title: '配置档案自动保存',
        children: [
          _SwitchRow(
            title: '更改后自动保存到当前档案',
            subtitle: '调整风扇模式、曲线、温度源、群组或布局后，约 1 秒后写回当前档案',
            value: controller.autoSaveOnChange,
            onChanged: controller.setAutoSaveOnChange,
          ),
          _SwitchRow(
            title: '退出时自动保存',
            subtitle: '退出软件前把当前配置写回当前档案',
            value: controller.autoSaveOnExit,
            onChanged: controller.setAutoSaveOnExit,
          ),
          _InfoRow(controller.activeProfile == null
              ? '当前未选择档案：请先在「配置档案」页保存或套用一个档案。'
              : '当前档案：${controller.activeProfile!.name}'),
        ],
      ),
      const SizedBox(height: 12),
      _SectionCard(
        title: '数据目录',
        children: [
          _ActionRow(
            title: '持久化数据目录',
            subtitle: SettingsStore().directoryPath,
            buttonLabel: '打开目录',
            onTap: () {
              try {
                Process.run('explorer', [SettingsStore().directoryPath]);
              } catch (_) {}
            },
          ),
        ],
      ),
      const SizedBox(height: 12),
      _SectionCard(
        title: '重置',
        children: [
          _ActionRow(
            title: '重置界面与行为设置',
            subtitle: '恢复字号、缩放、刷新间隔、窗口与托盘行为与卡片位置；不影响主题自定义、配置档案与校准数据',
            buttonLabel: '重置',
            onTap: _confirmResetUi,
          ),
          _ActionRow(
            title: '恢复全部默认设置',
            subtitle: '重置所有界面与行为设置、自定义主题、群组，并关闭开机自启动；不影响配置档案与校准文件',
            buttonLabel: '全部重置',
            destructive: true,
            onTap: _confirmResetAll,
          ),
        ],
      ),
    ];
  }

  Future<void> _confirmResetUi() async {
    final confirmed = await _confirm(
      title: '重置界面与行为设置',
      content: '将重置字号、页面缩放、刷新间隔、窗口与托盘行为、卡片位置与群组上限，不影响主题自定义、配置档案与校准数据。继续吗？',
      confirmLabel: '重置',
    );
    if (confirmed == true) controller.resetUiSettings();
  }

  Future<void> _confirmResetAll() async {
    final confirmed = await _confirm(
      title: '恢复全部默认设置',
      content: '将重置全部界面与行为设置、自定义主题、群组，并关闭开机自启动；不影响配置档案与校准文件。继续吗？',
      confirmLabel: '全部重置',
      destructive: true,
    );
    if (confirmed == true) controller.resetAllSettings();
  }

  Future<bool?> _confirm({
    required String title,
    required String content,
    required String confirmLabel,
    bool destructive = false,
  }) {
    return showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(title),
        content: Text(content),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('取消')),
          FilledButton(
            style: destructive
                ? FilledButton.styleFrom(
                    backgroundColor: Theme.of(dialogContext).colorScheme.error,
                    foregroundColor: Theme.of(dialogContext).colorScheme.onError,
                  )
                : null,
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(confirmLabel),
          ),
        ],
      ),
    );
  }

  // ---------- 7 关于 ----------

  List<Widget> _about() {
    return [
      _SectionCard(
        title: 'FanClutch',
        children: [
          const _InfoRow('版本 1.0.0 · 纯本地 Windows 风扇控制软件（Flutter / Material Design 3）'),
          const _InfoRow('默认不接管风扇；接管、释放与安全策略全部在本地完成，不联网、不上传数据。'),
          _InfoRow('硬件后端：${controller.backendName}'),
          _InfoRow('PawnIO：${_pawnIo.summary}'),
        ],
      ),
      const SizedBox(height: 12),
      _SectionCard(
        title: '第三方组件与许可',
        children: [
          _ActionRow(
            title: 'PawnIO 许可（GPL-2.0）',
            subtitle: '内嵌官方安装包 v2.2.0，SHA-256 已校验',
            buttonLabel: '查看许可',
            onTap: _showPawnIoLicense,
          ),
          const _InfoRow('界面字体：思源黑体 Source Han Sans SC（SIL Open Font License 1.1）'),
          const _InfoRow('界面框架：Flutter · Material Design 3 · window_manager · tray_manager'),
        ],
      ),
    ];
  }
}

// ---------- 通用设置控件 ----------

class _CategoryTile extends StatelessWidget {
  const _CategoryTile({required this.icon, required this.label, required this.selected, required this.onTap});

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = context.scheme;
    return ListTile(
      dense: true,
      visualDensity: VisualDensity.compact,
      contentPadding: const EdgeInsets.symmetric(horizontal: 10),
      horizontalTitleGap: 8,
      minLeadingWidth: 20,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      selected: selected,
      selectedColor: scheme.onPrimaryContainer,
      selectedTileColor: scheme.primaryContainer,
      leading: Icon(icon, size: 19),
      title: Text(
        label,
        maxLines: 1,
        style: TextStyle(
          fontFamily: kFanFontFamily,
          fontSize: 13,
          fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
          color: selected ? scheme.onPrimaryContainer : scheme.onSurfaceVariant,
        ),
      ),
      onTap: onTap,
    );
  }
}

class _SectionCard extends StatelessWidget {
  const _SectionCard({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final scheme = context.scheme;
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(title,
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: scheme.primary)),
            ),
            ...children,
          ],
        ),
      ),
    );
  }
}

class _SwitchRow extends StatelessWidget {
  const _SwitchRow({
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
  });

  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final scheme = context.scheme;
    return SwitchListTile(
      dense: true,
      contentPadding: EdgeInsets.zero,
      title: Text(title, style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: scheme.onSurface)),
      subtitle: Text(subtitle, style: TextStyle(fontSize: 11.5, height: 1.35, color: scheme.onSurfaceVariant)),
      value: value,
      onChanged: onChanged,
    );
  }
}

class _ChoiceRow<T> extends StatelessWidget {
  const _ChoiceRow({
    required this.title,
    required this.subtitle,
    required this.value,
    required this.options,
    required this.onChanged,
  });

  final String title;
  final String subtitle;
  final T value;
  final List<(T, String)> options;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    final scheme = context.scheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: scheme.onSurface)),
          const SizedBox(height: 1),
          Text(subtitle, style: TextStyle(fontSize: 11.5, height: 1.35, color: scheme.onSurfaceVariant)),
          const SizedBox(height: 8),
          SegmentedButton<T>(
            segments: [
              for (final option in options) ButtonSegment<T>(value: option.$1, label: Text(option.$2)),
            ],
            selected: {value},
            showSelectedIcon: false,
            onSelectionChanged: (selection) => onChanged(selection.first),
          ),
        ],
      ),
    );
  }
}

class _SliderRow extends StatelessWidget {
  const _SliderRow({
    required this.label,
    this.subtitle,
    required this.value,
    required this.min,
    required this.max,
    required this.divisions,
    required this.valueText,
    required this.onChanged,
  });

  final String label;
  final String? subtitle;
  final double value;
  final double min;
  final double max;
  final int divisions;
  final String valueText;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    final scheme = context.scheme;
    return ListTile(
      dense: true,
      contentPadding: EdgeInsets.zero,
      title: Text(label, style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: scheme.onSurface)),
      subtitle: subtitle == null
          ? null
          : Text(subtitle!, style: TextStyle(fontSize: 11.5, height: 1.35, color: scheme.onSurfaceVariant)),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: 200,
            child: Slider(
              value: value.clamp(min, max).toDouble(),
              min: min,
              max: max,
              divisions: divisions,
              onChanged: onChanged,
            ),
          ),
          const SizedBox(width: 6),
          Chip(
            label: Text(valueText),
            labelStyle: TextStyle(
              fontFamily: kFanFontFamily,
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: scheme.onSecondaryContainer,
            ),
            backgroundColor: scheme.secondaryContainer,
            side: BorderSide.none,
            shape: const StadiumBorder(),
            padding: EdgeInsets.zero,
            labelPadding: const EdgeInsets.symmetric(horizontal: 6),
            visualDensity: VisualDensity.compact,
            materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
        ],
      ),
    );
  }
}

class _ActionRow extends StatelessWidget {
  const _ActionRow({
    required this.title,
    required this.subtitle,
    required this.buttonLabel,
    required this.onTap,
    this.destructive = false,
  });

  final String title;
  final String subtitle;
  final String buttonLabel;
  final VoidCallback onTap;
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    final scheme = context.scheme;
    return ListTile(
      dense: true,
      contentPadding: EdgeInsets.zero,
      title: Text(title, style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: scheme.onSurface)),
      subtitle: Text(subtitle, style: TextStyle(fontSize: 11.5, height: 1.35, color: scheme.onSurfaceVariant)),
      trailing: OutlinedButton(
        onPressed: onTap,
        style: destructive ? OutlinedButton.styleFrom(foregroundColor: scheme.error) : null,
        child: Text(buttonLabel),
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final scheme = context.scheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2.5),
      child: Text(text, style: TextStyle(fontSize: 11.5, height: 1.45, color: scheme.onSurfaceVariant)),
    );
  }
}

class _PreviewBox extends StatelessWidget {
  const _PreviewBox({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final scheme = context.scheme;
    return Card.filled(
      margin: EdgeInsets.zero,
      color: scheme.surfaceContainerHighest,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: child,
      ),
    );
  }
}
