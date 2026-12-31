import 'package:flutter/material.dart';

import '../../core/models/fan_models.dart';
import '../../state/fan_controller.dart';
import '../theme/app_theme.dart';
import 'curve_editor.dart';
import 'takeover_switch.dart';

class FanCard extends StatelessWidget {
  const FanCard({
    super.key,
    required this.fan,
    required this.freeLayout,
    this.onDragStart,
    this.onDragMove,
    this.onDragEnd,
    this.groupName,
  });

  final FanController fan;
  final bool freeLayout;
  final ValueChanged<Offset>? onDragStart;
  final ValueChanged<Offset>? onDragMove;
  final VoidCallback? onDragEnd;

  /// 该风扇所属群组名；非空时卡片内容被群组托管，加蒙版并禁止交互（拖动把手仍在蒙版外）。
  final String? groupName;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: fan,
      builder: (context, _) {
        final scheme = context.scheme;
        final tokens = context.tokens;
        final groupLocked = groupName != null && !fan.isCalibrating;
        return Stack(
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (freeLayout) _buildDragHandle(context),
                    Stack(
                      fit: StackFit.passthrough,
                      children: [
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            _buildTitleRow(context, scheme),
                            const SizedBox(height: 9),
                            _buildModeSelector(context, scheme, tokens),
                            const SizedBox(height: 8),
                            Text('温度来源',
                                style: TextStyle(
                                    fontSize: 10, fontWeight: FontWeight.w500, color: scheme.onSurfaceVariant)),
                            const SizedBox(height: 4),
                            _buildTemperatureRow(context, scheme, tokens),
                            const SizedBox(height: 8),
                            _buildOutputRow(context, scheme, tokens),
                            if (fan.isCurveMode) _buildCurveSection(context, scheme, tokens),
                          ],
                        ),
                        if (groupLocked) Positioned.fill(child: _buildGroupMask(tokens)),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            if (fan.isCalibrating)
              Positioned.fill(
                child: Container(
                  decoration: BoxDecoration(
                    color: tokens.overlayScrim,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  alignment: Alignment.center,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.device_thermostat, size: 24, color: tokens.onScrim),
                      const SizedBox(height: 8),
                      Text('转速校准中',
                          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: tokens.onScrim)),
                      const SizedBox(height: 2),
                      Text('${fan.calibrationProgress.round()}%',
                          style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600, color: tokens.onScrim)),
                      const SizedBox(height: 10),
                      SizedBox(
                        width: 142,
                        height: 4,
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(2),
                          child: LinearProgressIndicator(
                            value: fan.calibrationProgress / 100,
                            backgroundColor: tokens.scrimTrack,
                            color: tokens.onScrim,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  /// 群组托管蒙版：盖住卡片内容（拖动把手在蒙版之外，卡片仍可拖动），
  /// 蒙版自身吸收指针事件，卡片里的按钮与滑条不可交互。
  Widget _buildGroupMask(AppTokens tokens) {
    return AbsorbPointer(
      child: Container(
        decoration: BoxDecoration(
          color: tokens.overlayScrim,
          borderRadius: BorderRadius.circular(12),
        ),
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.groups, size: 20, color: tokens.onScrim),
            const SizedBox(height: 6),
            Text(
              groupName ?? '',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: tokens.onScrim),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDragHandle(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onPanStart: (details) => onDragStart?.call(details.globalPosition),
      onPanUpdate: (details) => onDragMove?.call(details.globalPosition),
      onPanEnd: (_) => onDragEnd?.call(),
      onPanCancel: () => onDragEnd?.call(),
      child: MouseRegion(
        cursor: SystemMouseCursors.move,
        child: SizedBox(
          height: 14,
          child: Center(
            child: Container(
              width: 44,
              height: 4,
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.outlineVariant,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTitleRow(BuildContext context, ColorScheme scheme) {
    final avatarColors = switch (fan.kind) {
      FanKind.gpu => (scheme.tertiaryContainer, scheme.onTertiaryContainer),
      FanKind.system => (scheme.secondaryContainer, scheme.onSecondaryContainer),
      _ => (scheme.primaryContainer, scheme.onPrimaryContainer),
    };
    final avatarIcon = switch (fan.kind) {
      FanKind.cpu => Icons.wind_power,
      FanKind.gpu => Icons.developer_board,
      FanKind.pump => Icons.water_drop,
      FanKind.vrm => Icons.memory,
      FanKind.system => Icons.air,
      FanKind.other => Icons.mode_fan_off,
    };

    return Row(
      children: [
        CircleAvatar(
          radius: 16,
          backgroundColor: avatarColors.$1,
          foregroundColor: avatarColors.$2,
          child: Icon(avatarIcon, size: 18),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Tooltip(
                message: fan.name,
                child: Text(
                  fan.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: scheme.onSurface),
                ),
              ),
              const SizedBox(height: 1),
              Text(
                fan.channelLine,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w500, color: scheme.onSurfaceVariant),
              ),
            ],
          ),
        ),
        const SizedBox(width: 6),
        TakeoverSwitch(
          takenOver: fan.isTakeover,
          onTap: fan.isWritable && !fan.isCalibrating ? () => fan.setTakeoverAsync(!fan.isTakeover) : null,
        ),
      ],
    );
  }

  Widget _buildModeSelector(BuildContext context, ColorScheme scheme, AppTokens tokens) {
    final rpmEnabled = fan.canUseRpm;
    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: SizedBox(
        height: 32,
        child: SegmentedButton<FanMode>(
          showSelectedIcon: false,
          segments: [
            const ButtonSegment(value: FanMode.manualPercent, label: Text('手动%')),
            ButtonSegment(value: FanMode.manualRpm, label: const Text('手动RPM'), enabled: rpmEnabled),
            const ButtonSegment(value: FanMode.curvePercent, label: Text('曲线%')),
            ButtonSegment(value: FanMode.curveRpm, label: const Text('曲线RPM'), enabled: rpmEnabled),
          ],
          selected: {fan.mode},
          onSelectionChanged: (selection) => fan.setModeAsync(selection.first),
          style: ButtonStyle(
            visualDensity: VisualDensity.compact,
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            minimumSize: const WidgetStatePropertyAll(Size(0, 32)),
            padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 2)),
            textStyle: const WidgetStatePropertyAll(TextStyle(
              fontFamily: kFanFontFamily,
              fontSize: 11,
              fontWeight: FontWeight.w600,
              height: 1.0,
            )),
          ),
        ),
      ),
    );
  }

  Widget _buildTemperatureRow(BuildContext context, ColorScheme scheme, AppTokens tokens) {
    final currentId = fan.selectedTemperatureSource?.id;
    return Row(
      children: [
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              return DropdownMenu<String>(
                // 切换温度源后重建，让 initialSelection 跟随当前值。
                key: ValueKey('temp-source-${currentId ?? ''}'),
                initialSelection: currentId,
                width: constraints.maxWidth,
                requestFocusOnTap: false,
                textStyle: TextStyle(
                    fontFamily: kFanFontFamily, fontSize: 11, fontWeight: FontWeight.w600, color: scheme.onSurface),
                inputDecorationTheme: InputDecorationTheme(
                  filled: true,
                  fillColor: tokens.inputWellBackground,
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide.none),
                  enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide.none),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide: BorderSide(color: scheme.primary, width: 2),
                  ),
                ),
                dropdownMenuEntries: [
                  for (final source in fan.temperatureSourcesList)
                    DropdownMenuEntry<String>(
                      value: source.id,
                      label: source.name,
                      leadingIcon: Icon(Icons.device_thermostat, size: 15, color: scheme.onSurfaceVariant),
                    ),
                ],
                onSelected: (id) {
                  for (final source in fan.temperatureSourcesList) {
                    if (source.id == id) fan.selectTemperatureSource(source);
                  }
                },
              );
            },
          ),
        ),
        const SizedBox(width: 5),
        Chip(
          avatar: Icon(Icons.thermostat, size: 14, color: tokens.tempChipForeground),
          label: Text(fan.temperatureText),
          labelStyle: TextStyle(
            fontFamily: kFanFontFamily,
            fontSize: 10.5,
            fontWeight: FontWeight.w600,
            color: tokens.tempChipForeground,
          ),
          backgroundColor: tokens.tempChipBackground,
          side: BorderSide.none,
          shape: const StadiumBorder(),
          padding: const EdgeInsets.symmetric(horizontal: 2),
          labelPadding: const EdgeInsets.only(left: 2, right: 4),
          visualDensity: VisualDensity.compact,
          materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
      ],
    );
  }

  Widget _buildOutputRow(BuildContext context, ColorScheme scheme, AppTokens tokens) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 5,
                    height: 5,
                    decoration: BoxDecoration(color: scheme.primary, shape: BoxShape.circle),
                  ),
                  const SizedBox(width: 5),
                  Expanded(
                    child: Text(fan.outputCaption,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600, color: scheme.onSurfaceVariant)),
                  ),
                  const SizedBox(width: 4),
                  Text(fan.outputText,
                      maxLines: 1,
                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: scheme.onSurface)),
                ],
              ),
              const SizedBox(height: 2),
              if (fan.isManualMode) _buildManualSlider(context, tokens) else _buildCurveReadBar(tokens),
            ],
          ),
        ),
        Container(
          width: 1,
          height: 44,
          margin: const EdgeInsets.only(left: 8),
          color: tokens.hairline,
        ),
        SizedBox(
          width: 66,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(fan.rpmText,
                  maxLines: 1,
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: scheme.onSurface)),
              const SizedBox(height: 1),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.speed, size: 11, color: scheme.primary),
                  const SizedBox(width: 3),
                  Text('RPM',
                      style: TextStyle(fontSize: 9, fontWeight: FontWeight.w600, color: scheme.onSurfaceVariant)),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildManualSlider(BuildContext context, AppTokens tokens) {
    // 统一使用全局 sliderTheme（app_theme.dart），不在卡片里另写滑条样式。
    final enabled = fan.isWritable && !fan.isCalibrating;
    return SizedBox(
      height: 34,
      child: Slider(
        value: fan.outputPercent.clamp(0.0, 100.0).toDouble(),
        min: 0,
        max: 100,
        onChanged: enabled ? (value) => fan.outputPercent = value : null,
      ),
    );
  }

  Widget _buildCurveReadBar(AppTokens tokens) {
    // 曲线模式只读进度条：使用 Material 3 内置 LinearProgressIndicator。
    return SizedBox(
      height: 34,
      child: Center(
        child: LinearProgressIndicator(
          value: fan.outputPercent.clamp(0.0, 100.0) / 100.0,
          minHeight: 4,
          borderRadius: BorderRadius.circular(2),
          color: tokens.curveFill,
          backgroundColor: tokens.track,
        ),
      ),
    );
  }

  Widget _buildCurveSection(BuildContext context, ColorScheme scheme, AppTokens tokens) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 8),
        Row(
          children: [
            Icon(Icons.show_chart, size: 15, color: scheme.primary),
            const SizedBox(width: 5),
            Text('风扇曲线', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: scheme.onSurface)),
            const Spacer(),
            IconButton(
              tooltip: fan.isCurveExpanded ? '收起曲线' : '展开曲线',
              onPressed: () => fan.setCurveExpanded(!fan.isCurveExpanded),
              icon: Icon(fan.isCurveExpanded ? Icons.expand_less : Icons.expand_more, size: 14),
              color: scheme.onSurfaceVariant,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints.tightFor(width: 26, height: 26),
              style: IconButton.styleFrom(tapTargetSize: MaterialTapTargetSize.shrinkWrap),
            ),
            const SizedBox(width: 2),
            MenuAnchor(
              menuChildren: [
                SizedBox(
                  width: 190,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text('曲线显示',
                            style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600, color: scheme.primary)),
                        const SizedBox(height: 2),
                        Text(fan.curveSummary,
                            style: TextStyle(fontSize: 10, fontWeight: FontWeight.w500, color: scheme.onSurfaceVariant)),
                        const SizedBox(height: 2),
                        _switchRow(context, '当前工作点', fan.showWorkPoint, fan.setShowWorkPoint),
                        _switchRow(context, '投影参考线', fan.showProjection, fan.setShowProjection),
                        _switchRow(context, '温度/转速胶囊', fan.showWorkLabel, fan.setShowWorkLabel),
                      ],
                    ),
                  ),
                ),
              ],
              builder: (context, controller, child) {
                return TextButton.icon(
                  onPressed: () => controller.isOpen ? controller.close() : controller.open(),
                  icon: const Icon(Icons.visibility, size: 14),
                  label: const Text('显示'),
                  style: TextButton.styleFrom(
                    minimumSize: const Size(0, 28),
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    visualDensity: VisualDensity.compact,
                    textStyle: const TextStyle(
                        fontFamily: kFanFontFamily, fontSize: 10.5, fontWeight: FontWeight.w600),
                  ),
                );
              },
            ),
          ],
        ),
        if (fan.isCurveExpanded) ...[
          const SizedBox(height: 6),
          Container(
            height: 176,
            padding: const EdgeInsets.fromLTRB(4, 4, 4, 0),
            decoration: BoxDecoration(color: tokens.curveWellBackground, borderRadius: BorderRadius.circular(12)),
            child: CurveEditor(
              curve: fan.curve,
              temperatureC: fan.temperatureC,
              outputPercent: fan.outputPercent,
              isRpmUnit: fan.isCurveRpmMode,
              maxRpm: fan.effectiveMaxRpm,
              minRpm: fan.tickMin,
              showWorkPoint: fan.showWorkPoint,
              showProjection: fan.showProjection,
              showWorkLabel: fan.showWorkLabel,
              onCurveChanged: fan.setCurve,
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(2, 4, 2, 0),
            child: Text(
              '双击曲线添加控制点 · 右键控制点删除 · 拖动移动',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: kFanFontFamily,
                fontSize: 11,
                color: scheme.onSurfaceVariant.withValues(alpha: 0.78),
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _switchRow(BuildContext context, String label, bool value, ValueChanged<bool> onChanged) {
    final scheme = Theme.of(context).colorScheme;
    return SizedBox(
      height: 32,
      child: Row(
        children: [
          Expanded(
            child: Text(label,
                style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w500, color: scheme.onSurface)),
          ),
          Transform.scale(
            scale: 0.72,
            child: Switch(
              value: value,
              onChanged: onChanged,
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
          ),
        ],
      ),
    );
  }
}
