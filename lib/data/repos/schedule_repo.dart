import '../../core/id_generator.dart';
import '../../core/time_utils.dart';
import '../db/app_database.dart';
import '../db/schema.dart';
import '../models/care_schedule.dart';

/// 周期规则仓储。
class ScheduleRepo {
  ScheduleRepo._();

  static final instance = ScheduleRepo._();

  Future<List<CareSchedule>> byPlant(String plantId) async {
    final db = await AppDatabase.open();
    final rows = await db.query(
      'care_schedule',
      where: "plant_id = ? AND deleted_flag = 'N'",
      whereArgs: [plantId],
      orderBy: 'sort_order ASC, created_at ASC',
    );
    return rows.map(CareSchedule.fromMap).toList();
  }

  /// 保存详情页拖动后的类型顺序。
  Future<void> reorder(List<String> orderedIds) async {
    final db = await AppDatabase.open();
    await db.transaction((txn) async {
      for (var i = 0; i < orderedIds.length; i++) {
        await txn.update(
          'care_schedule',
          {'sort_order': i},
          where: 'id = ?',
          whereArgs: [orderedIds[i]],
        );
      }
    });
  }

  /// 某盆花里最紧急的一条规则（按下一次到期时间排序）。
  Future<CareSchedule?> mostUrgent(String plantId) async {
    final list = await byPlant(plantId);
    if (list.isEmpty) return null;
    list.sort((a, b) => a.nextDueAt.compareTo(b.nextDueAt));
    return list.first;
  }

  /// 新增一条养护项。首次到期设为现在，立即可在首页看到。
  Future<CareSchedule> create({
    required String plantId,
    required String taskType,
    required int intervalDays,
  }) async {
    final db = await AppDatabase.open();
    final now = TimeUtils.nowIso();

    // 排在同类最后
    final maxRows = await db.rawQuery(
      "SELECT MAX(sort_order) AS m FROM care_schedule "
      "WHERE plant_id = ? AND deleted_flag = 'N'",
      [plantId],
    );
    final maxOrder = (maxRows.first['m'] as int?) ?? -1;

    final schedule = CareSchedule(
      id: IdGenerator.next(),
      familyId: Schema.localFamilyId,
      plantId: plantId,
      taskType: taskType,
      intervalDays: intervalDays,
      firstDueAt: now,
      sortOrder: maxOrder + 1,
      createdAt: now,
      updatedAt: now,
    );
    await db.insert('care_schedule', schedule.toMap());
    return schedule;
  }

  /// 修改间隔。只影响未来，不改历史记录。
  Future<void> updateInterval(String scheduleId, int days) async {
    if (days < 1 || days > 365) {
      throw ArgumentError('间隔需在 1 到 365 天之间');
    }
    final db = await AppDatabase.open();
    await db.rawUpdate(
      'UPDATE care_schedule SET interval_days = ?, version = version + 1, '
      'updated_at = ? WHERE id = ?',
      [days, TimeUtils.nowIso(), scheduleId],
    );
  }

  Future<void> setEnabled(String scheduleId, bool enabled) async {
    final db = await AppDatabase.open();
    await db.rawUpdate(
      'UPDATE care_schedule SET enabled = ?, version = version + 1, '
      'updated_at = ? WHERE id = ?',
      [enabled ? 1 : 0, TimeUtils.nowIso(), scheduleId],
    );
  }

  /// 手动设置"上次完成时间"。用于补录或纠正错误日期。
  ///
  /// 传 null 表示清空（回到"从未打卡"，下次到期取首次到期时间）。
  Future<void> updateLastDoneAt(String scheduleId, DateTime? at) async {
    final db = await AppDatabase.open();
    await db.rawUpdate(
      'UPDATE care_schedule SET last_done_at = ?, version = version + 1, '
      'updated_at = ? WHERE id = ?',
      [at == null ? null : TimeUtils.iso(at), TimeUtils.nowIso(), scheduleId],
    );
  }

  /// 硬删除一条养护项。历史记录保留，不做级联删除。
  Future<void> delete(String scheduleId) async {
    final db = await AppDatabase.open();
    await db.delete('care_schedule', where: 'id = ?', whereArgs: [scheduleId]);
  }
}
