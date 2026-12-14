import 'dart:async';
import 'dart:io';

import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../core/time_utils.dart';
import '../data/models/care_log.dart';
import '../data/models/care_schedule.dart';
import '../data/models/photo.dart';
import '../data/models/plant.dart';
import '../data/models/species_template.dart';
import '../data/repos/log_repo.dart';
import '../data/repos/photo_repo.dart';
import '../data/services/photo_service.dart';
import '../data/services/reminder_service.dart';
import '../data/repos/plant_reminder_repo.dart';
import '../data/repos/plant_repo.dart';
import '../data/repos/schedule_repo.dart';
import '../data/repos/template_repo.dart';
import 'care_log_by_type_page.dart';
import 'photo_gallery_page.dart';
import 'photo_viewer_page.dart';
import 'care_log_detail_page.dart';
import 'care_log_page.dart';
import 'edit_plant_page.dart';
import 'widgets/check_in_sheet.dart';
import 'widgets/quick_date_picker.dart';
import 'widgets/wheel_time_picker.dart';
import 'widgets/text_input_dialog.dart';

/// 花株详情：基本信息 + 周期规则。
class PlantDetailPage extends StatefulWidget {
  final String plantId;

  const PlantDetailPage({super.key, required this.plantId});

  @override
  State<PlantDetailPage> createState() => _PlantDetailPageState();
}

class _PlantDetailPageState extends State<PlantDetailPage> {
  static const _green = Color(0xFF2E7D5B);

  Plant? _plant;
  SpeciesTemplate? _template;
  List<CareSchedule> _schedules = [];
  List<CareLog> _logs = [];
  Photo? _cover;
  File? _coverFile;
  int _photoCount = 0;
  List<PlantReminder> _reminders = [];
  List<Photo> _allPhotos = [];
  List<Photo> _recentPhotos = [];
  final Map<String, File> _photoThumbs = {};
  int _totalLogs = 0;
  bool _loading = true;
  bool _changed = false;

  static const _locations = <String, String>{
    'living': '客厅',
    'bedroom': '卧室',
    'study': '书房',
    'balcony': '阳台',
    'bathroom': '卫生间',
    'kitchen': '厨房',
    'office': '办公室',
  };

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final p = await PlantRepo.instance.findById(widget.plantId);
    final s = await ScheduleRepo.instance.byPlant(widget.plantId);
    SpeciesTemplate? t;
    if (p?.speciesId != null) {
      t = await TemplateRepo.instance.findById(p!.speciesId!);
    }
    final logs = await LogRepo.instance.byPlant(widget.plantId, limit: 200);
    final total = logs.length;

    Photo? cover;
    File? coverFile;
    if (p?.coverPhotoId != null) {
      cover = await PhotoRepo.instance.findById(p!.coverPhotoId!);
      if (cover != null) {
        coverFile = await PhotoService.instance.absoluteFile(cover);
      }
    }
    final allGrowthPhotos = await PhotoRepo.instance.byGrowthLogs(
      widget.plantId,
    );
    final photoCount = allGrowthPhotos.length;

    // 这盆花自定义的提醒时间（为空则用全局）
    final reminders = await PlantReminderRepo.instance.byPlant(widget.plantId);

    // 详情页只预览最近几张，全部在照片画廊里看
    final recent = allGrowthPhotos.take(6).toList();
    final thumbs = <String, File>{};
    for (final ph in recent) {
      thumbs[ph.id] = await PhotoService.instance.absoluteFile(ph, thumb: true);
    }

    if (!mounted) return;
    setState(() {
      _plant = p;
      _schedules = s;
      _template = t;
      _logs = logs;
      _cover = cover;
      _coverFile = coverFile;
      _reminders = reminders;
      _photoCount = photoCount;
      _allPhotos = allGrowthPhotos;
      _recentPhotos = recent;
      _photoThumbs
        ..clear()
        ..addAll(thumbs);
      _totalLogs = total;
      _loading = false;
    });
  }

  /// 给这盆花加一条提醒时间
  Future<void> _addReminder() async {
    final picked = await showWheelTimePicker(
      context: context,
      initialTime: const TimeOfDay(hour: 10, minute: 0),
      title: '这盆花几点提醒',
    );
    if (picked == null) return;

    await PlantReminderRepo.instance.add(
      plantId: widget.plantId,
      hour: picked.hour,
      minute: picked.minute,
    );
    await _load();
    unawaited(ReminderService.instance.reschedule());
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          '已加提醒 ${picked.hour.toString().padLeft(2, '0')}:'
          '${picked.minute.toString().padLeft(2, '0')}',
        ),
      ),
    );
  }

  /// 点时间标签直接改
  Future<void> _editReminder(PlantReminder r) async {
    final picked = await showWheelTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: r.hour, minute: r.minute),
      title: '修改提醒时间',
    );
    if (picked == null) return;
    if (picked.hour == r.hour && picked.minute == r.minute) return;

    await PlantReminderRepo.instance.update(r.id, picked.hour, picked.minute);
    await _load();
    unawaited(ReminderService.instance.reschedule());
    if (!mounted) return;
    final label =
        '${picked.hour.toString().padLeft(2, '0')}:'
        '${picked.minute.toString().padLeft(2, '0')}';
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text('提醒时间改为 $label')));
  }

  Future<void> _removeReminder(PlantReminder r) async {
    await PlantReminderRepo.instance.remove(r.id);
    await _load();
    unawaited(ReminderService.instance.reschedule());
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text('已删除提醒 ${r.label}')));
  }

  /// 封面：拍照 / 从相册选 / 移除 / 看全部照片
  Future<void> _pickCover() async {
    final action = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('拍照'),
              onTap: () => Navigator.pop(ctx, 'camera'),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('从相册选择'),
              onTap: () => Navigator.pop(ctx, 'gallery'),
            ),
            if (_photoCount > 0)
              ListTile(
                leading: const Icon(Icons.grid_view),
                title: Text('查看全部照片（$_photoCount 张）'),
                onTap: () => Navigator.pop(ctx, 'gallery_all'),
              ),
            if (_cover != null)
              ListTile(
                leading: const Icon(Icons.hide_image_outlined),
                title: const Text('移除封面'),
                onTap: () => Navigator.pop(ctx, 'remove'),
              ),
          ],
        ),
      ),
    );
    if (action == null) return;

    if (action == 'gallery_all') {
      await _openGallery();
      return;
    }

    if (action == 'remove') {
      final cover = _cover;
      await PlantRepo.instance.setCoverPhoto(widget.plantId, null);
      // 封面是单独拍的（没挂在养护记录上）才删照片；
      // 如果它是某条生长记录里的照片，只解绑，记录还要用它。
      if (cover != null && cover.logId == null) {
        await PhotoService.instance.deleteFiles(cover);
        await PhotoRepo.instance.hardDelete(cover.id);
      }
      if (!mounted) return;
      setState(() {
        _cover = null;
        _coverFile = null;
      });
      // 通知首页刷新，否则列表里还留着旧缩略图
      _changed = true;
      return;
    }

    final photo = await PhotoService.instance.pickAndSave(
      plantId: widget.plantId,
      source: action == 'camera' ? ImageSource.camera : ImageSource.gallery,
    );
    if (photo == null) return;

    await PlantRepo.instance.setCoverPhoto(widget.plantId, photo.id);
    final f = await PhotoService.instance.absoluteFile(photo);
    if (!mounted) return;
    setState(() {
      _cover = photo;
      _coverFile = f;
    });
    _changed = true;
  }

  Future<void> _openGallery() async {
    final p = _plant;
    if (p == null) return;
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => PhotoGalleryPage(plantId: p.id, plantName: p.name),
      ),
    );
    await _load();
  }

  Future<void> _openPhoto(int index) async {
    final files = <File>[];
    for (final p in _allPhotos) {
      files.add(await PhotoService.instance.absoluteFile(p));
    }
    if (!mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => PhotoViewerPage(
          files: files,
          initialIndex: index,
          title: _plant?.name,
        ),
      ),
    );
  }

  /// 打卡：弹面板收集可选用量与备注，确认后写记录并顺延周期。
  Future<void> _checkIn(CareSchedule s) async {
    final last = await LogRepo.instance.lastOfSchedule(
      plantId: widget.plantId,
      taskType: s.taskType,
    );
    if (!mounted) return;

    final result = await showCheckInSheet(
      context,
      schedule: s,
      plantName: _plant?.name ?? '',
      lastDoneAt: TimeUtils.parse(last?.doneAt ?? s.lastDoneAt),
    );
    if (result == null) return;

    final log = await LogRepo.instance.checkIn(
      schedule: s,
      amountValue: result.amountValue,
      amountUnit: result.amountUnit,
      note: result.note,
      doneAt: result.doneAt,
      isBackfill: result.isBackfill,
    );

    // 打卡前拍的照挂到这条记录上
    final photoId = result.photoId;
    if (photoId != null) {
      await PhotoRepo.instance.attachToLog(photoId, log.id);
      await LogRepo.instance.setPhotoId(log.id, photoId);
    }

    _changed = true;
    await _load();
    // 到期日变了，提醒也要跟着重排
    unawaited(ReminderService.instance.reschedule());
    if (!mounted) return;

    // 从刷新后的规则里取新的下次日期，反馈给用户
    final updated = _schedules.firstWhere((e) => e.id == s.id, orElse: () => s);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          '已完成${TaskTypes.labelOf(s.taskType)}，'
          '下次 ${TimeUtils.date(updated.nextDueAt)}',
        ),
      ),
    );
  }

  Future<void> _openLogs() async {
    final p = _plant;
    if (p == null) return;
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => CareLogPage(plantId: p.id, plantName: p.name),
      ),
    );
    // 记录页里可能改了备注或删了记录，回来统一刷新
    await _load();
  }

  /// 打开单条记录详情。
  Future<void> _openLogDetail(CareLog l) async {
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) =>
            CareLogDetailPage(logId: l.id, plantName: _plant?.name ?? ''),
      ),
    );
    if (changed == true) {
      _changed = true;
      await _load();
    }
  }

  /// 保存养护类型拖动后的顺序。
  void _onReorderSchedules(int oldIndex, int newIndex) {
    setState(() {
      final item = _schedules.removeAt(oldIndex);
      _schedules.insert(newIndex, item);
    });
    ScheduleRepo.instance.reorder(_schedules.map((e) => e.id).toList());
  }

  /// 删除一条养护项（硬删除，历史记录保留）。生长记录不可删除。
  Future<void> _deleteSchedule(CareSchedule s) async {
    if (s.taskType == TaskTypes.growth) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('生长记录是每盆花的必备类型，不能删除')));
      return;
    }

    final label = TaskTypes.labelOf(s.taskType);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('删除「$label」？'),
        content: const Text(
          '删除后这项不再出现在养护类型里，也不会再提醒。'
          '该养护项已有的历史记录会保留。',
        ),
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

    await ScheduleRepo.instance.delete(s.id);
    _changed = true;
    await _load();
    unawaited(ReminderService.instance.reschedule());
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text('已删除「$label」')));
  }

  /// 手动修改"上次完成时间"，下次到期会跟着重算。
  Future<void> _editLastDone(CareSchedule s) async {
    final current = TimeUtils.parse(s.lastDoneAt);
    final now = DateTime.now();

    final picked = await showQuickDatePicker(
      context: context,
      initialDate: current ?? now,
      firstDate: DateTime(2000),
      lastDate: now,
    );
    if (picked == null) return;

    final at = DateTime(
      picked.year,
      picked.month,
      picked.day,
      current?.hour ?? now.hour,
      current?.minute ?? now.minute,
    );
    await ScheduleRepo.instance.updateLastDoneAt(s.id, at);
    _changed = true;
    await _load();
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text('上次时间已改为 ${TimeUtils.date(at)}')));
  }

  /// 添加养护项：先选类型，再设间隔。
  Future<void> _addSchedule() async {
    final existing = _schedules.map((s) => s.taskType).toSet();
    final available = TaskTypes.labels.keys
        .where((t) => !existing.contains(t))
        .toList();

    if (available.isEmpty) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('所有养护项都已添加')));
      return;
    }

    final type = await showDialog<String>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: const Text('添加养护项'),
        children: [
          for (final t in available)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(ctx, t),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Row(
                  children: [
                    Icon(_iconOf(t), size: 20, color: _green),
                    const SizedBox(width: 12),
                    Text(
                      TaskTypes.labelOf(t),
                      style: const TextStyle(fontSize: 15),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
    if (type == null) return;
    if (!mounted) return;

    final input = await showTextInputDialog(
      context,
      title: '${TaskTypes.labelOf(type)}间隔',
      initialValue: '7',
      numberOnly: true,
      maxLength: 3,
      suffixText: '天',
      helperText: '1-365 天',
      confirmLabel: '添加',
    );
    if (input == null) return;

    final days = int.tryParse(input);
    if (days == null || days < 1 || days > 365) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('间隔需在 1 到 365 天之间')));
      return;
    }

    await ScheduleRepo.instance.create(
      plantId: widget.plantId,
      taskType: type,
      intervalDays: days,
    );
    _changed = true;
    await _load();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('已添加${TaskTypes.labelOf(type)}，每 $days 天')),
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

  Future<void> _editInterval(CareSchedule s) async {
    final input = await showTextInputDialog(
      context,
      title: '修改${TaskTypes.labelOf(s.taskType)}间隔',
      initialValue: '${s.intervalDays}',
      numberOnly: true,
      maxLength: 4,
      suffixText: '天',
      confirmLabel: '保存',
    );

    // 取消：什么都不做，也不能报错
    if (input == null) return;

    final v = int.tryParse(input);
    if (v == null || v < 1 || v > 365) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('间隔需在 1 到 365 天之间')));
      return;
    }

    await ScheduleRepo.instance.updateInterval(s.id, v);
    _changed = true;
    await _load();
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text('已改为每 $v 天')));
  }

  Future<void> _onMenu(String action, Plant p) async {
    if (action == 'delete') {
      await _delete();
      return;
    }

    if (action == 'archive') {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('归档这盆花？'),
          content: const Text(
            '归档后不再出现在花房列表，也不会再提醒，'
            '但所有记录都会保留，随时可以取消归档。',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('归档'),
            ),
          ],
        ),
      );
      if (ok != true) return;
      await PlantRepo.instance.archive(p.id);
      if (!mounted) return;
      Navigator.of(context).pop(true);
      return;
    }

    if (action == 'restore') {
      await PlantRepo.instance.restoreFromArchive(p.id);
      _changed = true;
      await _load();
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('已取消归档')));
    }
  }

  Future<void> _edit(Plant p) async {
    final changed = await Navigator.of(context)
        .push<bool>(MaterialPageRoute(builder: (_) => EditPlantPage(plant: p)));
    if (changed == true) {
      _changed = true;
      await _load();
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('档案已更新')));
    }
  }

  Future<void> _delete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('删除这盆花？'),
        content: const Text('删除后进入回收站，可以随时恢复，也可以在那里彻底删除。'),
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
    await PlantRepo.instance.softDelete(widget.plantId);
    if (!mounted) return;
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final p = _plant;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) Navigator.of(context).pop(_changed);
      },
      child: Scaffold(
        backgroundColor: const Color(0xFFF7FAF8),
        appBar: AppBar(
          title: Text(p?.name ?? '花株详情'),
          backgroundColor: _green,
          foregroundColor: Colors.white,
          actions: [
            if (p != null) ...[
              IconButton(
                onPressed: () => _edit(p),
                icon: const Icon(Icons.edit_outlined),
                tooltip: '编辑档案',
              ),
              PopupMenuButton<String>(
                onSelected: (v) => _onMenu(v, p),
                itemBuilder: (_) => [
                  if (p.status == 'active')
                    const PopupMenuItem(value: 'archive', child: Text('归档'))
                  else
                    const PopupMenuItem(value: 'restore', child: Text('取消归档')),
                  const PopupMenuItem(value: 'delete', child: Text('删除')),
                ],
              ),
            ],
          ],
        ),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : p == null
            ? const Center(child: Text('花株不存在或已删除'))
            : _content(p),
      ),
    );
  }

  Widget _content(Plant p) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  GestureDetector(
                    onTap: _pickCover,
                    child: Container(
                      width: 56,
                      height: 56,
                      clipBehavior: Clip.antiAlias,
                      decoration: BoxDecoration(
                        color: _green.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      alignment: Alignment.center,
                      child: _coverFile != null
                          ? Image.file(
                              _coverFile!,
                              width: 56,
                              height: 56,
                              fit: BoxFit.cover,
                              errorBuilder: (_, _, _) => Text(
                                p.name.isEmpty ? '?' : p.name.substring(0, 1),
                                style: const TextStyle(
                                  fontSize: 24,
                                  fontWeight: FontWeight.bold,
                                  color: _green,
                                ),
                              ),
                            )
                          : Text(
                              p.name.isEmpty ? '?' : p.name.substring(0, 1),
                              style: const TextStyle(
                                fontSize: 24,
                                fontWeight: FontWeight.bold,
                                color: _green,
                              ),
                            ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          p.name,
                          style: const TextStyle(
                            fontSize: 19,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 6,
                          children: [
                            _chip(p.mediumLabel),
                            _chip(_locationLabel(p.locationId)),
                            if (_template != null) _chip(_template!.name),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              if (p.description != null && p.description!.isNotEmpty) ...[
                const SizedBox(height: 14),
                Text(
                  p.description!,
                  style: const TextStyle(fontSize: 13, color: Colors.black54),
                ),
              ],
            ],
          ),
        ),

        const SizedBox(height: 20),
        _card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Text(
                    '档案信息',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                  ),
                  const Spacer(),
                  TextButton.icon(
                    onPressed: () => _edit(p),
                    icon: const Icon(Icons.edit_outlined, size: 15),
                    label: const Text('编辑'),
                    style: TextButton.styleFrom(
                      foregroundColor: _green,
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              _kv('编号', p.id),
              _kv('培养方式', p.mediumLabel),
              _kv('状态', p.status == 'active' ? '正常' : '已归档'),
              _kv('光照', _lightLabel(p.lightPref)),
              _kv('浇水偏好', _waterLabel(p.waterPref)),
              if (p.tempMin != null || p.tempMax != null)
                _kv('适宜温度', _rangeText(p.tempMin, p.tempMax, '℃')),
              if (p.humidityMin != null || p.humidityMax != null)
                _kv('适宜湿度', _rangeText(p.humidityMin, p.humidityMax, '%')),
              _kv('毒性', _toxicityLabel(p.toxicity)),
              _kv('创建时间', _dateOnly(p.createdAt)),
              if (p.note != null && p.note!.isNotEmpty) _kv('注意事项', p.note!),
            ],
          ),
        ),

        const SizedBox(height: 20),
        Row(
          children: [
            const Text(
              '提醒时间',
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
            ),
            const Spacer(),
            TextButton.icon(
              onPressed: _addReminder,
              icon: const Icon(Icons.add, size: 16),
              label: const Text('添加'),
              style: TextButton.styleFrom(
                foregroundColor: _green,
                padding: const EdgeInsets.symmetric(horizontal: 8),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        _card(
          child: _reminders.isEmpty
              ? const Text(
                  '没有单独设置，跟随全局提醒时间',
                  style: TextStyle(fontSize: 12, color: Colors.black45),
                )
              : Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final r in _reminders)
                      Container(
                        padding: const EdgeInsets.fromLTRB(10, 6, 4, 6),
                        decoration: BoxDecoration(
                          color: _green.withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            // 点时间直接改
                            GestureDetector(
                              onTap: () => _editReminder(r),
                              behavior: HitTestBehavior.opaque,
                              child: Text(
                                r.label,
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: _green,
                                ),
                              ),
                            ),
                            const SizedBox(width: 2),
                            GestureDetector(
                              onTap: () => _removeReminder(r),
                              behavior: HitTestBehavior.opaque,
                              child: const Padding(
                                padding: EdgeInsets.all(2),
                                child: Icon(
                                  Icons.cancel,
                                  size: 16,
                                  color: Colors.black26,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
        ),

        const SizedBox(height: 20),
        Row(
          children: [
            const Text(
              '养护类型',
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
            ),
            const Spacer(),
            TextButton.icon(
              onPressed: _addSchedule,
              icon: const Icon(Icons.add, size: 16),
              label: const Text('添加'),
              style: TextButton.styleFrom(
                foregroundColor: _green,
                padding: const EdgeInsets.symmetric(horizontal: 8),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),

        if (_schedules.isEmpty)
          _card(child: const Text('还没有养护类型'))
        else
          ReorderableListView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            buildDefaultDragHandles: false,
            itemCount: _schedules.length,
            onReorderItem: _onReorderSchedules,
            itemBuilder: (context, index) {
              final s = _schedules[index];
              return ReorderableDelayedDragStartListener(
                key: ValueKey(s.id),
                index: index,
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: _scheduleCard(s, index),
                ),
              );
            },
          ),

        const SizedBox(height: 20),
        Row(
          children: [
            const Text(
              '养护记录',
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
            ),
            const Spacer(),
            if (_totalLogs > 0)
              TextButton(
                onPressed: _openLogs,
                style: TextButton.styleFrom(
                  foregroundColor: _green,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: Text(
                  '全部 $_totalLogs 次',
                  style: const TextStyle(fontSize: 12),
                ),
              ),
          ],
        ),
        const SizedBox(height: 8),
        if (_groupedLogs().isEmpty)
          _card(
            child: const Text(
              '还没有打卡记录，点上面的「完成」按钮记一次',
              style: TextStyle(fontSize: 12, color: Colors.black45),
            ),
          )
        else
          _card(
            child: Column(
              children: [
                for (final g in _groupedLogs())
                  _logRow(g.logs.first, type: g.type, count: g.logs.length),
              ],
            ),
          ),

        // 生长记录不按条展示，改成照片流
        if (_recentPhotos.isNotEmpty) ...[
          const SizedBox(height: 20),
          Row(
            children: [
              const Text(
                '生长照片',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
              ),
              const Spacer(),
              TextButton(
                onPressed: _openGallery,
                style: TextButton.styleFrom(
                  foregroundColor: _green,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: Text(
                  '全部 $_photoCount 张',
                  style: const TextStyle(fontSize: 12),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          _card(
            // 固定尺寸网格：每行 3 个、最多 2 行。
            // 超过 6 张时只显示前 5 张，第 6 格用「+N」表示还剩多少张。
            child: LayoutBuilder(
              builder: (context, constraints) {
                const gap = 6.0;
                final size = (constraints.maxWidth - gap * 2) / 3;
                final total = _photoCount;
                final hasMore = total > 6;
                final shownPhotos = hasMore ? 5 : total;
                final overflow = total - shownPhotos;

                return Wrap(
                  spacing: gap,
                  runSpacing: gap,
                  children: [
                    for (var i = 0; i < shownPhotos; i++)
                      SizedBox(
                        width: size,
                        height: size,
                        child: GestureDetector(
                          onTap: () => _openPhoto(i),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: _photoThumbs[_recentPhotos[i].id] != null
                                ? Image.file(
                                    _photoThumbs[_recentPhotos[i].id]!,
                                    fit: BoxFit.cover,
                                  )
                                : Container(
                                    color: const Color(0xFFE8EDE9),
                                    alignment: Alignment.center,
                                    child: const Icon(
                                      Icons.broken_image_outlined,
                                      size: 18,
                                      color: Colors.black26,
                                    ),
                                  ),
                          ),
                        ),
                      ),
                    if (hasMore)
                      SizedBox(
                        width: size,
                        height: size,
                        child: GestureDetector(
                          onTap: _openGallery,
                          child: Container(
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.55),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            alignment: Alignment.center,
                            child: Text(
                              '+$overflow',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 20,
                                fontWeight: FontWeight.bold,
                                height: 1,
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
          ),
        ],

        // 底部多留一段空间，避免最后一张记录卡被系统导航栏压住
        const SizedBox(height: 70),
      ],
    );
  }

  /// 按养护类型分组，每组内保持时间倒序，组之间按最新一条排序。
  List<({String type, List<CareLog> logs})> _groupedLogs() {
    final map = <String, List<CareLog>>{};
    for (final l in _logs) {
      map.putIfAbsent(l.taskType, () => []).add(l);
    }
    final list = map.entries.map((e) => (type: e.key, logs: e.value)).toList();
    list.sort((a, b) => b.logs.first.doneAt.compareTo(a.logs.first.doneAt));
    return list;
  }

  Widget _scheduleCard(CareSchedule s, int index) {
    final days = s.daysUntilDue;
    final due = s.nextDueAt;
    final lastDone = TimeUtils.parse(s.lastDoneAt);
    final color = days < 0
        ? const Color(0xFFC62828)
        : days == 0
        ? const Color(0xFFF9A825)
        : _green;

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        // 卡片本身不响应点击：改间隔走「每 N 天」，改上次时间走「上次：」，
        // 删除走右上角的垃圾桶图标；长按整卡用于拖动排序。
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xFFE3EAE5)),
          ),
          child: Row(
            children: [
              Icon(_iconOf(s.taskType), color: _green, size: 22),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      TaskTypes.labelOf(s.taskType),
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        GestureDetector(
                          onTap: () => _editInterval(s),
                          behavior: HitTestBehavior.opaque,
                          child: Text(
                            '每 ${s.intervalDays} 天',
                            style: const TextStyle(
                              fontSize: 12,
                              color: _green,
                              decoration: TextDecoration.underline,
                              decorationColor: _green,
                            ),
                          ),
                        ),
                        Text(
                          ' · 下次 ${TimeUtils.date(due)}',
                          style: const TextStyle(
                            fontSize: 12,
                            color: Colors.black45,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    GestureDetector(
                      onTap: () => _editLastDone(s),
                      behavior: HitTestBehavior.opaque,
                      child: Text(
                        lastDone == null
                            ? '上次：未记录'
                            : '上次：${TimeUtils.date(lastDone)}',
                        style: const TextStyle(
                          fontSize: 11,
                          color: _green,
                          decoration: TextDecoration.underline,
                          decorationColor: _green,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        TimeUtils.countdown(days),
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: color,
                        ),
                      ),
                      // 生长记录是必备类型，不显示删除入口
                      if (s.taskType != TaskTypes.growth) ...[
                        const SizedBox(width: 6),
                        GestureDetector(
                          onTap: () => _deleteSchedule(s),
                          behavior: HitTestBehavior.opaque,
                          child: Padding(
                            padding: const EdgeInsets.all(2),
                            child: Icon(
                              Icons.delete_outline,
                              size: 17,
                              color: Colors.black.withValues(alpha: 0.3),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    height: 30,
                    child: FilledButton(
                      onPressed: () => _checkIn(s),
                      style: FilledButton.styleFrom(
                        backgroundColor: _green,
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                      child: const Text('完成', style: TextStyle(fontSize: 12)),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// 单条养护记录（每类只展示最近一次）。
  ///
  /// [count] > 1 时右侧显示「共 N 次」，点击进入该类全部记录页；
  /// 只有一条时直接进记录详情。
  Widget _logRow(CareLog l, {required String type, int count = 1}) {
    final t = TimeUtils.parse(l.doneAt);
    final isToday =
        t != null &&
        TimeUtils.daysBetween(t, DateTime.now()) == 0 &&
        t.year == DateTime.now().year;

    return GestureDetector(
      onTap: () => count > 1 ? _openTypeLogs(type) : _openLogDetail(l),
      behavior: HitTestBehavior.opaque,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 7),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Icon(_iconOf(l.taskType), size: 15, color: _green),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        TaskTypes.labelOf(l.taskType),
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      if (l.amountLabel != null) ...[
                        const SizedBox(width: 6),
                        Text(
                          l.amountLabel!,
                          style: const TextStyle(
                            fontSize: 11,
                            color: Colors.black45,
                          ),
                        ),
                      ],
                    ],
                  ),
                  if (l.note != null && l.note!.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      l.note!,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 11,
                        color: Colors.black45,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 8),
            Text(
              t == null ? '' : (isToday ? '今天' : TimeUtils.date(t)),
              style: const TextStyle(fontSize: 11, color: Colors.black38),
            ),
            const SizedBox(width: 4),
            if (count > 1)
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '共 $count 次',
                    style: const TextStyle(fontSize: 10, color: _green),
                  ),
                  const Icon(Icons.chevron_right, size: 14, color: _green),
                ],
              )
            else
              const Icon(Icons.chevron_right, size: 14, color: Colors.black26),
          ],
        ),
      ),
    );
  }

  /// 打开某一类养护的全部记录页。
  Future<void> _openTypeLogs(String taskType) async {
    final p = _plant;
    if (p == null) return;
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => CareLogByTypePage(
          plantId: p.id,
          plantName: p.name,
          taskType: taskType,
        ),
      ),
    );
    if (changed == true) {
      _changed = true;
      await _load();
    }
  }

  /// 创建时间只展示到天。
  String _dateOnly(String iso) {
    final t = TimeUtils.parse(iso);
    return t == null ? iso : TimeUtils.date(t);
  }

  /// 区间文案：两端都有显示区间，只有一端显示 ≥ / ≤。
  String _rangeText(int? min, int? max, String unit) {
    if (min != null && max != null) return '$min—$max $unit';
    if (min != null) return '≥ $min $unit';
    if (max != null) return '≤ $max $unit';
    return '';
  }

  /// 已知键转中文；用户自定义的值原样返回，不能吞成「未设置」。
  String _lightLabel(String? v) {
    if (v == null || v.isEmpty) return '未设置';
    return switch (v) {
      'strong' => '强光',
      'medium' => '散射光',
      'low' => '耐阴',
      _ => v,
    };
  }

  String _waterLabel(String? v) {
    if (v == null || v.isEmpty) return '未设置';
    return switch (v) {
      'dry_before_water' => '见干见湿',
      'keep_moist' => '保持湿润',
      'drought_tolerant' => '耐旱',
      _ => v,
    };
  }

  String _locationLabel(String? v) {
    if (v == null || v.isEmpty) return '未指定位置';
    return _locations[v] ?? v;
  }

  String _toxicityLabel(int v) => switch (v) {
    1 => '对宠物有毒',
    2 => '对儿童有毒',
    3 => '两者皆有毒',
    4 => '有毒',
    _ => '无毒',
  };

  Widget _chip(String text) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: _green.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(text, style: const TextStyle(fontSize: 11, color: _green)),
    );
  }

  Widget _card({required Widget child}) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE3EAE5)),
      ),
      child: child,
    );
  }

  Widget _kv(String k, String v) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 84,
            child: Text(
              k,
              style: const TextStyle(fontSize: 12, color: Colors.black45),
            ),
          ),
          Expanded(
            child: SelectableText(v, style: const TextStyle(fontSize: 12)),
          ),
        ],
      ),
    );
  }
}
