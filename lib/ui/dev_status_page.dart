import 'package:material_ui/material_ui.dart';

import '../core/id_generator.dart';
import '../data/db/app_database.dart';
import '../data/db/schema.dart';

/// 批次 0 的临时页面：验证建表、初始数据、编号生成是否正常。
///
/// 批次 1 起会被真正的首页替换，这里保留到开发期结束，便于随时自查。
class DevStatusPage extends StatefulWidget {
  final Object? initError;

  const DevStatusPage({super.key, this.initError});

  @override
  State<DevStatusPage> createState() => _DevStatusPageState();
}

class _DevStatusPageState extends State<DevStatusPage> {
  static const _green = Color(0xFF2E7D5B);

  bool _loading = true;
  String? _loadError;
  Map<String, int> _counts = {};
  Map<String, Object?>? _user;
  final List<String> _testIds = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (widget.initError != null) {
      setState(() => _loading = false);
      return;
    }
    try {
      final db = await AppDatabase.open();

      final counts = <String, int>{};
      for (final t in Schema.businessTables) {
        counts[t] = await AppDatabase.countOf(db, t);
      }

      final users = await db.query('app_user', limit: 1);

      if (!mounted) return;
      setState(() {
        _counts = counts;
        _user = users.isEmpty ? null : users.first;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadError = e.toString();
        _loading = false;
      });
    }
  }

  void _genId() {
    setState(() {
      _testIds.insert(0, IdGenerator.next());
      if (_testIds.length > 5) _testIds.removeLast();
    });
  }

  @override
  Widget build(BuildContext context) {
    final initError = widget.initError;

    return Scaffold(
      appBar: AppBar(
        title: const Text('开发状态'),
        backgroundColor: _green,
        foregroundColor: Colors.white,
      ),
      body: initError != null
          ? _errorView('数据库初始化失败', initError.toString())
          : _loading
          ? const Center(child: CircularProgressIndicator())
          : _loadError != null
          ? _errorView('读取数据失败', _loadError!)
          : _content(context),
    );
  }

  Widget _errorView(String title, String detail) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.error_outline, color: Colors.red, size: 28),
              const SizedBox(width: 8),
              Text(
                title,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFFFDECEA),
              borderRadius: BorderRadius.circular(8),
            ),
            child: SelectableText(detail, style: const TextStyle(fontSize: 12)),
          ),
        ],
      ),
    );
  }

  Widget _content(BuildContext context) {
    final u = _user;
    final total = _counts.values.fold<int>(0, (a, b) => a + b);

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _sectionTitle('数据库'),
        _card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _kv('状态', '已连接'),
              _kv('路径', AppDatabase.dbPath),
              _kv('表数量', '${Schema.businessTables.length} 张业务表'),
              _kv('总记录数', '$total'),
            ],
          ),
        ),

        _sectionTitle('本地用户（app_user）'),
        _card(
          child: u == null
              ? const Text('没有找到用户记录')
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _kv('id', '${u['id']}'),
                    _kv('name_en', '${u['name_en']}'),
                    _kv('name_cn', '${u['name_cn']}'),
                    _kv('deleted_flag', '${u['deleted_flag']}'),
                  ],
                ),
        ),

        _sectionTitle('表记录数'),
        _card(
          child: Column(
            children: [
              for (final t in Schema.businessTables)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          t,
                          style: const TextStyle(fontFamily: 'monospace'),
                        ),
                      ),
                      Text('${_counts[t] ?? 0}'),
                    ],
                  ),
                ),
            ],
          ),
        ),

        _sectionTitle('编号生成器'),
        _card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                '点击生成一个 17 位时间戳编号',
                style: TextStyle(color: Colors.black54),
              ),
              const SizedBox(height: 10),
              FilledButton.icon(
                onPressed: _genId,
                icon: const Icon(Icons.add),
                label: const Text('生成编号'),
                style: FilledButton.styleFrom(backgroundColor: _green),
              ),
              if (_testIds.isNotEmpty) ...[
                const SizedBox(height: 12),
                for (final id in _testIds)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            id,
                            style: const TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 15,
                            ),
                          ),
                        ),
                        Text(
                          _describeTime(id),
                          style: const TextStyle(
                            fontSize: 12,
                            color: Colors.black45,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ],
          ),
        ),

        const SizedBox(height: 32),
        const Center(
          child: Text(
            '批次 0 · 数据层',
            style: TextStyle(color: Colors.black38, fontSize: 12),
          ),
        ),
        const SizedBox(height: 16),
      ],
    );
  }

  String _describeTime(String id) {
    final t = IdGenerator.parseTime(id);
    if (t == null) return '';
    String p2(int n) => n.toString().padLeft(2, '0');
    return '${t.year}-${p2(t.month)}-${p2(t.day)} ${p2(t.hour)}:${p2(t.minute)}';
  }

  Widget _sectionTitle(String text) {
    return Padding(
      padding: const EdgeInsets.only(top: 18, bottom: 8),
      child: Text(
        text,
        style: const TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.bold,
          color: _green,
          letterSpacing: 0.5,
        ),
      ),
    );
  }

  Widget _card({required Widget child}) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFFE0E6E2)),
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
            width: 90,
            child: Text(k, style: const TextStyle(color: Colors.black54)),
          ),
          Expanded(
            child: SelectableText(v, style: const TextStyle(fontSize: 13)),
          ),
        ],
      ),
    );
  }
}
