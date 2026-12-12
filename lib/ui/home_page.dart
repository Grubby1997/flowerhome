import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../core/time_utils.dart';
import '../data/models/care_schedule.dart';
import '../data/models/plant.dart';
import '../data/repos/photo_repo.dart';
import '../data/repos/plant_repo.dart';
import '../data/repos/schedule_repo.dart';
import '../data/services/photo_service.dart';
import '../data/services/photo_storage.dart';
import '../data/migrations/photo_migrator.dart';
import '../data/repos/setting_repo.dart';
import 'add_plant_page.dart';
import 'archived_plants_page.dart';
import 'plant_detail_page.dart';
import 'recycle_bin_page.dart';
import 'data_center_page.dart';
import 'reminder_settings_page.dart';
import 'widgets/text_input_dialog.dart';

/// 花房：全部花株列表。
class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _PlantItem {
  final Plant plant;
  final CareSchedule? schedule;
  final File? coverThumb;

  _PlantItem(this.plant, this.schedule, this.coverThumb);
}

class _HomePageState extends State<HomePage> {
  static const _green = Color(0xFF2E7D5B);

  String _title = SettingRepo.defaultHomeTitle;
  List<_PlantItem> _items = [];
  bool _loading = true;
  bool _needPhotoPermission = false;

  /// 上次导出备份的时间，null 表示从没备份过
  DateTime? _lastBackupAt;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final title = await SettingRepo.instance.getHomeTitle();
    final needPerm = !(await PhotoStorage.hasPermission());
    final lastBackupRaw = await SettingRepo.instance.getLastBackupAt();
    final plants = await PlantRepo.instance.list();
    final items = <_PlantItem>[];
    for (final p in plants) {
      final s = await ScheduleRepo.instance.mostUrgent(p.id);
      File? cover;
      if (p.coverPhotoId != null) {
        final ph = await PhotoRepo.instance.findById(p.coverPhotoId!);
        if (ph != null) {
          cover = await PhotoService.instance.absoluteFile(ph, thumb: true);
        }
      }
      items.add(_PlantItem(p, s, cover));
    }
    if (!mounted) return;
    setState(() {
      _title = title;
      _items = items;
      _loading = false;
      _needPhotoPermission = needPerm;
      _lastBackupAt = lastBackupRaw == null
          ? null
          : DateTime.tryParse(lastBackupRaw);
    });
  }

  /// 申请公共存储权限，授权后把老照片搬到相册目录
  Future<void> _askPhotoPermission() async {
    final ok = await PhotoStorage.ensurePermission();
    if (!ok) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('请授予「所有文件访问」权限，照片才能存到相册')));
      return;
    }
    await PhotoMigrator.run();
    await _load();
  }

  /// 点标题修改花房名称，存在 app_setting 里，重启后保留。
  Future<void> _editTitle() async {
    final v = await showTextInputDialog(
      context,
      title: '修改花房名称',
      initialValue: _title,
      hint: '例如：我的阳台花园',
      maxLength: 12,
      confirmLabel: '保存',
    );
    if (v == null) return;

    final title = v.trim().isEmpty ? SettingRepo.defaultHomeTitle : v.trim();
    await SettingRepo.instance.setHomeTitle(title);
    if (!mounted) return;
    setState(() => _title = title);
  }

  Future<void> _openArchived() async {
    final changed = await Navigator.of(
      context,
    ).push<bool>(MaterialPageRoute(builder: (_) => const ArchivedPlantsPage()));
    if (changed == true) _load();
  }

  Future<void> _openRecycleBin() async {
    final changed = await Navigator.of(context)
        .push<bool>(MaterialPageRoute(builder: (_) => const RecycleBinPage()));
    if (changed == true) _load();
  }

  Future<void> _openAdd() async {
    final created = await Navigator.of(context)
        .push<bool>(MaterialPageRoute(builder: (_) => const AddPlantPage()));
    if (created == true) _load();
  }

  Future<void> _openDataCenter() async {
    await Navigator.of(context)
        .push(MaterialPageRoute(builder: (_) => const DataCenterPage()));
    await _load();
  }

  Future<void> _openReminders() async {
    await Navigator.of(context)
        .push(MaterialPageRoute(builder: (_) => const ReminderSettingsPage()));
    // 设置里可能改了时间，回来重新加载
    await _load();
  }

  Future<void> _openDetail(Plant p) async {
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => PlantDetailPage(plantId: p.id)),
    );
    if (changed == true) _load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF7FAF8),
      appBar: AppBar(
        title: InkWell(
          onTap: _editTitle,
          borderRadius: BorderRadius.circular(6),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 2),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(child: Text(_title, overflow: TextOverflow.ellipsis)),
                const SizedBox(width: 6),
                const Icon(
                  Icons.edit_outlined,
                  size: 15,
                  color: Colors.white70,
                ),
              ],
            ),
          ),
        ),
        backgroundColor: _green,
        foregroundColor: Colors.white,
        elevation: 0,
        actions: [
          IconButton(
            onPressed: _openDataCenter,
            icon: const Icon(Icons.bar_chart),
            tooltip: '统计与备份',
          ),
          IconButton(
            onPressed: _openReminders,
            icon: const Icon(Icons.notifications_none),
            tooltip: '养护提醒',
          ),
          IconButton(
            onPressed: _openArchived,
            icon: const Icon(Icons.archive_outlined),
            tooltip: '已归档',
          ),
          IconButton(
            onPressed: _openRecycleBin,
            icon: const Icon(Icons.delete_outline),
            tooltip: '回收站',
          ),
        ],
      ),
      body: Column(
        children: [
          if (_needPhotoPermission && !_loading) _permissionBanner(),
          if (!_loading) _backupBanner(),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _items.isEmpty
                ? _emptyView()
                : _listView(),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _openAdd,
        backgroundColor: _green,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add),
        label: const Text('添加花株'),
      ),
    );
  }

  /// 备份提醒条：从没备份过、或者超过 7 天没备份时高亮，否则淡淡一行
  Widget _backupBanner() {
    final last = _lastBackupAt;

    // 按「日历天」算，不是按 24 小时。
    // 昨晚 23:00 备份，今早 8:00 打开应该是「1 天前」而不是「今天已备份」。
    int? days;
    if (last != null) {
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      final backupDay = DateTime(last.year, last.month, last.day);
      days = today.difference(backupDay).inDays;
    }

    // 三档：从没备份=红，超过 30 天=红，超过 15 天=橙，其余=灰
    const redBg = Color(0xFFFDECEA);
    const redFg = Color(0xFFC62828);
    const orangeBg = Color(0xFFFFF4E5);
    const orangeFg = Color(0xFFEF6C00);
    // 15 天以内是安全状态，用绿色
    const normalBg = Color(0xFFE8F5EE);
    const normalFg = Color(0xFF2E7D5B);

    final Color bg;
    final Color fg;
    final IconData icon;
    final String text;
    final String action;

    if (last == null) {
      bg = redBg;
      fg = redFg;
      icon = Icons.gpp_maybe_outlined;
      text = '从没备份过，手机丢了数据就没了';
      action = '立即备份';
    } else if (days! > 30) {
      bg = redBg;
      fg = redFg;
      icon = Icons.gpp_maybe_outlined;
      text = '上次备份：${(days / 30).floor()} 个月前，该备份了';
      action = '去备份';
    } else if (days > 15) {
      bg = orangeBg;
      fg = orangeFg;
      icon = Icons.shield_outlined;
      text = '上次备份：$days 天前';
      action = '去备份';
    } else if (days == 0) {
      bg = normalBg;
      fg = normalFg;
      icon = Icons.verified_user_outlined;
      text = '今天已备份';
      action = '查看';
    } else {
      bg = normalBg;
      fg = normalFg;
      icon = Icons.verified_user_outlined;
      text = '上次备份：$days 天前';
      action = '查看';
    }

    return Material(
      color: bg,
      child: InkWell(
        onTap: _openDataCenter,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
          child: Row(
            children: [
              Icon(icon, size: 16, color: fg),
              const SizedBox(width: 8),
              Expanded(
                child: Text(text, style: TextStyle(fontSize: 12, color: fg)),
              ),
              Text(
                action,
                style: TextStyle(
                  fontSize: 12,
                  color: fg,
                  fontWeight: FontWeight.w600,
                ),
              ),
              Icon(Icons.chevron_right, size: 16, color: fg),
            ],
          ),
        ),
      ),
    );
  }

  Widget _permissionBanner() {
    const orange = Color(0xFFEF6C00);
    return Material(
      color: const Color(0xFFFFF4E5),
      child: InkWell(
        onTap: _askPhotoPermission,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
          child: Row(
            children: [
              const Icon(Icons.folder_off_outlined, size: 18, color: orange),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  '照片要存进系统相册，需要「所有文件访问」权限',
                  style: TextStyle(fontSize: 12, color: orange),
                ),
              ),
              const SizedBox(width: 8),
              const Text(
                '去开启',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: orange,
                ),
              ),
              const Icon(Icons.chevron_right, size: 16, color: orange),
            ],
          ),
        ),
      ),
    );
  }

  Widget _emptyView() {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.local_florist_outlined,
            size: 72,
            color: _green.withValues(alpha: 0.35),
          ),
          const SizedBox(height: 16),
          const Text(
            '花房还是空的',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 8),
          const Text(
            '添加第一盆花，开始记录它的养护节奏',
            style: TextStyle(color: Colors.black54, fontSize: 13),
          ),
          const SizedBox(height: 24),
          FilledButton.icon(
            onPressed: _openAdd,
            icon: const Icon(Icons.add),
            label: const Text('添加第一盆花'),
            style: FilledButton.styleFrom(
              backgroundColor: _green,
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
            ),
          ),
        ],
      ),
    );
  }

  Widget _listView() {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
          child: Align(
            alignment: Alignment.centerLeft,
            child: Text(
              '共 ${_items.length} 盆 · 长按可拖动排序',
              style: const TextStyle(color: Colors.black45, fontSize: 12),
            ),
          ),
        ),
        Expanded(
          child: ReorderableListView.builder(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
            itemCount: _items.length,
            onReorderItem: _onReorderItem,
            itemBuilder: (context, index) {
              final item = _items[index];
              return Padding(
                key: ValueKey(item.plant.id),
                padding: const EdgeInsets.only(bottom: 10),
                child: _plantCard(item),
              );
            },
          ),
        ),
      ],
    );
  }

  /// 拖动结束后立刻写回数据库，下次启动保持这个顺序。
  ///
  /// 用 onReorderItem：它给的 newIndex 已经按"先移除后插入"调整过，
  /// 不需要再手动 `if (newIndex > oldIndex) newIndex--`。
  void _onReorderItem(int oldIndex, int newIndex) {
    setState(() {
      final item = _items.removeAt(oldIndex);
      _items.insert(newIndex, item);
    });
    _persistOrder();
  }

  Future<void> _persistOrder() async {
    final ids = _items.map((e) => e.plant.id).toList();
    await PlantRepo.instance.reorder(ids);
  }

  Widget _plantCard(_PlantItem item) {
    final p = item.plant;
    final s = item.schedule;
    final days = s?.daysUntilDue;
    final dueText = days == null ? '未设置周期' : TimeUtils.countdown(days);

    Color dueColor;
    if (days == null) {
      dueColor = Colors.black45;
    } else if (days < 0) {
      dueColor = days <= -3 ? const Color(0xFFC62828) : const Color(0xFFEF6C00);
    } else if (days == 0) {
      dueColor = const Color(0xFFF9A825);
    } else {
      dueColor = _green;
    }

    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => _openDetail(p),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xFFE3EAE5)),
          ),
          child: Row(
            children: [
              Container(
                width: 48,
                height: 48,
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(
                  color: _green.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(10),
                ),
                alignment: Alignment.center,
                child: item.coverThumb != null
                    ? Image.file(
                        item.coverThumb!,
                        width: 48,
                        height: 48,
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => Text(
                          p.name.isEmpty ? '?' : p.name.substring(0, 1),
                          style: const TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                            color: _green,
                          ),
                        ),
                      )
                    : Text(
                        p.name.isEmpty ? '?' : p.name.substring(0, 1),
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                          color: _green,
                        ),
                      ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      p.name,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${p.mediumLabel} · ${_locationLabel(p.locationId)}',
                      style: const TextStyle(
                        fontSize: 12,
                        color: Colors.black45,
                      ),
                    ),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    dueText,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: dueColor,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    s == null ? '' : TaskTypes.labelOf(s.taskType),
                    style: const TextStyle(fontSize: 11, color: Colors.black38),
                  ),
                ],
              ),
              const SizedBox(width: 4),
              const Icon(Icons.chevron_right, size: 18, color: Colors.black26),
            ],
          ),
        ),
      ),
    );
  }

  String _locationLabel(String? locationId) {
    if (locationId == null || locationId.isEmpty) return '未指定位置';
    const rooms = {
      'living': '客厅',
      'bedroom': '卧室',
      'study': '书房',
      'balcony': '阳台',
      'bathroom': '卫生间',
      'kitchen': '厨房',
      'office': '办公室',
    };
    // 自定义位置直接显示原文
    return rooms[locationId] ?? locationId;
  }
}
