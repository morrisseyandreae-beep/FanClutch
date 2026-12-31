import 'package:flutter/material.dart';

import '../../core/models/group_models.dart';
import '../../state/app_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/empty_state.dart';
import '../widgets/name_dialog.dart';
import '../widgets/takeover_switch.dart';

class GroupsPage extends StatelessWidget {
  const GroupsPage({super.key, required this.controller});

  final AppController controller;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        final scheme = context.scheme;
        return ListView(
          key: const PageStorageKey('groups_page'),
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('风扇群组',
                              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: scheme.onSurface)),
                          const SizedBox(height: 4),
                          Text('每台风扇只能加入一个群组；群组统一接管/释放与统一输出。',
                              style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant, height: 1.4)),
                        ],
                      ),
                    ),
                    const SizedBox(width: 16),
                    FilledButton.icon(
                      onPressed: () => _showCreateDialog(context),
                      icon: const Icon(Icons.add, size: 18),
                      label: const Text('新建群组'),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            if (controller.groups.isEmpty)
              const EmptyStateCard(
                icon: Icons.groups_outlined,
                title: '还没有群组',
                message: '新建群组后把风扇加入成员即可统一控制',
              )
            else
              for (final group in controller.groups) ...[
                _GroupCard(controller: controller, group: group),
                const SizedBox(height: 12),
              ],
          ],
        );
      },
    );
  }

  Future<void> _showCreateDialog(BuildContext context) async {
    final name = await showDialog<String>(
      context: context,
      builder: (_) => const NameDialog(
        title: '新建群组',
        label: '群组名称',
        hint: '例如：机箱进风',
        confirmLabel: '创建',
      ),
    );
    if (name != null && name.isNotEmpty) controller.addGroup(name);
  }
}

class _GroupCard extends StatelessWidget {
  const _GroupCard({required this.controller, required this.group});

  final AppController controller;
  final FanGroup group;

  @override
  Widget build(BuildContext context) {
    final scheme = context.scheme;
    final members = controller.groupMembers(group.id);
    final writable = members.where((f) => f.isWritable).toList();
    final taken = writable.where((f) => f.isTakeover).length;
    final range = controller.groupRpmRange(group.id);
    final rpmValue = controller.groupManualRpm(group.id);
    final rpmReady = range.max > range.min;
    final canSetRpm = rpmReady && writable.isNotEmpty;

    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                CircleAvatar(
                  radius: 16,
                  backgroundColor: scheme.primaryContainer,
                  foregroundColor: scheme.onPrimaryContainer,
                  child: const Icon(Icons.groups, size: 18),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(group.name,
                          style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: scheme.onSurface)),
                      Text('${members.length} 个成员 · ${taken > 0 ? '已接管 $taken/${writable.length}' : '未接管'}',
                          style: TextStyle(fontSize: 11.5, color: scheme.onSurfaceVariant)),
                    ],
                  ),
                ),
                MenuAnchor(
                  menuChildren: [
                    MenuItemButton(
                      onPressed: () => _showRenameDialog(context),
                      child: const Text('重命名'),
                    ),
                    MenuItemButton(
                      onPressed: () => controller.deleteGroup(group.id),
                      child: Text('删除群组', style: TextStyle(color: scheme.error)),
                    ),
                  ],
                  builder: (context, menuController, child) => IconButton(
                    tooltip: '群组操作',
                    onPressed: () => menuController.isOpen ? menuController.close() : menuController.open(),
                    icon: const Icon(Icons.more_vert, size: 20),
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                TakeoverSwitch(
                  takenOver: taken > 0,
                  onTap: writable.isEmpty ? null : () => controller.toggleGroupTakeover(group.id),
                ),
                // 群组仅支持手动 RPM 输出模式，显示不可点击的说明文字。
                Padding(
                  padding: const EdgeInsets.only(left: 4),
                  child: Text(
                    '手动 RPM',
                    style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w500, color: scheme.onSurfaceVariant),
                  ),
                ),
              ],
            ),
            if (rpmReady) ...[
              const SizedBox(height: 10),
              Row(
                children: [
                  Text('目标转速', style: TextStyle(fontSize: 13, color: scheme.onSurface)),
                  const SizedBox(width: 12),
                  SizedBox(
                    width: 260,
                    child: Slider(
                      value: rpmValue,
                      min: range.min,
                      max: range.max,
                      divisions: ((range.max - range.min) / 50).round().clamp(1, 400),
                      onChanged: canSetRpm ? (value) => controller.setGroupManualRpm(group.id, value) : null,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text('${_fmt(rpmValue)} RPM',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: scheme.primary)),
                ],
              ),
            ],
            const Divider(height: 16),
            Row(
              children: [
                Text('成员', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: scheme.onSurface)),
                const SizedBox(width: 10),
                OutlinedButton.icon(
                  onPressed: controller.fans.isEmpty ? null : () => _showMembersDialog(context),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 28),
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    visualDensity: const VisualDensity(horizontal: -2, vertical: -2),
                    textStyle: const TextStyle(
                        fontFamily: kFanFontFamily, fontSize: 11.5, fontWeight: FontWeight.w600),
                  ),
                  icon: const Icon(Icons.add, size: 14),
                  label: const Text('添加成员'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            if (members.isEmpty)
              Text('尚未添加成员', style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant))
            else
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  for (final fan in members)
                    InputChip(
                      label: Text(fan.name, style: const TextStyle(fontSize: 12)),
                      avatar: Icon(fan.isWritable ? Icons.wind_power : Icons.lock_outline, size: 15),
                      onDeleted: () => controller.removeGroupMember(group.id, fan.id),
                      visualDensity: VisualDensity.compact,
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _showRenameDialog(BuildContext context) async {
    final name = await showDialog<String>(
      context: context,
      builder: (_) => NameDialog(
        title: '重命名群组',
        label: '群组名称',
        initialName: group.name,
        confirmLabel: '保存',
      ),
    );
    if (name != null && name.isNotEmpty) controller.renameGroup(group.id, name);
  }

  Future<void> _showMembersDialog(BuildContext context) async {
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AnimatedBuilder(
        animation: controller,
        builder: (dialogContext, _) {
          return AlertDialog(
            title: Text('添加成员到「${group.name}」'),
            content: SizedBox(
              width: 420,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (final fan in controller.fans)
                      Builder(builder: (context) {
                        final isMember = group.memberIds.contains(fan.id);
                        final owner = controller.groupForFan(fan.id);
                        final locked = !isMember && owner != null;
                        return CheckboxListTile(
                          dense: true,
                          contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                          controlAffinity: ListTileControlAffinity.trailing,
                          secondary: Icon(fan.isWritable ? Icons.wind_power : Icons.lock_outline, size: 18),
                          title: Text(fan.name),
                          subtitle: Text(locked ? '${fan.channelLine} · 属于 ${owner.name}' : fan.channelLine),
                          value: isMember,
                          onChanged: locked
                              ? null
                              : (_) {
                                  if (isMember) {
                                    controller.removeGroupMember(group.id, fan.id);
                                  } else {
                                    controller.addGroupMember(group.id, fan.id);
                                  }
                                },
                        );
                      }),
                  ],
                ),
              ),
            ),
            actions: [FilledButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('完成'))],
          );
        },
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
