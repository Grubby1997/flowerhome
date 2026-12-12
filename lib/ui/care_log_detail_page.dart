import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../core/time_utils.dart';
import '../data/models/care_log.dart';
import '../data/models/care_schedule.dart';
import '../data/repos/log_repo.dart';
import '../data/repos/photo_repo.dart';
import '../data/repos/user_repo.dart';
import '../data/services/photo_service.dart';
import 'photo_viewer_page.dart';

/// 单条养护记录的详情：查看完整信息，可改备注和用量。
class CareLogDetailPage extends StatefulWidget {
  final String logId;
  final String plantName;

  const CareLogDetailPage({
    super.key,
    required this.logId,
    required this.plantName,
  });

  @override
  State<CareLogDetailPage> createState() => _CareLogDetailPageState();
}

class _CareLogDetailPageState extends State<CareLogDetailPage> {
  static const _green = Color(0xFF2E7D5B);

  CareLog? _log;
  String _memberName = '';
  File? _photoFile;
  bool _loading = true;
  bool _changed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final l = await LogRepo.instance.findById(widget.logId);
    final name = l == null
        ? ''
        : await UserRepo.instance.displayName(l.memberId);

    File? photoFile;
    if (l?.photoId != null) {
      final ph = await PhotoRepo.instance.findById(l!.photoId!);
      if (ph != null) {
        photoFile = await PhotoService.instance.absoluteFile(ph);
      }
    }

    if (!mounted) return;
    setState(() {
      _log = l;
      _memberName = name;
      _photoFile = photoFile;
      _loading = false;
    });
  }

  Future<void> _editDetail() async {
    final l = _log;
    if (l == null) return;

    // 用独立的 StatefulWidget 管理输入框，避免 controller 在对话框
    // 关闭动画结束前被 dispose，导致 "used after being disposed"。
    final result = await showDialog<_EditResult>(
      context: context,
      builder: (_) => _EditLogDialog(log: l),
    );
    if (result == null) return;

    await LogRepo.instance.updateDetail(
      l.id,
      note: result.note.isEmpty ? null : result.note,
      amountValue: result.amount,
      amountUnit: result.unit,
    );
    _changed = true;
    await _load();
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('记录已更新')));
  }

  Future<void> _delete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('删除这条记录？'),
        content: const Text('删除后不会回退下次到期时间，只从记录里移除。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFFC62828),
            ),
            child: const Text('删除'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await LogRepo.instance.hardDelete(widget.logId);
    if (!mounted) return;
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final l = _log;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) Navigator.of(context).pop(_changed);
      },
      child: Scaffold(
        backgroundColor: const Color(0xFFF7FAF8),
        appBar: AppBar(
          title: const Text('记录详情'),
          backgroundColor: _green,
          foregroundColor: Colors.white,
          actions: [
            if (l != null)
              IconButton(
                onPressed: _editDetail,
                icon: const Icon(Icons.edit_outlined),
                tooltip: '编辑',
              ),
            if (l != null)
              IconButton(
                onPressed: _delete,
                icon: const Icon(Icons.delete_outline),
                tooltip: '删除',
              ),
          ],
        ),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : l == null
            ? const Center(child: Text('记录不存在或已删除'))
            : _content(l),
      ),
    );
  }

  Widget _content(CareLog l) {
    final t = TimeUtils.parse(l.doneAt);
    final created = TimeUtils.parse(l.createdAt);

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xFFE3EAE5)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: _green.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    alignment: Alignment.center,
                    child: Icon(_iconOf(l.taskType), size: 22, color: _green),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          TaskTypes.labelOf(l.taskType),
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          widget.plantName,
                          style: const TextStyle(
                            fontSize: 12,
                            color: Colors.black45,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              _kv('完成时间', t == null ? l.doneAt : TimeUtils.display(t)),
              _kv('用量', l.amountLabel ?? '未记录'),
              if (l.dilution != null && l.dilution!.isNotEmpty)
                _kv('稀释比例', l.dilution!),
              _kv('备注', (l.note == null || l.note!.isEmpty) ? '无' : l.note!),
            ],
          ),
        ),

        if (_photoFile != null) ...[
          const SizedBox(height: 12),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFFE3EAE5)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Padding(
                  padding: EdgeInsets.only(left: 4, bottom: 8),
                  child: Text(
                    '照片',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                  ),
                ),
                GestureDetector(
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => PhotoViewerPage.single(
                        file: _photoFile!,
                        title: widget.plantName,
                      ),
                    ),
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: Image.file(
                      _photoFile!,
                      width: double.infinity,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => Container(
                        height: 120,
                        alignment: Alignment.center,
                        color: const Color(0xFFF0F3F0),
                        child: const Text(
                          '照片文件缺失',
                          style: TextStyle(fontSize: 12, color: Colors.black38),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],

        const SizedBox(height: 12),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xFFE3EAE5)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                '记录信息',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 8),
              _kv('记录编号', l.id),
              _kv('记录人', _memberName.isEmpty ? l.memberId : _memberName),
              _kv('是否补录', l.isBackfill ? '是' : '否'),
              if (created != null) _kv('录入时间', TimeUtils.display(created)),
            ],
          ),
        ),
        const SizedBox(height: 30),
        Center(
          child: Text(
            '记录时间与周期联动：改这里不会改变下次到期时间',
            style: TextStyle(
              fontSize: 11,
              color: Colors.black.withValues(alpha: 0.3),
            ),
          ),
        ),
      ],
    );
  }

  Widget _kv(String k, String v) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 76,
            child: Text(
              k,
              style: const TextStyle(fontSize: 12, color: Colors.black45),
            ),
          ),
          Expanded(
            child: SelectableText(v, style: const TextStyle(fontSize: 13)),
          ),
        ],
      ),
    );
  }

  IconData _iconOf(String taskType) => switch (taskType) {
    TaskTypes.water => Icons.opacity,
    TaskTypes.changeWater => Icons.water_drop_outlined,
    TaskTypes.nutrient => Icons.science_outlined,
    TaskTypes.mist => Icons.air,
    TaskTypes.loosen => Icons.grass,
    TaskTypes.rotate => Icons.rotate_right,
    TaskTypes.prune => Icons.content_cut,
    TaskTypes.clean => Icons.cleaning_services_outlined,
    TaskTypes.pestCheck => Icons.pest_control_outlined,
    TaskTypes.growth => Icons.photo_camera_outlined,
    _ => Icons.task_alt,
  };
}

/// 编辑记录返回的结果。
typedef _EditResult = ({double? amount, String unit, String note});

/// 编辑用量与备注的对话框。
///
/// 自己管理 TextEditingController：外部不要在 showDialog 返回后 dispose，
/// 否则会触发 "A TextEditingController was used after being disposed"。
class _EditLogDialog extends StatefulWidget {
  final CareLog log;

  const _EditLogDialog({required this.log});

  @override
  State<_EditLogDialog> createState() => _EditLogDialogState();
}

class _EditLogDialogState extends State<_EditLogDialog> {
  late final TextEditingController _amountCtrl;
  late final TextEditingController _noteCtrl;
  late String _unit;

  @override
  void initState() {
    super.initState();
    final v = widget.log.amountValue;
    _amountCtrl = TextEditingController(
      text: v == null
          ? ''
          : (v == v.roundToDouble() ? v.toInt().toString() : v.toString()),
    );
    _noteCtrl = TextEditingController(text: widget.log.note ?? '');
    _unit = widget.log.amountUnit ?? 'ml';
  }

  @override
  void dispose() {
    _amountCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  void _submit() {
    final text = _amountCtrl.text.trim();
    Navigator.of(context).pop<_EditResult>((
      amount: text.isEmpty ? null : double.tryParse(text),
      unit: _unit,
      note: _noteCtrl.text.trim(),
    ));
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('编辑记录'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _amountCtrl,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: const InputDecoration(
                      labelText: '用量',
                      isDense: true,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                DropdownButton<String>(
                  value: _unit,
                  items: const [
                    DropdownMenuItem(value: 'ml', child: Text('ml')),
                    DropdownMenuItem(value: 'L', child: Text('L')),
                    DropdownMenuItem(value: '滴', child: Text('滴')),
                    DropdownMenuItem(value: '次', child: Text('次')),
                  ],
                  onChanged: (v) => setState(() => _unit = v ?? 'ml'),
                ),
              ],
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _noteCtrl,
              maxLines: 3,
              maxLength: 200,
              decoration: const InputDecoration(labelText: '备注', isDense: true),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        FilledButton(onPressed: _submit, child: const Text('保存')),
      ],
    );
  }
}
