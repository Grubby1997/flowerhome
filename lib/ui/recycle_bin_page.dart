import 'package:material_ui/material_ui.dart';

import '../core/time_utils.dart';
import '../data/models/plant.dart';
import '../data/repos/plant_repo.dart';

/// 回收站：已软删除的花株，可恢复，也可彻底删除。
///
/// 记录不会被自动清理，永久保留，直到用户手动确认删除。
class RecycleBinPage extends StatefulWidget {
  const RecycleBinPage({super.key});

  @override
  State<RecycleBinPage> createState() => _RecycleBinPageState();
}

class _RecycleBinPageState extends State<RecycleBinPage> {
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
    final list = await PlantRepo.instance.listDeleted();
    if (!mounted) return;
    setState(() {
      _items = list;
      _loading = false;
    });
  }

  Future<void> _restore(Plant p) async {
    await PlantRepo.instance.restore(p.id);
    _changed = true;
    await _load();
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text('已恢复「${p.name}」')));
  }

  Future<void> _hardDelete(Plant p) async {
    final ok = await _confirm(
      title: '彻底删除「${p.name}」？',
      body: '这条记录和它的养护周期会被永久移除，无法恢复。',
      confirmLabel: '彻底删除',
    );
    if (ok != true) return;

    await PlantRepo.instance.hardDelete(p.id);
    _changed = true;
    await _load();
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('已彻底删除')));
  }

  Future<void> _clearAll() async {
    final ok = await _confirm(
      title: '清空回收站？',
      body: '将永久删除 ${_items.length} 条记录，无法恢复。',
      confirmLabel: '全部删除',
    );
    if (ok != true) return;

    final n = await PlantRepo.instance.purgeAllDeleted();
    _changed = true;
    await _load();
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text('已永久删除 $n 条记录')));
  }

  Future<bool?> _confirm({
    required String title,
    required String body,
    required String confirmLabel,
  }) {
    return showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(body),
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
            child: Text(confirmLabel),
          ),
        ],
      ),
    );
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
          title: const Text('回收站'),
          backgroundColor: _green,
          foregroundColor: Colors.white,
          actions: [
            if (_items.isNotEmpty)
              TextButton(
                onPressed: _clearAll,
                child: const Text('清空', style: TextStyle(color: Colors.white)),
              ),
          ],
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
            Icons.delete_outline,
            size: 64,
            color: _green.withValues(alpha: 0.3),
          ),
          const SizedBox(height: 12),
          const Text(
            '回收站是空的',
            style: TextStyle(fontSize: 16, color: Colors.black54),
          ),
          const SizedBox(height: 6),
          const Text(
            '删除的花株会保留在这里，直到你手动清除',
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
          color: const Color(0xFFFFF8E1),
          child: Text(
            '${_items.length} 盆已删除。记录不会自动清理，只有你点「彻底删除」才会真的消失。',
            style: const TextStyle(fontSize: 12, color: Color(0xFF8D6E00)),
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
    final deletedAt = TimeUtils.parse(p.updatedAt);

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE3EAE5)),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: Colors.grey.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                alignment: Alignment.center,
                child: Text(
                  p.name.isEmpty ? '?' : p.name.substring(0, 1),
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: Colors.black38,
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
                      deletedAt == null
                          ? '删除时间未知'
                          : '${TimeUtils.display(deletedAt)} 删除',
                      style: const TextStyle(
                        fontSize: 11,
                        color: Colors.black45,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              OutlinedButton(
                onPressed: () => _hardDelete(p),
                style: OutlinedButton.styleFrom(
                  foregroundColor: const Color(0xFFC62828),
                  side: const BorderSide(color: Color(0xFFC62828)),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 4,
                  ),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: const Text('彻底删除', style: TextStyle(fontSize: 12)),
              ),
              const SizedBox(width: 10),
              FilledButton(
                onPressed: () => _restore(p),
                style: FilledButton.styleFrom(
                  backgroundColor: _green,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 4,
                  ),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: const Text('恢复', style: TextStyle(fontSize: 12)),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
