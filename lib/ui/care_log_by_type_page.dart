import 'package:material_ui/material_ui.dart';

import '../core/time_utils.dart';
import '../data/models/care_log.dart';
import '../data/models/care_schedule.dart';
import '../data/repos/log_repo.dart';
import 'care_log_detail_page.dart';

/// 某一类养护的全部记录，按时间倒序。
///
/// 长按任意一条进入多选，可批量删除。
class CareLogByTypePage extends StatefulWidget {
  final String plantId;
  final String plantName;
  final String taskType;

  const CareLogByTypePage({
    super.key,
    required this.plantId,
    required this.plantName,
    required this.taskType,
  });

  @override
  State<CareLogByTypePage> createState() => _CareLogByTypePageState();
}

class _CareLogByTypePageState extends State<CareLogByTypePage> {
  static const _green = Color(0xFF2E7D5B);

  List<CareLog> _logs = [];
  bool _loading = true;
  bool _changed = false;

  bool _selectionMode = false;
  final Set<String> _selected = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final list = await LogRepo.instance.byType(widget.plantId, widget.taskType);
    if (!mounted) return;
    setState(() {
      _logs = list;
      _loading = false;
    });
  }

  Future<void> _openDetail(CareLog l) async {
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) =>
            CareLogDetailPage(logId: l.id, plantName: widget.plantName),
      ),
    );
    if (changed == true) {
      _changed = true;
      await _load();
    }
  }

  void _enterSelection(String id) {
    setState(() {
      _selectionMode = true;
      _selected.add(id);
    });
  }

  void _exitSelection() {
    setState(() {
      _selectionMode = false;
      _selected.clear();
    });
  }

  void _toggle(String id) {
    setState(() {
      if (_selected.contains(id)) {
        _selected.remove(id);
      } else {
        _selected.add(id);
      }
    });
  }

  Future<void> _deleteSelected() async {
    final n = _selected.length;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('删除选中的 $n 条记录？'),
        content: const Text('删除后不会回退下次到期时间。'),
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

    await LogRepo.instance.hardDeleteMany(_selected.toList());
    final removed = _selected.length;
    _exitSelection();
    _changed = true;
    await _load();
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text('已删除 $removed 条记录')));
  }

  String _dateLabel(DateTime? t) {
    if (t == null) return '未知日期';
    final diff = TimeUtils.daysBetween(t, DateTime.now());
    if (diff == 0) return '今天';
    if (diff == 1) return '昨天';
    if (diff == 2) return '前天';
    return TimeUtils.date(t);
  }

  @override
  Widget build(BuildContext context) {
    final label = TaskTypes.labelOf(widget.taskType);

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        // 多选状态下返回键先退出选择
        if (_selectionMode) {
          _exitSelection();
        } else {
          Navigator.of(context).pop(_changed);
        }
      },
      child: Scaffold(
        backgroundColor: const Color(0xFFF7FAF8),
        appBar: AppBar(
          title: Text(
            _selectionMode
                ? '已选 ${_selected.length} 条'
                : '${widget.plantName} · $label',
          ),
          backgroundColor: _green,
          foregroundColor: Colors.white,
          leading: _selectionMode
              ? IconButton(
                  onPressed: _exitSelection,
                  icon: const Icon(Icons.close),
                  tooltip: '取消选择',
                )
              : null,
          actions: [
            if (_selectionMode) ...[
              TextButton(
                onPressed: _toggleAll,
                child: Text(
                  _isAllSelected ? '全不选' : '全选',
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              TextButton(
                onPressed: _selected.isEmpty ? null : _deleteSelected,
                child: Text(
                  '删除',
                  style: TextStyle(
                    color: _selected.isEmpty ? Colors.white54 : Colors.white,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ],
        ),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : _logs.isEmpty
            ? _emptyView()
            : _listView(),
      ),
    );
  }

  Widget _emptyView() {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.history, size: 64, color: _green.withValues(alpha: 0.3)),
          const SizedBox(height: 12),
          const Text(
            '还没有记录',
            style: TextStyle(fontSize: 16, color: Colors.black54),
          ),
        ],
      ),
    );
  }

  Widget _listView() {
    // 先按日期分组，标题才能按整组全选/取消
    final groups = <String, List<CareLog>>{};
    final labels = <String, String>{};
    for (final l in _logs) {
      final t = TimeUtils.parse(l.doneAt);
      final key = t == null ? '' : TimeUtils.date(t);
      groups.putIfAbsent(key, () => []).add(l);
      labels[key] = _dateLabel(t);
    }

    final children = <Widget>[];
    for (final entry in groups.entries) {
      final ids = entry.value.map((e) => e.id).toList();
      children.add(_dateHeader(labels[entry.key] ?? entry.key, ids));
      for (final l in entry.value) {
        children.add(_logCard(l));
      }
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 120),
      children: children,
    );
  }

  /// 日期分组标题。多选模式下点一下就能整组选中/取消。
  Widget _dateHeader(String label, List<String> ids) {
    final selectedCount = ids.where(_selected.contains).length;
    final allSelected = selectedCount == ids.length;

    return GestureDetector(
      onTap: _selectionMode ? () => _toggleGroup(ids) : null,
      behavior: HitTestBehavior.opaque,
      child: Padding(
        padding: const EdgeInsets.only(top: 18, bottom: 8, left: 4, right: 4),
        child: Row(
          children: [
            Text(
              label,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: Colors.black45,
              ),
            ),
            if (_selectionMode) ...[
              const SizedBox(width: 10),
              Icon(
                allSelected ? Icons.check_circle : Icons.radio_button_unchecked,
                size: 15,
                color: allSelected ? _green : Colors.black26,
              ),
              const SizedBox(width: 4),
              Text(
                '$selectedCount/${ids.length}',
                style: TextStyle(
                  fontSize: 11,
                  color: allSelected ? _green : Colors.black38,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  bool get _isAllSelected =>
      _logs.isNotEmpty && _selected.length == _logs.length;

  /// 跨日期全选 / 取消全选
  void _toggleAll() {
    setState(() {
      if (_isAllSelected) {
        // 只清空选择，仍停在多选模式，要退出点左上角 ×
        _selected.clear();
      } else {
        _selected.addAll(_logs.map((e) => e.id));
      }
    });
  }

  void _toggleGroup(List<String> ids) {
    setState(() {
      final allSelected = ids.every(_selected.contains);
      if (allSelected) {
        _selected.removeAll(ids);
      } else {
        _selected.addAll(ids);
      }
    });
  }

  Widget _logCard(CareLog l) {
    final t = TimeUtils.parse(l.doneAt);
    final timeText = t == null
        ? ''
        : '${t.hour.toString().padLeft(2, '0')}:'
              '${t.minute.toString().padLeft(2, '0')}';
    final selected = _selected.contains(l.id);

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => _selectionMode ? _toggle(l.id) : _openDetail(l),
          onLongPress: _selectionMode ? null : () => _enterSelection(l.id),
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: selected ? _green : const Color(0xFFE3EAE5),
                width: selected ? 1.5 : 1,
              ),
              color: selected ? _green.withValues(alpha: 0.04) : null,
            ),
            child: Row(
              children: [
                if (_selectionMode) ...[
                  Icon(
                    selected
                        ? Icons.check_circle
                        : Icons.radio_button_unchecked,
                    size: 20,
                    color: selected ? _green : Colors.black26,
                  ),
                  const SizedBox(width: 10),
                ],
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: _green.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(9),
                  ),
                  alignment: Alignment.center,
                  child: Icon(_iconOf(l.taskType), size: 18, color: _green),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text(
                            TaskTypes.labelOf(l.taskType),
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          if (l.amountLabel != null) ...[
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 1,
                              ),
                              decoration: BoxDecoration(
                                color: _green.withValues(alpha: 0.08),
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Text(
                                l.amountLabel!,
                                style: const TextStyle(
                                  fontSize: 10,
                                  color: _green,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                      if (l.note != null && l.note!.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          l.note!,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12,
                            color: Colors.black45,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  timeText,
                  style: const TextStyle(fontSize: 11, color: Colors.black38),
                ),
                const SizedBox(width: 2),
                const Icon(
                  Icons.chevron_right,
                  size: 14,
                  color: Colors.black26,
                ),
              ],
            ),
          ),
        ),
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
