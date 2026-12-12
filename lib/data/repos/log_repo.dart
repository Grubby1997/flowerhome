import '../../core/id_generator.dart';
import '../../core/time_utils.dart';
import '../db/app_database.dart';
import '../db/schema.dart';
import '../models/care_log.dart';
import '../models/care_schedule.dart';
import '../models/photo.dart';
import '../services/photo_service.dart';

/// 养护记录仓储，同时负责"打卡"这个动作。
class LogRepo {
  LogRepo._();

  static final instance = LogRepo._();

  /// 打卡：写一条记录，并把规则的"上次完成时间"推到现在。
  ///
  /// 两件事必须在同一个事务里，否则会出现"记了账但下次到期时间没变"
  /// 或者反过来，导致周期算错。
  Future<CareLog> checkIn({
    required CareSchedule schedule,
    String? note,
    double? amountValue,
    String? amountUnit,
    String? dilution,
    DateTime? doneAt,
    bool isBackfill = false,
  }) async {
    final db = await AppDatabase.open();
    final now = TimeUtils.iso(doneAt ?? DateTime.now());
    final createdAt = TimeUtils.nowIso();

    final log = CareLog(
      id: IdGenerator.next(),
      familyId: Schema.localFamilyId,
      plantId: schedule.plantId,
      taskType: schedule.taskType,
      doneAt: now,
      memberId: Schema.localUserId,
      amountValue: amountValue,
      amountUnit: amountValue == null ? null : (amountUnit ?? ''),
      dilution: dilution,
      note: note,
      isBackfill: isBackfill,
      createdAt: createdAt,
      clientOpId: 'op_${IdGenerator.next()}',
    );

    await db.transaction((txn) async {
      await txn.insert('care_log', log.toMap());

      // 用 max(上次完成, 本次打卡) 兜底，避免补录旧时间把周期往回倒
      final rows = await txn.query(
        'care_schedule',
        columns: ['last_done_at'],
        where: 'id = ?',
        whereArgs: [schedule.id],
        limit: 1,
      );
      final prev = rows.isEmpty ? null : rows.first['last_done_at'] as String?;
      final prevTime = DateTime.tryParse(prev ?? '');
      final thisTime = DateTime.tryParse(now)!;
      final useTime = (prevTime != null && prevTime.isAfter(thisTime))
          ? prev!
          : now;

      await txn.rawUpdate(
        'UPDATE care_schedule SET last_done_at = ?, version = version + 1, '
        'updated_at = ? WHERE id = ?',
        [useTime, createdAt, schedule.id],
      );
    });

    return log;
  }

  /// 把照片挂到某条记录上（双向关联：photo.log_id 与 care_log.photo_id）。
  Future<void> setPhotoId(String logId, String? photoId) async {
    final db = await AppDatabase.open();
    await db.update(
      'care_log',
      {'photo_id': photoId},
      where: 'id = ?',
      whereArgs: [logId],
    );
  }

  Future<CareLog?> findById(String id) async {
    final db = await AppDatabase.open();
    final rows = await db.query(
      'care_log',
      where: "id = ? AND deleted_flag = 'N'",
      whereArgs: [id],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return CareLog.fromMap(rows.first);
  }

  /// 修改一条记录的备注与用量。不改时间，避免下次到期时间被意外带偏。
  Future<void> updateDetail(
    String id, {
    String? note,
    double? amountValue,
    String? amountUnit,
  }) async {
    final db = await AppDatabase.open();
    await db.update(
      'care_log',
      {
        'note': note,
        'amount_value': amountValue,
        'amount_unit': amountValue == null ? null : (amountUnit ?? ''),
      },
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<List<CareLog>> byPlant(String plantId, {int limit = 100}) async {
    final db = await AppDatabase.open();
    final rows = await db.query(
      'care_log',
      where: "plant_id = ? AND deleted_flag = 'N'",
      whereArgs: [plantId],
      orderBy: 'done_at DESC',
      limit: limit,
    );
    return rows.map(CareLog.fromMap).toList();
  }

  /// 某盆花某个养护类型的全部记录（时间倒序）。
  Future<List<CareLog>> byType(
    String plantId,
    String taskType, {
    int limit = 200,
  }) async {
    final db = await AppDatabase.open();
    final rows = await db.query(
      'care_log',
      where: "plant_id = ? AND task_type = ? AND deleted_flag = 'N'",
      whereArgs: [plantId, taskType],
      orderBy: 'done_at DESC',
      limit: limit,
    );
    return rows.map(CareLog.fromMap).toList();
  }

  /// 某个养护项的记录，用于在周期卡片上显示"上次什么时候做的"。
  Future<CareLog?> lastOfSchedule({
    required String plantId,
    required String taskType,
  }) async {
    final db = await AppDatabase.open();
    final rows = await db.query(
      'care_log',
      where: "plant_id = ? AND task_type = ? AND deleted_flag = 'N'",
      whereArgs: [plantId, taskType],
      orderBy: 'done_at DESC',
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return CareLog.fromMap(rows.first);
  }

  /// 全部记录，用于"最近动态"。
  Future<List<CareLog>> recent({int limit = 20}) async {
    final db = await AppDatabase.open();
    final rows = await db.query(
      'care_log',
      where: "family_id = ? AND deleted_flag = 'N'",
      whereArgs: [Schema.localFamilyId],
      orderBy: 'done_at DESC',
      limit: limit,
    );
    return rows.map(CareLog.fromMap).toList();
  }

  Future<int> countByPlant(String plantId) async {
    final db = await AppDatabase.open();
    final rows = await db.rawQuery(
      "SELECT COUNT(*) AS c FROM care_log "
      "WHERE plant_id = ? AND deleted_flag = 'N'",
      [plantId],
    );
    return (rows.first['c'] as int?) ?? 0;
  }

  /// 批量硬删除，直接移除记录行，并清理这些记录关联的照片文件。
  ///
  /// 记录是流水数据，删错了重新录一次比做回收站更快；而且记录本身
  /// 不驱动周期（last_done_at 独立存在），硬删没有副作用。
  Future<int> hardDeleteMany(List<String> ids) async {
    if (ids.isEmpty) return 0;
    final db = await AppDatabase.open();
    final placeholders = List.filled(ids.length, '?').join(',');

    // 先删磁盘文件，再删数据库行；文件删失败也继续，避免数据不一致卡住
    final photos = await db.query(
      'photo',
      where: 'log_id IN ($placeholders)',
      whereArgs: ids,
    );
    for (final row in photos) {
      try {
        await PhotoService.instance.deleteFiles(Photo.fromMap(row));
      } catch (_) {
        // 忽略：文件可能已被手动清掉
      }
    }

    return db.transaction((txn) async {
      await txn.delete(
        'photo',
        where: 'log_id IN ($placeholders)',
        whereArgs: ids,
      );
      return txn.delete(
        'care_log',
        where: 'id IN ($placeholders)',
        whereArgs: ids,
      );
    });
  }

  /// 硬删除单条记录，并清理它的照片文件。
  Future<void> hardDelete(String id) async {
    final db = await AppDatabase.open();
    final photos = await db.query(
      'photo',
      where: 'log_id = ?',
      whereArgs: [id],
    );
    for (final row in photos) {
      try {
        await PhotoService.instance.deleteFiles(Photo.fromMap(row));
      } catch (_) {
        // 忽略
      }
    }

    await db.transaction((txn) async {
      await txn.delete('photo', where: 'log_id = ?', whereArgs: [id]);
      await txn.delete('care_log', where: 'id = ?', whereArgs: [id]);
    });
  }
}
