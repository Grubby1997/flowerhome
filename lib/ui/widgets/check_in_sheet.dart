import 'dart:io';

import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/time_utils.dart';
import '../../data/models/care_schedule.dart';
import '../../data/repos/photo_repo.dart';
import '../../data/services/photo_service.dart';
import 'quick_date_picker.dart';

/// 打卡结果。
class CheckInResult {
  /// 实际完成时间，可能是过去某天（补录）
  final DateTime doneAt;

  /// 选的是不是过去的时间
  final bool isBackfill;

  final double? amountValue;
  final String? amountUnit;
  final String? note;

  /// 先拍好、打卡后回填到记录上的照片
  final String? photoId;

  const CheckInResult({
    required this.doneAt,
    required this.isBackfill,
    this.amountValue,
    this.amountUnit,
    this.note,
    this.photoId,
  });
}

/// 弹出打卡面板，返回用户填写的内容；取消返回 null。
Future<CheckInResult?> showCheckInSheet(
  BuildContext context, {
  required CareSchedule schedule,
  required String plantName,
  DateTime? lastDoneAt,
}) {
  return showModalBottomSheet<CheckInResult>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _CheckInSheet(
      schedule: schedule,
      plantName: plantName,
      lastDoneAt: lastDoneAt,
    ),
  );
}

class _CheckInSheet extends StatefulWidget {
  final CareSchedule schedule;
  final String plantName;
  final DateTime? lastDoneAt;

  const _CheckInSheet({
    required this.schedule,
    required this.plantName,
    this.lastDoneAt,
  });

  @override
  State<_CheckInSheet> createState() => _CheckInSheetState();
}

class _CheckInSheetState extends State<_CheckInSheet> {
  static const _green = Color(0xFF2E7D5B);

  final _amountCtrl = TextEditingController();
  final _noteCtrl = TextEditingController();
  String _unit = 'ml';

  /// 完成时间，默认此刻，可改成过去某天
  DateTime _doneAt = DateTime.now();

  /// 已选照片（先落盘、打卡后回填 log_id）
  String? _photoId;
  File? _photoFile;
  bool _photoBusy = false;

  bool get _isBackfill => !DateUtils.isSameDay(_doneAt, DateTime.now());

  String get _dateLabel {
    const weekdays = ['一', '二', '三', '四', '五', '六', '日'];
    return '${TimeUtils.date(_doneAt)} 周${weekdays[_doneAt.weekday - 1]}';
  }

  @override
  void initState() {
    super.initState();
    // 只有浇水和营养液才有"用量"的概念，其他类型默认按次
    final t = widget.schedule.taskType;
    if (t != TaskTypes.water &&
        t != TaskTypes.changeWater &&
        t != TaskTypes.nutrient) {
      _unit = '次';
    }
  }

  @override
  void dispose() {
    _amountCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickDoneDate() async {
    final now = DateTime.now();
    final picked = await showQuickDatePicker(
      context: context,
      initialDate: _doneAt,
      firstDate: DateTime(2000),
      lastDate: now,
    );
    if (picked == null) return;
    setState(() {
      // 只改日期，时分沿用当前时刻，避免出现 00:00
      _doneAt = DateTime(
        picked.year,
        picked.month,
        picked.day,
        now.hour,
        now.minute,
      );
    });
  }

  Future<void> _pickPhoto(ImageSource source) async {
    if (_photoBusy) return;
    setState(() => _photoBusy = true);
    try {
      final photo = await PhotoService.instance.pickAndSave(
        plantId: widget.schedule.plantId,
        source: source,
      );
      if (photo == null) return;
      final f = await PhotoService.instance.absoluteFile(photo, thumb: true);
      if (!mounted) return;
      setState(() {
        _photoId = photo.id;
        _photoFile = f;
      });
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('添加照片失败：$e')));
    } finally {
      if (mounted) setState(() => _photoBusy = false);
    }
  }

  void _removePhoto() {
    final id = _photoId;
    setState(() {
      _photoId = null;
      _photoFile = null;
    });
    // 只解绑，不立刻删文件——万一用户反悔还能在照片列表里找回
    if (id != null) {
      PhotoRepo.instance.attachToLog(id, '');
    }
  }

  void _submit() {
    final amountText = _amountCtrl.text.trim();
    final amount = amountText.isEmpty ? null : double.tryParse(amountText);
    final note = _noteCtrl.text.trim().isEmpty ? null : _noteCtrl.text.trim();
    Navigator.of(context).pop(
      CheckInResult(
        doneAt: _doneAt,
        isBackfill: _isBackfill,
        amountValue: amount,
        amountUnit: amount == null ? null : _unit,
        note: note,
        photoId: _photoId,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.schedule;
    final viewInsets = MediaQuery.of(context).viewInsets.bottom;

    return Padding(
      padding: EdgeInsets.only(bottom: viewInsets),
      // 键盘弹起后面板可用高度变矮，内容必须能滚动，否则会报
      // "BOTTOM OVERFLOWED" 并盖住完成按钮
      child: SingleChildScrollView(
        child: Container(
          decoration: const BoxDecoration(
            color: Color(0xFFF9FBF9),
            borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
          ),
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
          child: SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 36,
                    height: 4,
                    decoration: BoxDecoration(
                      color: Colors.black12,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '完成${TaskTypes.labelOf(s.taskType)}',
                            style: const TextStyle(
                              fontSize: 19,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            widget.plantName,
                            style: const TextStyle(
                              fontSize: 13,
                              color: Colors.black54,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),

                if (widget.lastDoneAt != null)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: _green.withValues(alpha: 0.06),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      '上次：${TimeUtils.display(widget.lastDoneAt!)}'
                      '（${TimeUtils.daysBetween(widget.lastDoneAt!, DateTime.now())} 天前）',
                      style: const TextStyle(
                        fontSize: 12,
                        color: Colors.black54,
                      ),
                    ),
                  ),

                const SizedBox(height: 14),
                const Text(
                  '完成时间',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 6),
                InkWell(
                  onTap: _pickDoneDate,
                  borderRadius: BorderRadius.circular(10),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: const Color(0xFFE0E6E2)),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            _dateLabel,
                            style: const TextStyle(fontSize: 14),
                          ),
                        ),
                        const Icon(
                          Icons.calendar_today_outlined,
                          size: 16,
                          color: Colors.black45,
                        ),
                      ],
                    ),
                  ),
                ),
                if (_isBackfill) ...[
                  const SizedBox(height: 6),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Padding(
                        padding: EdgeInsets.only(top: 1),
                        child: Icon(
                          Icons.info_outline,
                          size: 13,
                          color: Color(0xFFEF6C00),
                        ),
                      ),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          '补录：会标记为事后补记，已有的下次到期日不会被拉回',
                          style: const TextStyle(
                            fontSize: 11,
                            color: Color(0xFFEF6C00),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],

                // 生长记录只记录观察结果，不需要用量
                if (widget.schedule.taskType != TaskTypes.growth) ...[
                  const SizedBox(height: 14),
                  const Text(
                    '用量',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _amountCtrl,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          decoration: _decoration('可不填，例如 200'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      SizedBox(
                        width: 96,
                        child: DropdownButtonFormField<String>(
                          initialValue: _unit,
                          decoration: _decoration(''),
                          items: const [
                            DropdownMenuItem(value: 'ml', child: Text('ml')),
                            DropdownMenuItem(value: 'L', child: Text('L')),
                            DropdownMenuItem(value: '滴', child: Text('滴')),
                            DropdownMenuItem(value: '次', child: Text('次')),
                          ],
                          onChanged: (v) => setState(() => _unit = v ?? 'ml'),
                        ),
                      ),
                    ],
                  ),
                ],

                const SizedBox(height: 14),
                const Text(
                  '备注',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 6),
                TextField(
                  controller: _noteCtrl,
                  maxLines: 3,
                  maxLength: 200,
                  decoration: _decoration('可不填，例如：叶子有点黄，顺手擦了擦'),
                ),

                // 只有「生长记录」才允许拍照，其他养护类型只看用量和备注
                if (widget.schedule.taskType == TaskTypes.growth) ...[
                  const SizedBox(height: 8),
                  const Text(
                    '照片',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 6),
                  if (_photoFile != null)
                    Stack(
                      clipBehavior: Clip.none,
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(10),
                          child: Image.file(
                            _photoFile!,
                            width: 96,
                            height: 96,
                            fit: BoxFit.cover,
                          ),
                        ),
                        Positioned(
                          top: -6,
                          right: -6,
                          child: GestureDetector(
                            onTap: _removePhoto,
                            child: Container(
                              padding: const EdgeInsets.all(3),
                              decoration: const BoxDecoration(
                                color: Colors.black54,
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(
                                Icons.close,
                                size: 13,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ),
                      ],
                    )
                  else
                    Row(
                      children: [
                        OutlinedButton.icon(
                          onPressed: _photoBusy
                              ? null
                              : () => _pickPhoto(ImageSource.camera),
                          icon: _photoBusy
                              ? const SizedBox(
                                  width: 14,
                                  height: 14,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(
                                  Icons.photo_camera_outlined,
                                  size: 16,
                                ),
                          label: const Text('拍照'),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: _green,
                            padding: const EdgeInsets.symmetric(horizontal: 14),
                            minimumSize: const Size(0, 38),
                          ),
                        ),
                        const SizedBox(width: 10),
                        OutlinedButton.icon(
                          onPressed: _photoBusy
                              ? null
                              : () => _pickPhoto(ImageSource.gallery),
                          icon: const Icon(
                            Icons.photo_library_outlined,
                            size: 16,
                          ),
                          label: const Text('相册'),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: _green,
                            padding: const EdgeInsets.symmetric(horizontal: 14),
                            minimumSize: const Size(0, 38),
                          ),
                        ),
                      ],
                    ),
                ],

                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: _submit,
                    icon: const Icon(Icons.check),
                    label: const Text('完成打卡'),
                    style: FilledButton.styleFrom(
                      backgroundColor: _green,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                Center(
                  child: Text(
                    '完成后下次到期时间会自动往后顺延',
                    style: TextStyle(
                      fontSize: 11,
                      color: Colors.black.withValues(alpha: 0.35),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  InputDecoration _decoration(String hint) {
    return InputDecoration(
      hintText: hint,
      hintStyle: const TextStyle(color: Color(0xFFB6BDB8), fontSize: 14),
      filled: true,
      fillColor: Colors.white,
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: Color(0xFFE0E6E2)),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: Color(0xFFE0E6E2)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: _green, width: 1.5),
      ),
    );
  }
}
