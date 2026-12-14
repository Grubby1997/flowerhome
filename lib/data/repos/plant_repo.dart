import '../../core/id_generator.dart';
import '../../core/time_utils.dart';

import 'dart:io';

import 'package:path/path.dart' as p;

import '../db/app_database.dart';
import '../db/schema.dart';
import '../models/care_schedule.dart';
import '../services/photo_storage.dart';
import '../models/plant.dart';
import '../models/species_template.dart';

/// 花株仓储。
///
/// 所有写操作都走这里，界面不直接碰数据库——这是为 V1.5 加同步队列
/// 预留的唯一入口。
class PlantRepo {
  PlantRepo._();

  static final instance = PlantRepo._();

  /// 列表，默认只返回 active 且未删除的记录，按创建时间倒序。
  Future<List<Plant>> list({bool includeArchived = false}) async {
    final db = await AppDatabase.open();
    final where = StringBuffer("family_id = ? AND deleted_flag = 'N'");
    final args = <Object?>[Schema.localFamilyId];
    if (!includeArchived) {
      where.write(" AND status = 'active'");
    }
    final rows = await db.query(
      'plant',
      where: where.toString(),
      whereArgs: args,
      orderBy: 'sort_order ASC, created_at DESC',
    );
    return rows.map(Plant.fromMap).toList();
  }

  Future<Plant?> findById(String id) async {
    final db = await AppDatabase.open();
    final rows = await db.query(
      'plant',
      where: "id = ? AND deleted_flag = 'N'",
      whereArgs: [id],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return Plant.fromMap(rows.first);
  }

  /// 新建花株，并在同一个事务里生成默认周期规则。
  ///
  /// 土培生成「浇水」，水培生成「换水」；模板里如果带营养液间隔，
  /// 额外生成一条「营养液」规则。
  Future<Plant> create({
    required String name,
    required String medium,
    SpeciesTemplate? template,
    String? locationId,
    int? waterIntervalDays,
    String? note,
    // 档案信息（不传就用模板里的值）
    String? lightPref,
    String? waterPref,
    int toxicity = 0,
    int? tempMin,
    int? tempMax,
    int? humidityMin,
    int? humidityMax,
    String? description,
    // 创建时一并设置的提醒时间
    List<({int hour, int minute})> reminders = const [],
    // 额外养护类型（主类型和生长记录会自动建，这里只补别的）
    List<({String taskType, int intervalDays})> extraSchedules = const [],
  }) async {
    final db = await AppDatabase.open();
    final nowIso = TimeUtils.nowIso();

    // 新花株排在列表最前：取当前最小 sort_order 再减一。
    final minRows = await db.rawQuery(
      "SELECT MIN(sort_order) AS m FROM plant "
      "WHERE family_id = ? AND deleted_flag = 'N'",
      [Schema.localFamilyId],
    );
    final minOrder = (minRows.first['m'] as int?) ?? 0;

    final plant = Plant(
      id: IdGenerator.next(),
      familyId: Schema.localFamilyId,
      name: name.trim(),
      speciesId: template?.id,
      locationId: locationId,
      medium: medium,
      lightPref: lightPref ?? template?.lightPref,
      waterPref: waterPref ?? template?.waterPref,
      tempMin: tempMin ?? template?.tempMin,
      tempMax: tempMax ?? template?.tempMax,
      humidityMin: humidityMin ?? template?.humidityMin,
      humidityMax: humidityMax ?? template?.humidityMax,
      toxicity: toxicity,
      description: description,
      note: note,
      sortOrder: minOrder - 1,
      createdAt: nowIso,
      updatedAt: nowIso,
    );

    final isHydro = medium == 'hydro';
    final primaryType = isHydro ? TaskTypes.changeWater : TaskTypes.water;
    final defaultInterval = isHydro ? 8 : 7;
    final interval =
        waterIntervalDays ??
        template?.defaultInterval(medium) ??
        defaultInterval;

    final primary = CareSchedule(
      id: IdGenerator.next(),
      familyId: Schema.localFamilyId,
      plantId: plant.id,
      taskType: primaryType,
      intervalDays: interval,
      firstDueAt: nowIso,
      createdAt: nowIso,
      updatedAt: nowIso,
      note: template?.tips,
    );

    await db.transaction((txn) async {
      await txn.insert('plant', plant.toMap());
      await txn.insert('care_schedule', primary.toMap());

      // 生长记录：每盆花默认必有，排在最后
      final growth = CareSchedule(
        id: IdGenerator.next(),
        familyId: Schema.localFamilyId,
        plantId: plant.id,
        taskType: TaskTypes.growth,
        intervalDays: 15,
        firstDueAt: nowIso,
        sortOrder: 99,
        createdAt: nowIso,
        updatedAt: nowIso,
      );
      await txn.insert('care_schedule', growth.toMap());

      final nutrientDays = template?.nutrientIntervalDays;
      if (nutrientDays != null && nutrientDays > 0) {
        final nutrient = CareSchedule(
          id: IdGenerator.next(),
          familyId: Schema.localFamilyId,
          plantId: plant.id,
          taskType: TaskTypes.nutrient,
          intervalDays: nutrientDays,
          firstDueAt: nowIso,
          createdAt: nowIso,
          updatedAt: nowIso,
        );
        await txn.insert('care_schedule', nutrient.toMap());
      }

      // 添加时勾选的额外养护类型
      var order = 0;
      for (final s in extraSchedules) {
        if (s.taskType == primaryType ||
            s.taskType == TaskTypes.growth ||
            s.taskType == TaskTypes.nutrient) {
          continue;
        }
        final days = s.intervalDays.clamp(1, 365);
        final schedule = CareSchedule(
          id: IdGenerator.next(),
          familyId: Schema.localFamilyId,
          plantId: plant.id,
          taskType: s.taskType,
          intervalDays: days,
          firstDueAt: nowIso,
          sortOrder: order,
          createdAt: nowIso,
          updatedAt: nowIso,
        );
        await txn.insert('care_schedule', schedule.toMap());
        order += 1;
      }

      // 添加时配的提醒时间
      for (final r in reminders) {
        await txn.insert('plant_reminder', {
          'id': IdGenerator.next(),
          'family_id': Schema.localFamilyId,
          'plant_id': plant.id,
          'hour': r.hour,
          'minute': r.minute,
          'enabled': 1,
          'created_at': nowIso,
          'updated_at': nowIso,
          'deleted_flag': 'N',
        });
      }
    });

    return plant;
  }

  Future<void> update(Plant plant) async {
    final db = await AppDatabase.open();
    final next = plant.copyWith(
      version: plant.version + 1,
      updatedAt: TimeUtils.nowIso(),
    );
    await db.update(
      'plant',
      next.toMap(),
      where: 'id = ?',
      whereArgs: [plant.id],
    );
  }

  /// 保存首页拖动后的顺序：按传入的 id 序列重写 sort_order（0,1,2…）。
  Future<void> reorder(List<String> orderedIds) async {
    final db = await AppDatabase.open();
    await db.transaction((txn) async {
      for (var i = 0; i < orderedIds.length; i++) {
        await txn.update(
          'plant',
          {'sort_order': i},
          where: 'id = ?',
          whereArgs: [orderedIds[i]],
        );
      }
    });
  }

  /// 归档：不再出现在花房列表，也不再产生提醒，但记录保留。
  Future<void> archive(String id) async {
    final db = await AppDatabase.open();
    await db.rawUpdate(
      "UPDATE plant SET status = 'archived', version = version + 1, "
      'updated_at = ? WHERE id = ?',
      [TimeUtils.nowIso(), id],
    );
  }

  /// 取消归档，回到正常状态。
  Future<void> restoreFromArchive(String id) async {
    final db = await AppDatabase.open();
    await db.rawUpdate(
      "UPDATE plant SET status = 'active', version = version + 1, "
      'updated_at = ? WHERE id = ?',
      [TimeUtils.nowIso(), id],
    );
  }

  /// 软删除：只置 deleted_flag，记录保留。
  Future<void> softDelete(String id) async {
    final db = await AppDatabase.open();
    await db.update(
      'plant',
      {'deleted_flag': 'Y', 'updated_at': TimeUtils.nowIso()},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  /// 切换培养方式后，把主周期项改成对应类型。
  ///
  /// 土培 → 浇水（water），水培 → 换水（change_water）。
  /// 只改类型，保留原间隔与历史记录，避免用户已调好的天数被重置。
  /// 若目标类型已存在，则只停用另一种，不重复创建。
  Future<void> syncMediumSchedules(String plantId, String medium) async {
    final db = await AppDatabase.open();
    final target = medium == 'hydro' ? TaskTypes.changeWater : TaskTypes.water;
    final other = medium == 'hydro' ? TaskTypes.water : TaskTypes.changeWater;

    final rows = await db.query(
      'care_schedule',
      where: "plant_id = ? AND deleted_flag = 'N'",
      whereArgs: [plantId],
    );
    final hasTarget = rows.any((r) => r['task_type'] == target);

    if (hasTarget) {
      await db.rawUpdate(
        'UPDATE care_schedule SET enabled = 0, version = version + 1, '
        'updated_at = ? WHERE plant_id = ? AND task_type = ?',
        [TimeUtils.nowIso(), plantId, other],
      );
    } else {
      await db.rawUpdate(
        'UPDATE care_schedule SET task_type = ?, version = version + 1, '
        'updated_at = ? WHERE plant_id = ? AND task_type = ?',
        [target, TimeUtils.nowIso(), plantId, other],
      );
    }
  }

  /// 设置或清除封面照片。
  Future<void> setCoverPhoto(String plantId, String? photoId) async {
    final db = await AppDatabase.open();
    await db.update(
      'plant',
      {'cover_photo_id': photoId, 'updated_at': TimeUtils.nowIso()},
      where: 'id = ?',
      whereArgs: [plantId],
    );
  }

  /// 已归档的花株，按最近操作时间倒序。
  Future<List<Plant>> listArchived() async {
    final db = await AppDatabase.open();
    final rows = await db.query(
      'plant',
      where: "family_id = ? AND deleted_flag = 'N' AND status = 'archived'",
      whereArgs: [Schema.localFamilyId],
      orderBy: 'updated_at DESC',
    );
    return rows.map(Plant.fromMap).toList();
  }

  /// 回收站：已软删除的记录，按删除时间倒序。
  Future<List<Plant>> listDeleted() async {
    final db = await AppDatabase.open();
    final rows = await db.query(
      'plant',
      where: "family_id = ? AND deleted_flag = 'Y'",
      whereArgs: [Schema.localFamilyId],
      orderBy: 'updated_at DESC',
    );
    return rows.map(Plant.fromMap).toList();
  }

  Future<void> restore(String id) async {
    final db = await AppDatabase.open();
    await db.update(
      'plant',
      {'deleted_flag': 'N', 'updated_at': TimeUtils.nowIso()},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  /// 彻底删除一条回收站记录（不可恢复）。
  ///
  /// 连同它的周期规则、养护记录、照片一起清掉，否则会留下永远查不到的
  /// 孤儿数据。照片目录（Pictures/flowerHome/{id}/）也一并删除。
  Future<void> hardDelete(String id) async {
    final db = await AppDatabase.open();

    // 先删文件，再删数据库行：文件删失败也不影响数据清理
    await _deletePhotoDir(id);

    await db.transaction((txn) async {
      await txn.delete('care_schedule', where: 'plant_id = ?', whereArgs: [id]);
      await txn.delete('care_log', where: 'plant_id = ?', whereArgs: [id]);
      await txn.delete('photo', where: 'plant_id = ?', whereArgs: [id]);
      await txn.delete('plant', where: 'id = ?', whereArgs: [id]);
    });
  }

  /// 清空回收站。返回被删除的条数。
  Future<int> purgeAllDeleted() async {
    final db = await AppDatabase.open();
    final ids = (await db.query(
      'plant',
      columns: ['id'],
      where: "family_id = ? AND deleted_flag = 'Y'",
      whereArgs: [Schema.localFamilyId],
    )).map((r) => r['id'] as String).toList();

    // 照片目录先删（在事务外，文件 IO 不能放事务里）
    for (final id in ids) {
      await _deletePhotoDir(id);
    }

    await db.transaction((txn) async {
      for (final id in ids) {
        await txn.delete(
          'care_schedule',
          where: 'plant_id = ?',
          whereArgs: [id],
        );
        await txn.delete('care_log', where: 'plant_id = ?', whereArgs: [id]);
        await txn.delete('photo', where: 'plant_id = ?', whereArgs: [id]);
        await txn.delete('plant', where: 'id = ?', whereArgs: [id]);
      }
    });
    return ids.length;
  }

  /// 删掉一盆花的照片目录（Pictures/flowerHome/{plantId}/）
  Future<void> _deletePhotoDir(String plantId) async {
    try {
      final root = await PhotoStorage.rootPath();
      final dir = Directory(p.join(root, plantId));
      if (await dir.exists()) {
        await dir.delete(recursive: true);
      }
    } catch (_) {
      // 文件删不掉不影响数据库清理
    }
  }

  /// 距离彻底清除还有几天（用于回收站展示）。
  static int daysLeft(String updatedAt, {int keepDays = 30}) {
    final t = TimeUtils.parse(updatedAt);
    if (t == null) return keepDays;
    final gone = t.add(Duration(days: keepDays));
    final left = TimeUtils.daysBetween(DateTime.now(), gone);
    return left < 0 ? 0 : left;
  }

  Future<int> count() async {
    final db = await AppDatabase.open();
    return AppDatabase.countOf(db, 'plant');
  }
}
