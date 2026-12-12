import 'package:material_ui/material_ui.dart';

/// 滚轮式时间选择：上下滑动挑时分，也可以点右上角切到手动输入。
///
/// 不用 Material 的表盘——它的选中圆圈会盖住相邻数字，而且切来切去麻烦。
Future<TimeOfDay?> showWheelTimePicker({
  required BuildContext context,
  required TimeOfDay initialTime,
  required String title,
}) {
  return showDialog<TimeOfDay>(
    context: context,
    builder: (_) => _WheelTimeDialog(initialTime: initialTime, title: title),
  );
}

class _WheelTimeDialog extends StatefulWidget {
  final TimeOfDay initialTime;
  final String title;

  const _WheelTimeDialog({required this.initialTime, required this.title});

  @override
  State<_WheelTimeDialog> createState() => _WheelTimeDialogState();
}

class _WheelTimeDialogState extends State<_WheelTimeDialog> {
  static const _green = Color(0xFF2E7D5B);

  late int _hour;
  late int _minute;
  late final FixedExtentScrollController _hourCtrl;
  late final FixedExtentScrollController _minuteCtrl;

  bool _typing = false;
  late final TextEditingController _hourText;
  late final TextEditingController _minuteText;

  @override
  void initState() {
    super.initState();
    _hour = widget.initialTime.hour;
    _minute = widget.initialTime.minute;
    _hourCtrl = FixedExtentScrollController(initialItem: _hour);
    _minuteCtrl = FixedExtentScrollController(initialItem: _minute);
    _hourText = TextEditingController(text: _hour.toString().padLeft(2, '0'));
    _minuteText = TextEditingController(
      text: _minute.toString().padLeft(2, '0'),
    );
  }

  @override
  void dispose() {
    _hourCtrl.dispose();
    _minuteCtrl.dispose();
    _hourText.dispose();
    _minuteText.dispose();
    super.dispose();
  }

  void _confirm() {
    if (_typing) {
      final h = int.tryParse(_hourText.text.trim()) ?? _hour;
      final m = int.tryParse(_minuteText.text.trim()) ?? _minute;
      Navigator.of(context)
          .pop(TimeOfDay(hour: h.clamp(0, 23), minute: m.clamp(0, 59)));
      return;
    }
    Navigator.of(context).pop(TimeOfDay(hour: _hour, minute: _minute));
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 60),
      clipBehavior: Clip.antiAlias,
      child: SizedBox(
        width: 320,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 8, 0),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      widget.title,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  TextButton.icon(
                    onPressed: () => setState(() => _typing = !_typing),
                    icon: Icon(
                      _typing ? Icons.expand_more : Icons.keyboard_outlined,
                      size: 16,
                    ),
                    label: Text(_typing ? '滑动' : '输入'),
                    style: TextButton.styleFrom(
                      foregroundColor: _green,
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(height: 176, child: _typing ? _inputRow() : _wheelRow()),
            const Divider(height: 1),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('取消'),
                ),
                TextButton(
                  onPressed: _confirm,
                  child: const Text(
                    '确定',
                    style: TextStyle(
                      color: _green,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _wheelRow() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        SizedBox(
          width: 84,
          child: _wheel(
            controller: _hourCtrl,
            count: 24,
            selected: _hour,
            onChanged: (i) => setState(() => _hour = i),
          ),
        ),
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 6),
          child: Text(
            ':',
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.w600),
          ),
        ),
        SizedBox(
          width: 84,
          child: _wheel(
            controller: _minuteCtrl,
            count: 60,
            selected: _minute,
            onChanged: (i) => setState(() => _minute = i),
          ),
        ),
      ],
    );
  }

  Widget _wheel({
    required FixedExtentScrollController controller,
    required int count,
    required int selected,
    required ValueChanged<int> onChanged,
  }) {
    return ListWheelScrollView.useDelegate(
      controller: controller,
      itemExtent: 40,
      perspective: 0.003,
      diameterRatio: 1.4,
      physics: const FixedExtentScrollPhysics(),
      onSelectedItemChanged: onChanged,
      childDelegate: ListWheelChildBuilderDelegate(
        childCount: count,
        builder: (context, index) {
          final isSelected = index == selected;
          return Center(
            child: Text(
              index.toString().padLeft(2, '0'),
              style: TextStyle(
                fontSize: isSelected ? 22 : 18,
                fontWeight: isSelected ? FontWeight.w600 : FontWeight.normal,
                color: isSelected ? _green : Colors.black38,
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _inputRow() {
    return Center(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _numberField(_hourText, 23),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 10),
            child: Text(':', style: TextStyle(fontSize: 24)),
          ),
          _numberField(_minuteText, 59),
        ],
      ),
    );
  }

  Widget _numberField(TextEditingController ctrl, int max) {
    return SizedBox(
      width: 72,
      child: TextField(
        controller: ctrl,
        textAlign: TextAlign.center,
        keyboardType: TextInputType.number,
        maxLength: 2,
        style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w600),
        decoration: InputDecoration(
          counterText: '',
          isDense: true,
          contentPadding: const EdgeInsets.symmetric(vertical: 8),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(8),
            borderSide: const BorderSide(color: Color(0xFFE0E6E2)),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(8),
            borderSide: const BorderSide(color: _green),
          ),
        ),
        onChanged: (v) {
          final n = int.tryParse(v);
          if (n != null && n > max) {
            ctrl.text = '$max';
            ctrl.selection = TextSelection.collapsed(offset: ctrl.text.length);
          }
        },
      ),
    );
  }
}
