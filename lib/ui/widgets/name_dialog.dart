import 'package:flutter/material.dart';

/// 名称输入弹窗。TextEditingController 由弹窗自身持有，随弹窗卸载释放。
/// 若在 `await showDialog` 返回后立即 dispose，退出动画期间 TextField 仍会使用
/// 该 controller，抛出 "A TextEditingController was used after being disposed"，
/// 并导致 Overlay 重建断言失败。
class NameDialog extends StatefulWidget {
  const NameDialog({
    super.key,
    required this.title,
    required this.label,
    required this.confirmLabel,
    this.hint,
    this.initialName = '',
  });

  final String title;
  final String label;
  final String confirmLabel;
  final String? hint;
  final String initialName;

  @override
  State<NameDialog> createState() => _NameDialogState();
}

class _NameDialogState extends State<NameDialog> {
  late final TextEditingController _textController;

  @override
  void initState() {
    super.initState();
    _textController = TextEditingController(text: widget.initialName);
    _textController.selection = TextSelection(baseOffset: 0, extentOffset: widget.initialName.length);
  }

  @override
  void dispose() {
    _textController.dispose();
    super.dispose();
  }

  void _submit() => Navigator.pop(context, _textController.text.trim());

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: TextField(
        controller: _textController,
        autofocus: true,
        decoration: InputDecoration(labelText: widget.label, hintText: widget.hint),
        onSubmitted: (_) => _submit(),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('取消')),
        FilledButton(onPressed: _submit, child: Text(widget.confirmLabel)),
      ],
    );
  }
}
