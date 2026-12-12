import '../db/app_database.dart';
import '../models/species_template.dart';

/// 品种模板仓储。内置模板只读，供建档时搜索与套用。
class TemplateRepo {
  TemplateRepo._();

  static final instance = TemplateRepo._();

  Future<List<SpeciesTemplate>> all() async {
    final db = await AppDatabase.open();
    final rows = await db.query(
      'species_template',
      where: "deleted_flag = 'N'",
      orderBy: 'id ASC',
    );
    return rows.map(SpeciesTemplate.fromMap).toList();
  }

  Future<SpeciesTemplate?> findById(String id) async {
    final db = await AppDatabase.open();
    final rows = await db.query(
      'species_template',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return SpeciesTemplate.fromMap(rows.first);
  }

  /// 按名称或别名模糊搜索。
  Future<List<SpeciesTemplate>> search(String keyword) async {
    final k = keyword.trim();
    if (k.isEmpty) return all();
    final db = await AppDatabase.open();
    final rows = await db.query(
      'species_template',
      where: "deleted_flag = 'N' AND (name LIKE ? OR alias LIKE ?)",
      whereArgs: ['%$k%', '%$k%'],
      orderBy: 'id ASC',
    );
    return rows.map(SpeciesTemplate.fromMap).toList();
  }
}
