import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';

import '../../core/id_generator.dart';
import '../seed/species_seed.dart';
import 'schema.dart';

/// 数据库入口。
///
/// 单例，首次 [open] 时建表并写入初始数据（本地用户 0001 / 家庭 local）。
/// 测试可以用 [overridePath] 传入内存库路径，配合 sqflite_common_ffi 运行。
class AppDatabase {
  AppDatabase._();

  static Database? _db;
  static String _dbPath = '';

  /// 打开（或复用）数据库连接。
  ///
  /// [overridePath] 仅供测试使用，传入 `inMemoryDatabasePath` 可得到内存库。
  static Future<Database> open({String? overridePath}) async {
    if (_db != null && _db!.isOpen) return _db!;

    _dbPath = overridePath ?? await _defaultPath();

    _db = await openDatabase(
      _dbPath,
      version: Schema.version,
      onConfigure: (db) async {
        await db.execute('PRAGMA foreign_keys = ON');
      },
      onCreate: (db, version) async {
        await _createSchema(db);
      },
      onOpen: (db) async {
        // 每次打开都补齐基础数据，幂等。
        // 用途：批次 0 建的旧库没有品种模板，升级后不需要卸载重装即可补上。
        await _ensureSeedData(db);
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        // v1 -> v2：plant 增加 description（描述）字段，与 note（注意事项）分开。
        if (oldVersion < 2) {
          await db.execute('ALTER TABLE plant ADD COLUMN description TEXT');
        }
        // v2 -> v3：plant 增加 sort_order，支持首页拖动排序。
        if (oldVersion < 3) {
          await db.execute(
            'ALTER TABLE plant ADD COLUMN sort_order INTEGER NOT NULL DEFAULT 0',
          );
        }
        // v3 -> v4：care_schedule 增加 sort_order，支持养护类型拖动排序。
        if (oldVersion < 4) {
          await db.execute(
            'ALTER TABLE care_schedule ADD COLUMN sort_order INTEGER NOT NULL DEFAULT 0',
          );
        }
        // v4 -> v5：每盆花可以有自己的提醒时间，一花多条。
        if (oldVersion < 5) {
          await db.execute('''
CREATE TABLE IF NOT EXISTS plant_reminder (
  id           TEXT PRIMARY KEY,
  family_id    TEXT NOT NULL,
  plant_id     TEXT NOT NULL,
  hour         INTEGER NOT NULL,
  minute       INTEGER NOT NULL,
  enabled      INTEGER NOT NULL DEFAULT 1,
  created_at   TEXT NOT NULL,
  updated_at   TEXT NOT NULL,
  deleted_flag CHAR(1) NOT NULL DEFAULT 'N'
)
''');
        }
        // v5 -> v6：清理旧版本软删除遗留的养护记录。
        // 现在删记录是物理删除，这些 'Y' 行永远不会再显示，只会污染统计。
        if (oldVersion < 6) {
          await db.execute("DELETE FROM care_log WHERE deleted_flag = 'Y'");
        }
      },
    );
    return _db!;
  }

  /// 补齐应存在但可能缺失的基础数据。可重复执行。
  static Future<void> _ensureSeedData(Database db) async {
    final now = _isoNow();

    final userCount = await db.rawQuery(
      "SELECT COUNT(*) AS c FROM app_user WHERE id = ?",
      [Schema.localUserId],
    );
    if (((userCount.first['c'] as int?) ?? 0) == 0) {
      await db.insert('app_user', {
        'id': Schema.localUserId,
        'name_en': 'ChengBiao',
        'name_cn': '程彪',
        'avatar_path': null,
        'created_at': now,
        'updated_at': now,
        'deleted_flag': 'N',
      });
    }

    final familyCount = await db.rawQuery(
      "SELECT COUNT(*) AS c FROM family WHERE id = ?",
      [Schema.localFamilyId],
    );
    if (((familyCount.first['c'] as int?) ?? 0) == 0) {
      await db.insert('family', {
        'id': Schema.localFamilyId,
        'name': '我的花房',
        'cover_path': null,
        'owner_id': Schema.localUserId,
        'storage_used': 0,
        'created_at': now,
        'updated_at': now,
        'deleted_flag': 'N',
      });
    }

    final tplCount = await db.rawQuery(
      "SELECT COUNT(*) AS c FROM species_template WHERE is_builtin = 1",
    );
    if (((tplCount.first['c'] as int?) ?? 0) == 0) {
      for (final row in SpeciesSeed.rows()) {
        await db.insert('species_template', {
          ...row,
          'created_at': now,
          'updated_at': now,
          'deleted_flag': 'N',
        });
      }
    }

    // 照片目录改名：photos -> flowerHomePhotos（v4 起），旧文件原地搬家
    try {
      final docs = await getApplicationDocumentsDirectory();
      final oldDir = Directory(p.join(docs.path, 'photos'));
      final newDir = Directory(p.join(docs.path, 'flowerHomePhotos'));
      if (await oldDir.exists() && !await newDir.exists()) {
        await oldDir.rename(newDir.path);
      }
    } catch (_) {
      // 迁移失败不阻塞启动，旧文件仍可通过相对路径读取
    }

    // 生长记录是每盆花的必备类型：给历史数据补上
    final plants = await db.query(
      'plant',
      columns: ['id'],
      where: "deleted_flag = 'N'",
    );
    for (final row in plants) {
      final plantId = row['id'] as String;
      final exist = await db.query(
        'care_schedule',
        columns: ['id'],
        where: "plant_id = ? AND task_type = ? AND deleted_flag = 'N'",
        whereArgs: [plantId, 'growth'],
        limit: 1,
      );
      if (exist.isNotEmpty) {
        // 早期版本把生长记录默认设成 30 天，统一纠正为 15 天
        await db.update(
          'care_schedule',
          {'interval_days': 15},
          where: "plant_id = ? AND task_type = 'growth' AND interval_days = 30",
          whereArgs: [plantId],
        );
        continue;
      }

      final maxRows = await db.rawQuery(
        "SELECT MAX(sort_order) AS m FROM care_schedule "
        "WHERE plant_id = ? AND deleted_flag = 'N'",
        [plantId],
      );
      final maxOrder = (maxRows.first['m'] as int?) ?? -1;

      await db.insert('care_schedule', {
        'id': IdGenerator.next(),
        'family_id': Schema.localFamilyId,
        'plant_id': plantId,
        'task_type': 'growth',
        'enabled': 1,
        'interval_days': 15,
        'base_mode': 'rolling',
        'first_due_at': now,
        'sort_order': maxOrder + 1,
        'created_at': now,
        'updated_at': now,
        'deleted_flag': 'N',
      });
    }
  }

  /// 应用私有目录下的数据库文件路径。
  ///
  /// 放在 ApplicationDocumentsDirectory 的子目录里，卸载应用时一并清除。
  static Future<String> _defaultPath() async {
    final dir = await getApplicationDocumentsDirectory();
    final folder = Directory(p.join(dir.path, 'flowerhome'));
    if (!await folder.exists()) {
      await folder.create(recursive: true);
    }
    return p.join(folder.path, 'flowerhome.db');
  }

  static Future<void> _createSchema(Database db) async {
    final batch = db.batch();
    for (final sql in Schema.createStatements) {
      batch.execute(sql);
    }
    await batch.commit(noResult: true);
    await _seed(db);
  }

  /// 写入初始数据：本地家庭、本地用户、schema 版本。
  static Future<void> _seed(Database db) async {
    final now = _isoNow();

    await db.insert('family', {
      'id': Schema.localFamilyId,
      'name': '我的花房',
      'cover_path': null,
      'owner_id': Schema.localUserId,
      'storage_used': 0,
      'created_at': now,
      'updated_at': now,
      'deleted_flag': 'N',
    });

    await db.insert('app_user', {
      'id': Schema.localUserId,
      'name_en': 'ChengBiao',
      'name_cn': '程彪',
      'avatar_path': null,
      'created_at': now,
      'updated_at': now,
      'deleted_flag': 'N',
    });

    await db.insert('schema_version', {
      'version': Schema.version,
      'applied_at': now,
    });

    // 内置品种模板，供建档时搜索与预填
    for (final row in SpeciesSeed.rows()) {
      await db.insert('species_template', {
        ...row,
        'created_at': now,
        'updated_at': now,
        'deleted_flag': 'N',
      });
    }
  }

  /// 格式：2026-12-02T00:42:00（本地时间，不带时区后缀）。
  /// 单机版只在同一台设备上比较与排序，因此不额外记录偏移；
  /// V1.5 上云后改由服务端统一生成带时区的时间。
  static String _isoNow() {
    final t = DateTime.now();
    String p2(int n) => n.toString().padLeft(2, '0');
    return '${t.year}-${p2(t.month)}-${p2(t.day)}'
        'T${p2(t.hour)}:${p2(t.minute)}:${p2(t.second)}';
  }

  /// 当前数据库文件路径（测试或调试时展示）。
  static String get dbPath => _dbPath;

  /// 关闭连接，测试结束或切换数据库时调用。
  static Future<void> close() async {
    await _db?.close();
    _db = null;
    _dbPath = '';
  }

  /// 统计指定表的记录数（未删除）。
  static Future<int> countOf(Database db, String table) async {
    final rows = await db.rawQuery(
      "SELECT COUNT(*) AS c FROM $table WHERE deleted_flag = 'N'",
    );
    return (rows.first['c'] as int?) ?? 0;
  }
}
