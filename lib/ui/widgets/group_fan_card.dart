import 'package:flutter/material.dart';

import '../../core/models/group_models.dart';
import '../../state/app_controller.dart';
import '../../state/fan_controller.dart';
import '../theme/app_theme.dart';
import 'takeover_switch.dart';

/// 控制台「群组」页里的群组风扇卡片：只展示该群成员，
/// 统一按手动 RPM 输出并可一键接管或释放整组。
class GroupFanCard extends StatelessWidget {
  const GroupFanCard({super.key, required this.controller, required this.group});

  final AppController controller;
  final FanGroup group;

  @override
  Widget build(BuildContext context) {
    final scheme = context.scheme;
    final tokens = context.tokens;
    final members = controller.groupMembers(group.id);
    final writable = members.where((f) => f.isWritable).toList();
    final taken = writable.where((f) => f.isTakeover).length;
    final range = controller.groupRpmRange(group.id);
    final rpmValue = controller.groupManualRpm(group.id);
    final takeoverOn = taken > 0;

    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                CircleAvatar(
                  radius: 16,
                  backgroundColor: scheme.primaryContainer,
                  foregroundColor: scheme.onPrimaryContainer,
                  child: const Icon(Icons.groups, size: 18),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        group.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: scheme.onSurface),
                      ),
                      const SizedBox(height: 1),
                      Text(
                        '${members.length} 个成员',
                        style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w500, color: scheme.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                TakeoverSwitch(
                  takenOver: takeoverOn,
                  onTap: writable.isEmpty ? null : () => controller.toggleGroupTakeover(group.id),
                ),
              ],
            ),
            const SizedBox(height: 8),
            // 群组仅支持手动 RPM 输出模式，显示不可点击的说明文字。
            Text(
              '手动 RPM',
              style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w500, color: scheme.onSurfaceVariant),
            ),
            const SizedBox(height: 6),
            _buildOutput(context, scheme, tokens, rpmValue: rpmValue, range: range, ready: writable.isNotEmpty),
            const Divider(height: 18),
            if (members.isEmpty)
              Text('尚未添加成员', style: TextStyle(fontSize: 11.5, color: scheme.onSurfaceVariant))
            else
              for (final fan in members) _buildMemberRow(scheme, fan),
          ],
        ),
      ),
    );
  }

  Widget _buildOutput(
    BuildContext context,
    ColorScheme scheme,
    AppTokens tokens, {
    required double rpmValue,
    required ({double min, double max}) range,
    required bool ready,
  }) {
    // 统一使用全局 sliderTheme，不在卡片里另写滑条样式。
    final valueText = '${_fmt(rpmValue)} RPM';
    final sliderEnabled = ready && range.max > range.min;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Container(
              width: 5,
              height: 5,
              decoration: BoxDecoration(color: scheme.primary, shape: BoxShape.circle),
            ),
            const SizedBox(width: 5),
            Text('群组输出',
                style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600, color: scheme.onSurfaceVariant)),
            const Spacer(),
            Text(valueText, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: scheme.onSurface)),
          ],
        ),
        SizedBox(
          height: 34,
          child: Slider(
            value: range.max > range.min ? rpmValue.clamp(range.min, range.max).toDouble() : range.min,
            min: range.min,
            max: range.max > range.min ? range.max : range.min + 1,
            divisions: range.max > range.min ? ((range.max - range.min) / 50).round().clamp(1, 400) : null,
            onChanged: sliderEnabled ? (value) => controller.setGroupManualRpm(group.id, value) : null,
          ),
        ),
      ],
    );
  }

  Widget _buildMemberRow(ColorScheme scheme, FanController fan) {
    return ListTile(
      dense: true,
      visualDensity: VisualDensity.compact,
      contentPadding: EdgeInsets.zero,
      minLeadingWidth: 18,
      horizontalTitleGap: 6,
      leading: Icon(fan.isWritable ? Icons.wind_power : Icons.lock_outline, size: 15, color: scheme.onSurfaceVariant),
      title: Text(
        fan.name,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: scheme.onSurface),
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: [
          Text(fan.rpmText,
              style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: scheme.onSurfaceVariant)),
          const SizedBox(width: 3),
          Text('RPM', style: TextStyle(fontSize: 9, fontWeight: FontWeight.w600, color: scheme.onSurfaceVariant)),
        ],
      ),
    );
  }

  static String _fmt(double value) {
    final text = value.round().toString();
    final buffer = StringBuffer();
    for (var i = 0; i < text.length; i++) {
      if (i > 0 && (text.length - i) % 3 == 0) buffer.write(',');
      buffer.write(text[i]);
    }
    return buffer.toString();
  }
}
