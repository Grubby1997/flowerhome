import '../db/app_database.dart';
import '../db/schema.dart';
import '../../core/id_generator.dart';
import '../../core/time_utils.dart';

/// 一盆花的一条提醒时间。
class PlantReminder {
  final String id;
  final String plantId;
  final int hour;
  final int minute;
  final bool enabled;

  const PlantReminder({
    required this.id,
    required this.plantId,
    required this.hour,
    required this.minute,
    this.enabled = true,
  });

  factory PlantReminder.fromMap(Map<String, Object?> m) {
    return PlantReminder(
      id: m['id'] as String,
      plantId: m['plant_id'] as String,
      hour: (m['hour'] as int?) ?? 9,
      minute: (m['minute'] as int?) ?? 0,
      enabled: ((m['enabled'] as int?) ?? 1) == 1,
    );
  }

  String get label =>
      '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';
}

/// 每花提醒时间的读写。
class PlantReminderRepo {
  PlantReminderRepo._();

  static final instance = PlantReminderRepo._();

  Future<List<PlantReminder>> byPlant(String plantId) async {
    final db = await AppDatabase.open();
    final rows = await db.query(
      'plant_reminder',
      where: "plant_id = ? AND deleted_flag = 'N'",
      whereArgs: [plantId],
      orderBy: 'hour ASC, minute ASC',
    );
    return rows.map(PlantReminder.fromMap).toList();
  }

  /// 一次取出所有花的提醒时间，排期时用
  Future<Map<String, List<PlantReminder>>> allGrouped() async {
    final db = await AppDatabase.open();
    final rows = await db.query(
      'plant_reminder',
      where: "deleted_flag = 'N' AND enabled = 1",
      orderBy: 'hour ASC, minute ASC',
    );
    final map = <String, List<PlantReminder>>{};
    for (final r in rows) {
      final item = PlantReminder.fromMap(r);
      map.putIfAbsent(item.plantId, () => []).add(item);
    }
    return map;
  }

  Future<PlantReminder> add({
    required String plantId,
    required int hour,
    required int minute,
  }) async {
    final db = await AppDatabase.open();
    final now = TimeUtils.nowIso();
    final id = IdGenerator.next();
    await db.insert('plant_reminder', {
      'id': id,
      'family_id': Schema.localFamilyId,
      'plant_id': plantId,
      'hour': hour,
      'minute': minute,
      'enabled': 1,
      'created_at': now,
      'updated_at': now,
      'deleted_flag': 'N',
    });
    return PlantReminder(id: id, plantId: plantId, hour: hour, minute: minute);
  }

  /// 直接改一条提醒的时间（点标签就能改）
  Future<void> update(String id, int hour, int minute) async {
    final db = await AppDatabase.open();
    await db.update(
      'plant_reminder',
      {'hour': hour, 'minute': minute, 'updated_at': TimeUtils.nowIso()},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<void> remove(String id) async {
    final db = await AppDatabase.open();
    await db.delete('plant_reminder', where: 'id = ?', whereArgs: [id]);
  }

  /// 删花株时一起清掉
  Future<void> removeByPlant(String plantId) async {
    final db = await AppDatabase.open();
    await db.delete(
      'plant_reminder',
      where: 'plant_id = ?',
      whereArgs: [plantId],
    );
  }
}
