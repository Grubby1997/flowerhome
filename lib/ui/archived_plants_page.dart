import 'package:material_ui/material_ui.dart';

import '../core/time_utils.dart';
import '../data/models/plant.dart';
import '../data/repos/plant_repo.dart';

/// 已归档的花株。
///
/// 归档用于"暂时不养但想留住记录"：不在花房列表出现，也不再提醒。
/// 这里可以随时恢复成正常状态。
class ArchivedPlantsPage extends StatefulWidget {
  const ArchivedPlantsPage({super.key});

  @override
  State<ArchivedPlantsPage> createState() => _ArchivedPlantsPageState();
}

class _ArchivedPlantsPageState extends State<ArchivedPlantsPage> {
  static const _green = Color(0xFF2E7D5B);

  List<Plant> _items = [];
  bool _loading = true;
  bool _changed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final list = await PlantRepo.instance.listArchived();
    if (!mounted) return;
    setState(() {
      _items = list;
      _loading = false;
    });
  }

  Future<void> _restore(Plant p) async {
    await PlantRepo.instance.restoreFromArchive(p.id);
    _changed = true;
    await _load();
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text('已恢复到花房：${p.name}')));
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) Navigator.of(context).pop(_changed);
      },
      child: Scaffold(
        backgroundColor: const Color(0xFFF7FAF8),
        appBar: AppBar(
          title: const Text('已归档'),
          backgroundColor: _green,
          foregroundColor: Colors.white,
        ),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : _items.isEmpty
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
          Icon(
            Icons.archive_outlined,
            size: 64,
            color: _green.withValues(alpha: 0.3),
          ),
          const SizedBox(height: 12),
          const Text(
            '还没有归档的花',
            style: TextStyle(fontSize: 16, color: Colors.black54),
          ),
          const SizedBox(height: 6),
          const Text(
            '在花株详情的菜单里可以归档',
            style: TextStyle(fontSize: 12, color: Colors.black38),
          ),
        ],
      ),
    );
  }

  Widget _listView() {
    return Column(
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          color: _green.withValues(alpha: 0.08),
          child: Text(
            '${_items.length} 盆已归档。归档的花不出现在花房、不再提醒，记录全部保留。',
            style: const TextStyle(fontSize: 12, color: _green),
          ),
        ),
        Expanded(
          child: ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: _items.length,
            separatorBuilder: (_, _) => const SizedBox(height: 10),
            itemBuilder: (context, index) => _card(_items[index]),
          ),
        ),
      ],
    );
  }

  Widget _card(Plant p) {
    final archivedAt = TimeUtils.parse(p.updatedAt);

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE3EAE5)),
      ),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: _green.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(10),
            ),
            alignment: Alignment.center,
            child: Text(
              p.name.isEmpty ? '?' : p.name.substring(0, 1),
              style: const TextStyle(
                fontSize: 18,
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
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  '${p.mediumLabel} · '
                  '${archivedAt == null ? '' : '${TimeUtils.date(archivedAt)} 归档'}',
                  style: const TextStyle(fontSize: 11, color: Colors.black45),
                ),
              ],
            ),
          ),
          FilledButton(
            onPressed: () => _restore(p),
            style: FilledButton.styleFrom(
              backgroundColor: _green,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              minimumSize: Size.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            child: const Text('恢复', style: TextStyle(fontSize: 12)),
          ),
        ],
      ),
    );
  }
}
