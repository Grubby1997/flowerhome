import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../data/repos/user_repo.dart';
import '../data/services/backup_service.dart';
import '../data/services/reminder_service.dart';
import '../data/services/stats_service.dart';

/// 数据中心：用户资料 + 养护统计 + 备份导出/导入。
class DataCenterPage extends StatefulWidget {
  const DataCenterPage({super.key});

  @override
  State<DataCenterPage> createState() => _DataCenterPageState();
}

class _DataCenterPageState extends State<DataCenterPage> {
  static const _green = Color(0xFF2E7D5B);

  StatsOverview? _overview;
  List<DayCount> _trend = [];
  List<PlantStats> _plantStats = [];
  AppUser? _me;

  bool _loading = true;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final overview = await StatsService.instance.overview();
    final trend = await StatsService.instance.dailyTrend();
    final plants = await StatsService.instance.byPlant();
    final me = await UserRepo.instance.me();
    if (!mounted) return;
    setState(() {
      _overview = overview;
      _trend = trend;
      _plantStats = plants;
      _me = me;
      _loading = false;
    });
  }

  Future<void> _export() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final path = await BackupService.instance.export();
      if (!mounted) return;
      setState(() => _busy = false);
      _showResult('导出完成', path);
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      _toast('导出失败：$e');
    }
  }

  Future<void> _import() async {
    if (_busy) return;

    // file_picker 13.x：FilePicker.pickFile 直接返回单个文件
    final picked = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: ['zip'],
    );
    if (picked == null || picked.path == null) return;
    final path = picked.path!;

    if (!mounted) return;
    setState(() => _busy = true);
    try {
      final info = await BackupService.instance.inspect(path);
      if (!mounted) return;
      setState(() => _busy = false);

      // 让用户选要导入哪几类花，再确认覆盖
      var includeActive = info.activeCount > 0;
      var includeArchived = info.archivedCount > 0;
      // 回收站默认不导入——多数人换机不想要已经删掉的花
      var includeDeleted = false;

      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, setDialogState) => AlertDialog(
            title: const Text('导入这份备份？'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('导出时间：${info.exportedAt.replaceFirst('T', ' ')}'),
                  const SizedBox(height: 4),
                  Text(
                    '记录 ${info.logCount} 条 · 照片 ${info.photoCount} 张',
                    style: const TextStyle(fontSize: 12, color: Colors.black45),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    '选择要导入哪几类：',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                  ),
                  if (info.activeCount > 0)
                    _pickRow(
                      label: '在养的花',
                      count: info.activeCount,
                      value: includeActive,
                      onChanged: (v) =>
                          setDialogState(() => includeActive = v ?? false),
                    ),
                  if (info.archivedCount > 0)
                    _pickRow(
                      label: '已归档',
                      count: info.archivedCount,
                      value: includeArchived,
                      onChanged: (v) =>
                          setDialogState(() => includeArchived = v ?? false),
                    ),
                  if (info.deletedCount > 0)
                    _pickRow(
                      label: '回收站（已删除）',
                      count: info.deletedCount,
                      value: includeDeleted,
                      onChanged: (v) =>
                          setDialogState(() => includeDeleted = v ?? false),
                    ),
                  if (info.activeCount == 0 &&
                      info.archivedCount == 0 &&
                      info.deletedCount == 0)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 8),
                      child: Text(
                        '这份备份里没有花株',
                        style: TextStyle(fontSize: 12, color: Colors.black45),
                      ),
                    ),
                  const SizedBox(height: 12),
                  const Text(
                    '导入会用备份内容替换本机现有数据，当前的花株、记录、照片都会被清空，无法撤销。',
                    style: TextStyle(fontSize: 12, color: Color(0xFFC62828)),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('取消'),
              ),
              FilledButton(
                onPressed: () {
                  final any =
                      (includeActive && info.activeCount > 0) ||
                      (includeArchived && info.archivedCount > 0) ||
                      (includeDeleted && info.deletedCount > 0);
                  if (!any) {
                    _toast('至少选一类');
                    return;
                  }
                  Navigator.pop(ctx, true);
                },
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFFC62828),
                ),
                child: const Text('覆盖导入'),
              ),
            ],
          ),
        ),
      );
      if (ok != true) return;

      if (!mounted) return;
      setState(() => _busy = true);
      await BackupService.instance.restore(
        info,
        includeActive: includeActive,
        includeArchived: includeArchived,
        includeDeleted: includeDeleted,
      );
      await ReminderService.instance.reschedule();
      await _load();
      if (!mounted) return;
      setState(() => _busy = false);
      _toast('导入完成');
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      _toast('导入失败：$e');
    }
  }

  /// 导入对话框里的一行勾选
  Widget _pickRow({
    required String label,
    required int count,
    required bool value,
    required ValueChanged<bool?> onChanged,
  }) {
    return CheckboxListTile(
      value: value,
      onChanged: onChanged,
      dense: true,
      contentPadding: EdgeInsets.zero,
      controlAffinity: ListTileControlAffinity.leading,
      title: Text('$label  $count 盆', style: const TextStyle(fontSize: 13)),
    );
  }

  void _showResult(String title, String path) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('文件已保存到：', style: TextStyle(fontSize: 12)),
            const SizedBox(height: 6),
            SelectableText(
              path,
              style: const TextStyle(fontSize: 11, color: Colors.black54),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('好'),
          ),
        ],
      ),
    );
  }

  void _toast(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF7FAF8),
      appBar: AppBar(
        title: const Text('统计与备份'),
        backgroundColor: _green,
        foregroundColor: Colors.white,
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
              children: [
                _profileCard(),
                const SizedBox(height: 16),
                _overviewGrid(),
                const SizedBox(height: 16),
                _card(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        '最近 7 天打卡',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 14),
                      _trendChart(),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                _card(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        '各花株汇总',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 10),
                      if (_plantStats.isEmpty)
                        const Text(
                          '还没有花株',
                          style: TextStyle(fontSize: 12, color: Colors.black45),
                        )
                      else
                        for (var i = 0; i < _plantStats.length; i++) ...[
                          if (i > 0) const Divider(height: 18),
                          _plantRow(_plantStats[i]),
                        ],
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                _card(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        '备份',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 4),
                      const Text(
                        '导出成一个 zip，含全部数据、记录和照片，换手机时导回来即可。',
                        style: TextStyle(fontSize: 12, color: Colors.black45),
                      ),
                      const SizedBox(height: 14),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton.icon(
                          onPressed: _busy ? null : _export,
                          icon: const Icon(Icons.upload_file, size: 18),
                          label: Text(_busy ? '处理中…' : '导出备份'),
                          style: FilledButton.styleFrom(
                            backgroundColor: _green,
                            padding: const EdgeInsets.symmetric(vertical: 13),
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      SizedBox(
                        width: double.infinity,
                        child: OutlinedButton.icon(
                          onPressed: _busy ? null : _import,
                          icon: const Icon(Icons.download_outlined, size: 18),
                          label: const Text('从备份导入'),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: _green,
                            padding: const EdgeInsets.symmetric(vertical: 13),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
    );
  }

  /// 用户资料卡片：点头像区改名字
  Widget _profileCard() {
    final me = _me;
    final name = me?.displayName ?? '未设置名字';
    return _card(
      child: InkWell(
        onTap: me == null ? null : () => _editProfile(me),
        borderRadius: BorderRadius.circular(8),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: _green.withValues(alpha: 0.1),
                shape: BoxShape.circle,
              ),
              alignment: Alignment.center,
              child: Text(
                name.characters.first,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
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
                    name,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    me == null || me.nameEn.trim().isEmpty
                        ? '点这里改名字'
                        : me.nameEn,
                    style: const TextStyle(fontSize: 11, color: Colors.black45),
                  ),
                ],
              ),
            ),
            const Icon(Icons.edit_outlined, size: 18, color: Colors.black26),
          ],
        ),
      ),
    );
  }

  /// 改用户资料
  Future<void> _editProfile(AppUser me) async {
    final cnCtrl = TextEditingController(text: me.nameCn);
    final enCtrl = TextEditingController(text: me.nameEn);

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('编辑我的资料'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: cnCtrl,
              decoration: const InputDecoration(
                labelText: '中文名',
                hintText: '程彪',
                isDense: true,
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: enCtrl,
              decoration: const InputDecoration(
                labelText: '英文名（可选）',
                hintText: 'ChengBiao',
                isDense: true,
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(backgroundColor: _green),
            child: const Text('保存'),
          ),
        ],
      ),
    );

    if (ok == true) {
      await UserRepo.instance.update(nameCn: cnCtrl.text, nameEn: enCtrl.text);
      await _load();
      if (!mounted) return;
      _toast('资料已更新');
    }
    cnCtrl.dispose();
    enCtrl.dispose();
  }

  Widget _overviewGrid() {
    final o = _overview!;
    return Row(
      children: [
        Expanded(child: _statBox('花株', '${o.plantCount}', '盆')),
        const SizedBox(width: 10),
        Expanded(child: _statBox('养护记录', '${o.logCount}', '次')),
        const SizedBox(width: 10),
        Expanded(child: _statBox('照片', '${o.photoCount}', '张')),
        const SizedBox(width: 10),
        Expanded(child: _statBox('打卡天数', '${o.activeDays}', '天')),
      ],
    );
  }

  Widget _statBox(String label, String value, String unit) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE3EAE5)),
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                value,
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                  color: _green,
                ),
              ),
              const SizedBox(width: 2),
              Text(
                unit,
                style: const TextStyle(fontSize: 10, color: Colors.black38),
              ),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: const TextStyle(fontSize: 11, color: Colors.black45),
          ),
        ],
      ),
    );
  }

  Widget _trendChart() {
    final maxCount = _trend.fold<int>(1, (m, e) => e.count > m ? e.count : m);
    const barArea = 90.0;
    const labels = ['一', '二', '三', '四', '五', '六', '日'];

    return SizedBox(
      // 数字 + 柱子 + 星期标签，留够高度避免溢出
      height: barArea + 48,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (final d in _trend)
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  Text(
                    d.count == 0 ? '' : '${d.count}',
                    style: const TextStyle(fontSize: 10, color: Colors.black45),
                  ),
                  const SizedBox(height: 2),
                  Container(
                    height: d.count == 0
                        ? 3
                        : (barArea * d.count / maxCount).clamp(6, barArea),
                    margin: const EdgeInsets.symmetric(horizontal: 5),
                    decoration: BoxDecoration(
                      color: d.count == 0
                          ? const Color(0xFFE8EDE9)
                          : _green.withValues(alpha: 0.75),
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    labels[d.day.weekday - 1],
                    style: const TextStyle(fontSize: 10, color: Colors.black45),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _plantRow(PlantStats s) {
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                s.plantName,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                '本月 ${s.monthLogs} 次 · 累计 ${s.totalLogs} 次',
                style: const TextStyle(fontSize: 11, color: Colors.black45),
              ),
            ],
          ),
        ),
        if (s.overdueCount > 0)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
            decoration: BoxDecoration(
              color: const Color(0xFFC62828).withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              '${s.overdueCount} 项逾期',
              style: const TextStyle(
                fontSize: 10,
                color: Color(0xFFC62828),
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
      ],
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
}
