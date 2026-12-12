import '../db/app_database.dart';
import '../models/photo.dart';

/// 照片元数据仓储。文件本身的读写由 PhotoService 负责。
class PhotoRepo {
  PhotoRepo._();

  static final instance = PhotoRepo._();

  Future<void> insert(Photo photo) async {
    final db = await AppDatabase.open();
    await db.insert('photo', photo.toMap());
  }

  Future<Photo?> findById(String id) async {
    final db = await AppDatabase.open();
    final rows = await db.query(
      'photo',
      where: "id = ? AND deleted_flag = 'N'",
      whereArgs: [id],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return Photo.fromMap(rows.first);
  }

  /// 某条养护记录的照片（一条记录目前最多一张）。
  Future<Photo?> byLog(String logId) async {
    final db = await AppDatabase.open();
    final rows = await db.query(
      'photo',
      where: "log_id = ? AND deleted_flag = 'N'",
      whereArgs: [logId],
      orderBy: 'taken_at DESC',
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return Photo.fromMap(rows.first);
  }

  /// 生长记录产生的照片，按打卡完成时间倒序。
  ///
  /// 只取挂在 care_log 上、且那条记录是 growth 类型的照片——封面或其它
  /// 用途的图不会混进来。
  Future<List<Photo>> byGrowthLogs(String plantId, {int limit = 500}) async {
    final db = await AppDatabase.open();
    final rows = await db.rawQuery(
      "SELECT p.*, l.done_at AS log_done_at FROM photo p "
      "JOIN care_log l ON l.id = p.log_id "
      "WHERE p.plant_id = ? AND p.deleted_flag = 'N' "
      "AND l.task_type = 'growth' AND l.deleted_flag = 'N' "
      "ORDER BY l.done_at DESC, p.created_at DESC "
      "LIMIT ?",
      [plantId, limit],
    );
    return rows.map(Photo.fromMap).toList();
  }

  Future<List<Photo>> byPlant(String plantId, {int limit = 100}) async {
    final db = await AppDatabase.open();
    final rows = await db.query(
      'photo',
      where: "plant_id = ? AND deleted_flag = 'N'",
      whereArgs: [plantId],
      orderBy: 'taken_at DESC',
      limit: limit,
    );
    return rows.map(Photo.fromMap).toList();
  }

  /// 打卡后把先前拍的照片挂到这条记录上。
  Future<void> attachToLog(String photoId, String logId) async {
    final db = await AppDatabase.open();
    await db.update(
      'photo',
      {'log_id': logId},
      where: 'id = ?',
      whereArgs: [photoId],
    );
  }

  /// 统计某盆花的照片数。
  Future<int> countByPlant(String plantId) async {
    final db = await AppDatabase.open();
    final rows = await db.rawQuery(
      "SELECT COUNT(*) AS c FROM photo "
      "WHERE plant_id = ? AND deleted_flag = 'N'",
      [plantId],
    );
    return (rows.first['c'] as int?) ?? 0;
  }

  /// 硬删除元数据。文件删除请配合 PhotoService.deleteFiles。
  Future<void> hardDelete(String photoId) async {
    final db = await AppDatabase.open();
    await db.delete('photo', where: 'id = ?', whereArgs: [photoId]);
  }
}
