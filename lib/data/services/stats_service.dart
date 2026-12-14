import '../db/app_database.dart';

/// 总体概览
class StatsOverview {
  final int plantCount;
  final int logCount;
  final int photoCount;
  final int activeDays;
  final int totalCareTypes;

  const StatsOverview({
    required this.plantCount,
    required this.logCount,
    required this.photoCount,
    required this.activeDays,
    required this.totalCareTypes,
  });
}

/// 某一天打了多少次卡
class DayCount {
  final DateTime day;
  final int count;

  const DayCount(this.day, this.count);
}

/// 某盆花的统计
class PlantStats {
  final String plantId;
  final String plantName;
  final int totalLogs;
  final int monthLogs;
  final int overdueCount;

  const PlantStats({
    required this.plantId,
    required this.plantName,
    required this.totalLogs,
    required this.monthLogs,
    required this.overdueCount,
  });
}

class StatsService {
  StatsService._();

  static final instance = StatsService._();

  Future<StatsOverview> overview() async {
    final db = await AppDatabase.open();

    Future<int> count(String sql, [List<Object?> args = const []]) async {
      final rows = await db.rawQuery(sql, args);
      return (rows.first.values.first as int?) ?? 0;
    }

    // 只统计在养的花：归档和回收站里的不算
    final plantCount = await count(
      "SELECT COUNT(*) FROM plant WHERE deleted_flag = 'N' AND status = 'active'",
    );
    final logCount = await count(
      "SELECT COUNT(*) FROM care_log l "
      "WHERE l.deleted_flag = 'N' AND EXISTS ("
      "  SELECT 1 FROM plant p WHERE p.id = l.plant_id "
      "  AND p.deleted_flag = 'N' AND p.status = 'active'"
      ")",
    );
    // 照片只算「生长记录」里的：单独为封面拍的照片（log_id 为空）不算
    final photoCount = await count(
      "SELECT COUNT(*) FROM photo ph "
      "WHERE ph.deleted_flag = 'N' AND ph.log_id IS NOT NULL AND EXISTS ("
      "  SELECT 1 FROM care_log l WHERE l.id = ph.log_id "
      "  AND l.deleted_flag = 'N' AND l.task_type = 'growth'"
      ") AND EXISTS ("
      "  SELECT 1 FROM plant p WHERE p.id = ph.plant_id "
      "  AND p.deleted_flag = 'N' AND p.status = 'active'"
      ")",
    );
    // 有打卡的不同日期数，用来展示「坚持了多少天」
    final activeDays = await count(
      "SELECT COUNT(DISTINCT substr(l.done_at, 1, 10)) FROM care_log l "
      "WHERE l.deleted_flag = 'N' AND EXISTS ("
      "  SELECT 1 FROM plant p WHERE p.id = l.plant_id "
      "  AND p.deleted_flag = 'N' AND p.status = 'active'"
      ")",
    );
    final types = await count(
      "SELECT COUNT(DISTINCT task_type) FROM care_schedule "
      "WHERE deleted_flag = 'N' AND enabled = 1",
    );

    return StatsOverview(
      plantCount: plantCount,
      logCount: logCount,
      photoCount: photoCount,
      activeDays: activeDays,
      totalCareTypes: types,
    );
  }

  /// 最近 [days] 天每天的打卡次数，从早到晚
  Future<List<DayCount>> dailyTrend({int days = 7}) async {
    final db = await AppDatabase.open();
    final today = DateTime.now();
    final start = DateTime(
      today.year,
      today.month,
      today.day,
    ).subtract(Duration(days: days - 1));

    final rows = await db.rawQuery(
      "SELECT substr(l.done_at, 1, 10) AS d, COUNT(*) AS c FROM care_log l "
      "WHERE l.deleted_flag = 'N' AND l.done_at >= ? AND EXISTS ("
      "  SELECT 1 FROM plant p WHERE p.id = l.plant_id "
      "  AND p.deleted_flag = 'N' AND p.status = 'active'"
      ") GROUP BY d",
      [_isoDate(start)],
    );

    final counts = <String, int>{};
    for (final r in rows) {
      counts[r['d'] as String] = (r['c'] as int?) ?? 0;
    }

    final result = <DayCount>[];
    for (var i = 0; i < days; i++) {
      final d = start.add(Duration(days: i));
      result.add(DayCount(d, counts[_isoDate(d)] ?? 0));
    }
    return result;
  }

  /// 每盆花的统计，按总记录数降序
  Future<List<PlantStats>> byPlant() async {
    final db = await AppDatabase.open();
    final now = DateTime.now();
    final monthPrefix = '${now.year}-${now.month.toString().padLeft(2, '0')}';

    final plants = await db.query(
      'plant',
      columns: ['id', 'name'],
      // 和顶部「花株」数字保持一致：只算在养的
      where: "deleted_flag = 'N' AND status = 'active'",
      orderBy: 'sort_order ASC, created_at DESC',
    );

    final result = <PlantStats>[];
    for (final row in plants) {
      final id = row['id'] as String;
      final name = row['name'] as String;

      final totals = await db.rawQuery(
        "SELECT COUNT(*) AS c FROM care_log "
        "WHERE plant_id = ? AND deleted_flag = 'N'",
        [id],
      );
      final months = await db.rawQuery(
        "SELECT COUNT(*) AS c FROM care_log "
        "WHERE plant_id = ? AND deleted_flag = 'N' AND done_at LIKE ?",
        [id, '$monthPrefix%'],
      );

      // 逾期次数：该花当前逾期中的养护类型数
      final overdue = await db.rawQuery(
        "SELECT COUNT(*) AS c FROM care_schedule "
        "WHERE plant_id = ? AND deleted_flag = 'N' AND enabled = 1 "
        "AND COALESCE(last_done_at, '') <> '' "
        "AND date(last_done_at, '+' || interval_days || ' days') < date('now')",
        [id],
      );

      result.add(
        PlantStats(
          plantId: id,
          plantName: name,
          totalLogs: (totals.first['c'] as int?) ?? 0,
          monthLogs: (months.first['c'] as int?) ?? 0,
          overdueCount: (overdue.first['c'] as int?) ?? 0,
        ),
      );
    }

    result.sort((a, b) => b.totalLogs.compareTo(a.totalLogs));
    return result;
  }

  String _isoDate(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';
}
