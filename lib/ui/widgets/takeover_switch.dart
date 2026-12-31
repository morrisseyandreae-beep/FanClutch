import 'package:flutter/material.dart';

/// 接管/释放开关：复用 Material 3 内置 [Switch]（与设置页开关一致），
/// 仅按卡片密度调整大小并附 Tooltip，不自定义开关外观。
///
/// 点击后立即按目标状态驱动 Switch（乐观更新），不等硬件后端返回；
/// 后端成功/失败后都回落到父级持有的真实状态（失败即回弹，提示由状态层负责）。
class TakeoverSwitch extends StatefulWidget {
  const TakeoverSwitch({
    super.key,
    required this.takenOver,
    required this.onTap,
  });

  final bool takenOver;

  /// 后端操作完成后返回 true 表示成功；失败返回 false（或抛异常）。
  final Future<bool> Function()? onTap;

  @override
  State<TakeoverSwitch> createState() => _TakeoverSwitchState();
}

class _TakeoverSwitchState extends State<TakeoverSwitch> {
  bool? _optimistic;
  bool _busy = false;

  Future<void> _handleTap() async {
    final onTap = widget.onTap;
    if (_busy || onTap == null) return;
    setState(() {
      _busy = true;
      _optimistic = !(_optimistic ?? widget.takenOver);
    });
    try {
      await onTap();
    } catch (_) {
      // 状态层负责报错；这里只负责回弹到真实状态。
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _optimistic = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final value = _optimistic ?? widget.takenOver;
    return Tooltip(
      message: value ? '释放：交还系统/BIOS 自动管理' : '接管：由 FanClutch 控制风扇',
      waitDuration: const Duration(milliseconds: 500),
      child: SizedBox(
        // M3 Switch shrinkWrap 尺寸 52x40（含左右各 4 内边距），0.8 倍后为 41.6x32。
        // 用 FittedBox 而不是 Transform.scale：前者让布局尺寸等于缩放后的尺寸，
        // 开关左缘能贴齐卡片内容左缘，不会像 Transform.scale 那样留出居中缩进的空隙。
        width: 41.6,
        height: 32,
        child: FittedBox(
          fit: BoxFit.contain,
          child: Switch(
            value: value,
            onChanged: widget.onTap == null ? null : (_) => _handleTap(),
            materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
            padding: EdgeInsets.zero,
          ),
        ),
      ),
    );
  }
}
