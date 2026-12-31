import 'package:flutter/material.dart';

import '../../data/profile_store.dart';
import '../../state/app_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/empty_state.dart';
import '../widgets/name_dialog.dart';

class ProfilesPage extends StatelessWidget {
  const ProfilesPage({super.key, required this.controller});

  final AppController controller;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        final scheme = context.scheme;
        return ListView(
          key: const PageStorageKey('profiles_page'),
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
                          Text('配置档案',
                              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: scheme.onSurface)),
                          const SizedBox(height: 4),
                          Text('保存风扇模式/曲线、温度胶囊、卡片位置、群组与主题；套用档案不会自动接管风扇，退出时自动保存当前档案。',
                              style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant, height: 1.4)),
                        ],
                      ),
                    ),
                    const SizedBox(width: 16),
                    if (controller.activeProfile != null) ...[
                      OutlinedButton.icon(
                        onPressed: () => controller.saveProfile(),
                        icon: const Icon(Icons.save, size: 17),
                        label: const Text('保存当前档案'),
                      ),
                      const SizedBox(width: 8),
                    ],
                    FilledButton.icon(
                      onPressed: () => _showSaveAsDialog(context),
                      icon: const Icon(Icons.add, size: 18),
                      label: const Text('另存为新档案'),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            if (controller.profiles.isEmpty)
              const EmptyStateCard(
                icon: Icons.bookmarks_outlined,
                title: '还没有配置档案',
                message: '点击「另存为新档案」或在控制台「更多」菜单保存当前配置',
              )
            else
              for (final profile in controller.profiles) _ProfileCard(controller: controller, profile: profile),
          ],
        );
      },
    );
  }

  Future<void> _showSaveAsDialog(BuildContext context) async {
    final name = await showDialog<String>(
      context: context,
      builder: (_) => NameDialog(
        title: '另存为新档案',
        label: '档案名称',
        confirmLabel: '保存',
        initialName: '档案 ${controller.profiles.length + 1}',
      ),
    );
    if (name != null && name.isNotEmpty) controller.saveProfile(name: name, asNew: true);
  }
}

class _ProfileCard extends StatelessWidget {
  const _ProfileCard({required this.controller, required this.profile});

  final AppController controller;
  final ProfileData profile;

  @override
  Widget build(BuildContext context) {
    final scheme = context.scheme;
    final active = controller.activeProfileId == profile.id;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          child: Row(
            children: [
              CircleAvatar(
                radius: 16,
                backgroundColor: active ? scheme.primaryContainer : scheme.surfaceContainerHigh,
                foregroundColor: active ? scheme.onPrimaryContainer : scheme.onSurfaceVariant,
                child: const Icon(Icons.bookmark, size: 18),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(profile.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: scheme.onSurface)),
                        ),
                        if (active) ...[
                          const SizedBox(width: 8),
                          Chip(
                            label: const Text('当前'),
                            labelStyle: TextStyle(
                                fontFamily: kFanFontFamily,
                                fontSize: 10.5,
                                fontWeight: FontWeight.w600,
                                color: scheme.onPrimaryContainer),
                            backgroundColor: scheme.primaryContainer,
                            side: BorderSide.none,
                            shape: const StadiumBorder(),
                            padding: EdgeInsets.zero,
                            labelPadding: const EdgeInsets.symmetric(horizontal: 6),
                            visualDensity: VisualDensity.compact,
                            materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text('${profile.fans.length} 路风扇 · ${profile.groups.length} 个群组 · 更新于 ${_formatTime(profile.updatedAt)}',
                        style: TextStyle(fontSize: 11.5, color: scheme.onSurfaceVariant)),
                  ],
                ),
              ),
              OutlinedButton(
                onPressed: active || controller.masterOn ? null : () => controller.applyProfile(profile.id),
                child: Text(active ? '使用中' : '套用'),
              ),
              const SizedBox(width: 8),
              MenuAnchor(
                menuChildren: [
                  MenuItemButton(
                    onPressed: () => _showRenameDialog(context),
                    child: const Text('重命名'),
                  ),
                  MenuItemButton(
                    onPressed: () => controller.saveProfile(name: profile.name, asNew: false),
                    child: const Text('用当前配置覆盖'),
                  ),
                  MenuItemButton(
                    onPressed: () => controller.deleteProfile(profile.id),
                    child: Text('删除档案', style: TextStyle(color: scheme.error)),
                  ),
                ],
                builder: (context, menuController, child) => IconButton(
                  tooltip: '档案操作',
                  onPressed: () => menuController.isOpen ? menuController.close() : menuController.open(),
                  icon: const Icon(Icons.more_vert, size: 20),
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _showRenameDialog(BuildContext context) async {
    final name = await showDialog<String>(
      context: context,
      builder: (_) => NameDialog(
        title: '重命名档案',
        label: '档案名称',
        confirmLabel: '保存',
        initialName: profile.name,
      ),
    );
    if (name != null && name.isNotEmpty) controller.renameProfile(profile.id, name);
  }

  static String _formatTime(DateTime time) {
    final local = time.toLocal();
    String two(int v) => v.toString().padLeft(2, '0');
    return '${local.month}/${local.day} ${two(local.hour)}:${two(local.minute)}';
  }
}
