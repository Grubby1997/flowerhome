import 'package:material_ui/material_ui.dart';

/// 通用单行输入对话框。
///
/// 内部自己管理 [TextEditingController]：外部不要传 controller，也不要在
/// `showDialog` 返回后 dispose。之前直接在调用处 dispose，会导致
/// "A TextEditingController was used after being disposed" 崩溃。
class TextInputDialog extends StatefulWidget {
  final String title;
  final String? initialValue;
  final String hint;
  final int maxLength;
  final bool numberOnly;
  final String? helperText;
  final String? suffixText;
  final String confirmLabel;

  const TextInputDialog({
    super.key,
    required this.title,
    this.initialValue,
    this.hint = '',
    this.maxLength = 100,
    this.numberOnly = false,
    this.helperText,
    this.suffixText,
    this.confirmLabel = '确定',
  });

  @override
  State<TextInputDialog> createState() => _TextInputDialogState();
}

class _TextInputDialogState extends State<TextInputDialog> {
  late final TextEditingController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = TextEditingController(text: widget.initialValue ?? '');
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _submit() {
    Navigator.of(context).pop(_ctrl.text.trim());
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: TextField(
        controller: _ctrl,
        autofocus: true,
        maxLength: widget.maxLength,
        keyboardType: widget.numberOnly
            ? TextInputType.number
            : TextInputType.text,
        decoration: InputDecoration(
          hintText: widget.hint,
          // 与编辑页保持一致：提示语用浅灰，和用户输入的正文区分开
          hintStyle: const TextStyle(color: Color(0xFFB6BDB8), fontSize: 15),
          helperText: widget.helperText,
          helperStyle: const TextStyle(fontSize: 11, color: Color(0xFFB6BDB8)),
          suffixText: widget.suffixText,
          suffixStyle: const TextStyle(color: Colors.black45),
        ),
        onSubmitted: (_) => _submit(),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        FilledButton(onPressed: _submit, child: Text(widget.confirmLabel)),
      ],
    );
  }
}

/// 弹出输入框，返回用户输入的文本；取消返回 null。
Future<String?> showTextInputDialog(
  BuildContext context, {
  required String title,
  String? initialValue,
  String hint = '',
  int maxLength = 100,
  bool numberOnly = false,
  String? helperText,
  String? suffixText,
  String confirmLabel = '确定',
}) {
  return showDialog<String>(
    context: context,
    builder: (_) => TextInputDialog(
      title: title,
      initialValue: initialValue,
      hint: hint,
      maxLength: maxLength,
      numberOnly: numberOnly,
      helperText: helperText,
      suffixText: suffixText,
      confirmLabel: confirmLabel,
    ),
  );
}
