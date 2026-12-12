import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:flowerhome/data/db/app_database.dart';
import 'package:flowerhome/data/db/schema.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  tearDown(() async {
    await AppDatabase.close();
  });

  Future<Database> openMemory() =>
      AppDatabase.open(overridePath: inMemoryDatabasePath);

  test('建表后写入本地用户 0001 / ChengBiao / 程彪', () async {
    final db = await openMemory();
    final users = await db.query('app_user');

    expect(users.length, 1);
    final u = users.first;
    expect(u['id'], '0001');
    expect(u['name_en'], 'ChengBiao');
    expect(u['name_cn'], '程彪');
    expect(u['deleted_flag'], 'N');
    expect((u['created_at'] as String).startsWith('20'), isTrue);
  });

  test('建表后写入本地家庭 local', () async {
    final db = await openMemory();
    final rows = await db.query('family');

    expect(rows.length, 1);
    expect(rows.first['id'], Schema.localFamilyId);
    expect(rows.first['owner_id'], '0001');
  });

  test('15 张表全部创建', () async {
    final db = await openMemory();

    final rows = await db.rawQuery(
      "SELECT name FROM sqlite_master WHERE type = 'table' "
      "AND name NOT LIKE 'sqlite_%' AND name NOT LIKE 'android_%'",
    );
    final names = rows.map((e) => e['name'] as String).toSet();

    const expected = [
      'app_user',
      'family',
      'family_member',
      'invite_code',
      'plant',
      'species_template',
      'care_schedule',
      'care_task',
      'care_log',
      'photo',
      'location',
      'app_setting',
      'sync_state',
      'sync_outbox',
      'schema_version',
    ];

    for (final t in expected) {
      expect(names.contains(t), isTrue, reason: '缺少表 $t');
    }
  });

  test('关键索引已创建', () async {
    final db = await openMemory();

    final rows = await db.rawQuery(
      "SELECT name FROM sqlite_master WHERE type = 'index' AND name NOT LIKE 'sqlite_%'",
    );
    final idx = rows.map((e) => e['name'] as String).toSet();

    for (final i in [
      'idx_plant_family',
      'idx_schedule_plant',
      'idx_task_due',
      'idx_task_plant',
      'idx_log_plant',
      'idx_photo_plant',
    ]) {
      expect(idx.contains(i), isTrue, reason: '缺少索引 $i');
    }
  });

  test('插入花株后能按 family_id 查回', () async {
    final db = await openMemory();

    await db.insert('plant', {
      'id': '202612020042001',
      'family_id': Schema.localFamilyId,
      'name': '客厅绿萝',
      'medium': 'soil',
      'created_at': '2026-12-02T00:42:00',
      'updated_at': '2026-12-02T00:42:00',
      'deleted_flag': 'N',
    });

    final rows = await db.query(
      'plant',
      where: 'family_id = ? AND deleted_flag = ?',
      whereArgs: [Schema.localFamilyId, 'N'],
    );

    expect(rows.length, 1);
    expect(rows.first['name'], '客厅绿萝');
    expect(await AppDatabase.countOf(db, 'plant'), 1);
  });

  test('软删除后默认统计不包含该记录', () async {
    final db = await openMemory();

    await db.insert('plant', {
      'id': '202612020042001',
      'family_id': Schema.localFamilyId,
      'name': '待删除',
      'medium': 'soil',
      'created_at': '2026-12-02T00:42:00',
      'updated_at': '2026-12-02T00:42:00',
      'deleted_flag': 'N',
    });
    await db.update(
      'plant',
      {'deleted_flag': 'Y'},
      where: 'id = ?',
      whereArgs: ['202612020042001'],
    );

    expect(await AppDatabase.countOf(db, 'plant'), 0);
    final all = await db.query('plant');
    expect(all.length, 1, reason: '记录应保留，只是标记删除');
  });
}
