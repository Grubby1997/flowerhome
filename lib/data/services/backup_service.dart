import 'dart:convert';
import 'dart:io';

import 'package:archive/archive_io.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart' show ConflictAlgorithm;

import '../../core/time_utils.dart';
import '../db/app_database.dart';
import '../db/schema.dart';
import '../repos/setting_repo.dart';
import '../services/photo_storage.dart';

/// 备份包的结构：
///
/// ```
/// flowerhome-backup-20261211_214530.zip
/// ├── data.json      所有业务表的数据
/// ├── manifest.csv   照片索引（路径 / 花株 / 拍摄时间）
/// └── photos/...     照片原图
/// ```
class BackupService {
  BackupService._();

  static final instance = BackupService._();

  /// 要导出的表（顺序不影响导入，但写清楚便于排查）
  static const _tables = [
    'app_user',
    'family',
    'family_member',
    'plant',
    'species_template',
    'care_schedule',
    'plant_reminder',
    'care_task',
    'care_log',
    'photo',
    'app_setting',
    'location',
  ];

  /// 导出到公共的 Download 目录，返回 zip 路径。
  Future<String> export() async {
    final db = await AppDatabase.open();

    final data = <String, dynamic>{
      'format': 'flowerhome-backup',
      'version': 1,
      'schemaVersion': Schema.version,
      'exportedAt': TimeUtils.nowIso(),
    };

    for (final table in _tables) {
      data[table] = await db.query(table);
    }

    final archive = Archive();

    // 1. data.json
    final jsonBytes = utf8.encode(
      const JsonEncoder.withIndent('  ').convert(data),
    );
    archive.addFile(ArchiveFile('data.json', jsonBytes.length, jsonBytes));

    // 2. 照片 + manifest.csv
    final photos = await db.query('photo', where: "deleted_flag = 'N'");
    final csv = StringBuffer('file,plant_id,log_id,taken_at,size_bytes\n');
    final root = await PhotoStorage.rootPath();

    for (final row in photos) {
      final rel = row['storage_path'] as String;
      final file = File(p.join(root, rel));
      if (!await file.exists()) continue;

      final bytes = await file.readAsBytes();
      archive.addFile(ArchiveFile('photos/$rel', bytes.length, bytes));
      csv.writeln(
        'photos/$rel,${row['plant_id']},${row['log_id'] ?? ''},'
        '${row['taken_at']},${bytes.length}',
      );

      // 缩略图在应用私有目录，也要一起打包，否则导入后照片墙是空的
      final thumbRel = row['thumb_path'] as String?;
      if (thumbRel != null && thumbRel.isNotEmpty) {
        final docs = await getApplicationDocumentsDirectory();
        final thumbFile = File(p.join(docs.path, thumbRel));
        if (await thumbFile.exists()) {
          final tb = await thumbFile.readAsBytes();
          archive.addFile(ArchiveFile(thumbRel, tb.length, tb));
        }
      }
    }

    final csvBytes = utf8.encode(csv.toString());
    archive.addFile(ArchiveFile('manifest.csv', csvBytes.length, csvBytes));

    // 3. 打包
    final zipBytes = ZipEncoder().encode(archive);

    final dir = await _exportDir();
    final stamp = TimeUtils.nowIso()
        .replaceAll(RegExp(r'[-:T]'), '')
        .substring(0, 14);
    final target = p.join(dir.path, 'flowerhome-backup-$stamp.zip');
    await File(target).writeAsBytes(zipBytes);

    // 记一笔，首页据此提示「上次备份多久前」
    await SettingRepo.instance.setLastBackupAt(TimeUtils.nowIso());
    return target;
  }

  /// 解析 zip，返回里面有哪些东西（给导入预览用）
  Future<BackupInfo> inspect(String zipPath) async {
    final bytes = await File(zipPath).readAsBytes();
    final archive = ZipDecoder().decodeBytes(bytes);

    Map<String, dynamic>? data;
    var photoCount = 0;

    for (final f in archive) {
      if (!f.isFile) continue;
      if (f.name == 'data.json') {
        data = jsonDecode(
          utf8.decode(f.content as List<int>),
        ) as Map<String, dynamic>;
      } else if (f.name.startsWith('photos/')) {
        photoCount += 1;
      }
    }

    if (data == null) {
      throw const FormatException('不是有效的花房备份文件');
    }

    final plants = (data['plant'] as List?) ?? const [];
    var active = 0;
    var archived = 0;
    var deleted = 0;
    final activeIds = <String>{};
    final archivedIds = <String>{};
    final deletedIds = <String>{};
    for (final p in plants) {
      final row = p as Map;
      final id = row['id'] as String;
      if (row['deleted_flag'] == 'Y') {
        deleted += 1;
        deletedIds.add(id);
      } else if (row['status'] == 'archived') {
        archived += 1;
        archivedIds.add(id);
      } else {
        active += 1;
        activeIds.add(id);
      }
    }

    final logs = (data['care_log'] as List?) ?? const [];
    final validLogs = logs
        .where((l) => (l as Map)['deleted_flag'] != 'Y')
        .length;

    return BackupInfo(
      schemaVersion: (data['schemaVersion'] as int?) ?? 0,
      exportedAt: (data['exportedAt'] as String?) ?? '',
      plantCount: plants.length,
      logCount: validLogs,
      logCountAll: logs.length,
      photoCount: photoCount,
      activeCount: active,
      archivedCount: archived,
      deletedCount: deleted,
      activeIds: activeIds,
      archivedIds: archivedIds,
      deletedIds: deletedIds,
      data: data,
      archiveBytes: bytes,
    );
  }

  /// 用备份覆盖本机数据。会先把旧的清空。
  ///
  /// [includeActive] / [includeArchived] / [includeDeleted] 决定导入哪些花：
  /// 只有被选中的花，连同它的周期、记录、提醒、照片才会进来。
  Future<void> restore(
    BackupInfo info, {
    bool includeActive = true,
    bool includeArchived = true,
    bool includeDeleted = true,
  }) async {
    final db = await AppDatabase.open();
    final archive = ZipDecoder().decodeBytes(info.archiveBytes);

    // 1. 选出要导入的花
    final keepIds = <String>{
      if (includeActive) ...info.activeIds,
      if (includeArchived) ...info.archivedIds,
      if (includeDeleted) ...info.deletedIds,
    };

    List<Object?> filterByPlant(String table) {
      final rows = (info.data[table] as List?) ?? const [];
      return rows.where((r) {
        final row = r as Map;
        final pid = row['plant_id'];
        // 没有 plant_id 的表（如 species_template）按全量处理
        if (pid == null) return true;
        // 养护记录是物理删除，旧备份里残留的 'Y' 行不再导入
        if (table == 'care_log' && row['deleted_flag'] == 'Y') return false;
        return keepIds.contains(pid);
      }).toList();
    }

    // 每张表最终要写回的行
    final payload = <String, List<Object?>>{
      for (final t in _tables)
        t: t == 'plant'
            ? ((info.data[t] as List?) ?? const [])
                  .where((r) => keepIds.contains((r as Map)['id']))
                  .toList()
            : (t == 'care_schedule' ||
                  t == 'care_log' ||
                  t == 'photo' ||
                  t == 'plant_reminder' ||
                  t == 'care_task')
            ? filterByPlant(t)
            : ((info.data[t] as List?) ?? const []).toList(),
    };

    // 只有选中花名下的照片才解压
    final keepPaths = <String>{
      for (final row in payload['photo']!)
        (row as Map)['storage_path'] as String,
    };
    final keepThumbs = <String>{
      for (final row in payload['photo']!)
        if ((row as Map)['thumb_path'] != null) (row)['thumb_path'] as String,
    };
    final root = await PhotoStorage.rootPath();
    final docs = await getApplicationDocumentsDirectory();
    final tmpPhotos = Directory('${root}_importing');
    final tmpThumbs = Directory(p.join(docs.path, 'thumbs_importing'));

    // 第二步：先把照片和缩略图解到临时目录。
    // 这一步失败的话现有数据一动不动，用户可以重试。
    try {
      if (await tmpPhotos.exists()) await tmpPhotos.delete(recursive: true);
      await tmpPhotos.create(recursive: true);
      if (await tmpThumbs.exists()) await tmpThumbs.delete(recursive: true);
      await tmpThumbs.create(recursive: true);

      for (final f in archive) {
        if (!f.isFile) continue;
        if (f.name.startsWith('photos/')) {
          final rel = f.name.substring('photos/'.length);
          if (!keepPaths.contains(rel)) continue;
          final t = File(p.join(tmpPhotos.path, rel));
          await t.parent.create(recursive: true);
          await t.writeAsBytes(f.content as List<int>);
        } else if (f.name.startsWith('thumbs/')) {
          final rel = f.name.substring('thumbs/'.length);
          if (!keepThumbs.contains('thumbs/$rel') &&
              !keepThumbs.contains(rel)) {
            continue;
          }
          final t = File(p.join(tmpThumbs.path, rel));
          await t.parent.create(recursive: true);
          await t.writeAsBytes(f.content as List<int>);
        }
      }
    } catch (e) {
      if (await tmpPhotos.exists()) await tmpPhotos.delete(recursive: true);
      if (await tmpThumbs.exists()) await tmpThumbs.delete(recursive: true);
      rethrow;
    }

    // 第三步：数据库覆盖（事务，失败自动回滚）
    await db.transaction((txn) async {
      for (final table in _tables.reversed) {
        await txn.delete(table);
      }
      for (final table in _tables) {
        for (final row in payload[table]!) {
          await txn.insert(
            table,
            Map<String, Object?>.from(row as Map),
            conflictAlgorithm: ConflictAlgorithm.replace,
          );
        }
      }
    });

    // 第四步：临时目录替换到位（两次改名，几乎不会失败）
    try {
      final photoDir = Directory(root);
      if (await photoDir.exists()) await photoDir.delete(recursive: true);
      await tmpPhotos.rename(root);

      final thumbDir = Directory(p.join(docs.path, 'thumbs'));
      if (await thumbDir.exists()) await thumbDir.delete(recursive: true);
      await tmpThumbs.rename(thumbDir.path);
    } catch (e) {
      if (await tmpPhotos.exists()) await tmpPhotos.delete(recursive: true);
      if (await tmpThumbs.exists()) await tmpThumbs.delete(recursive: true);
      rethrow;
    }

    await PhotoStorage.scan([for (final rel in keepPaths) p.join(root, rel)]);
  }

  /// 导出位置：优先公共 Download，退回应用文档目录
  Future<Directory> _exportDir() async {
    try {
      final ext = await _externalRoot();
      if (ext != null) {
        final dir = Directory(p.join(ext, 'Download', 'flowerhome'));
        if (!await dir.exists()) await dir.create(recursive: true);
        return dir;
      }
    } catch (_) {}
    final docs = await _docsDir();
    return docs;
  }

  Future<String?> _externalRoot() async {
    // /storage/emulated/0/Android/data/<pkg>/files -> /storage/emulated/0
    try {
      final root = await PhotoStorage.rootPath(); // .../Pictures/flowerHome
      final volume = root.split('${p.separator}Pictures${p.separator}').first;
      return volume;
    } catch (_) {
      return null;
    }
  }

  Future<Directory> _docsDir() async {
    final dir = Directory(p.join((await PhotoStorage.rootPath()), '..', '..'));
    return dir;
  }
}

/// 备份包的信息，导入前给用户看一眼
class BackupInfo {
  final int schemaVersion;
  final String exportedAt;
  final int plantCount;

  /// 有效记录数（不含已删除的）
  final int logCount;

  /// 记录总数（含已删除的）
  final int logCountAll;

  final int photoCount;

  final int activeCount;
  final int archivedCount;
  final int deletedCount;

  final Set<String> activeIds;
  final Set<String> archivedIds;
  final Set<String> deletedIds;

  final Map<String, dynamic> data;
  final List<int> archiveBytes;

  const BackupInfo({
    required this.schemaVersion,
    required this.exportedAt,
    required this.plantCount,
    required this.logCount,
    required this.logCountAll,
    required this.photoCount,
    required this.activeCount,
    required this.archivedCount,
    required this.deletedCount,
    required this.activeIds,
    required this.archivedIds,
    required this.deletedIds,
    required this.data,
    required this.archiveBytes,
  });
}
