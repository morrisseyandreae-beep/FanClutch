import 'package:flutter/material.dart';

import '../../state/app_controller.dart';
import '../widgets/empty_state.dart';

/// 尚未完成的功能页占位：不展示任何不可用的假控件。
class PlaceholderPage extends StatelessWidget {
  const PlaceholderPage({
    super.key,
    required this.controller,
    required this.icon,
    required this.title,
    required this.copy,
  });

  final AppController controller;
  final IconData icon;
  final String title;
  final String copy;

  @override
  Widget build(BuildContext context) {
    return ListView(
      key: const PageStorageKey('placeholder_page'),
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
      children: [
        EmptyStateCard(
          icon: icon,
          title: title,
          message: copy,
          minHeight: 300,
          action: FilledButton.tonal(
            onPressed: () => controller.setNavIndex(0),
            child: const Text('返回控制台'),
          ),
        ),
      ],
    );
  }
}
