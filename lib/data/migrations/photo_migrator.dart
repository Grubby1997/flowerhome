import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../core/time_utils.dart';
import '../db/app_database.dart';
import '../models/photo.dart';
import '../services/photo_storage.dart';

/// 把早期版本存在应用私有目录里的照片搬到公共目录。
///
/// 只跑一次：搬完把旧文件删掉，数据库里的相对路径同步改成新根下的路径。
/// 任何一张失败都不影响其它张，最多保留旧文件。
class PhotoMigrator {
  PhotoMigrator._();

  static Future<int> run() async {
    try {
      await AppDatabase.open();
    } catch (_) {
      return 0;
    }

    final db = await AppDatabase.open();
    final rows = await db.query('photo', where: "deleted_flag = 'N'");
    if (rows.isEmpty) return 0;

    final docs = await getApplicationDocumentsDirectory();
    final newRoot = await PhotoStorage.rootPath();

    var moved = 0;
    final scanned = <String>[];

    for (final row in rows) {
      final photo = Photo.fromMap(row);

      // 已经是新根下的相对路径就跳过
      final oldFull = File(p.join(docs.path, photo.storagePath));
      if (!await oldFull.exists()) continue;

      final t = TimeUtils.parse(photo.takenAt) ?? DateTime.now();
      final month = '${t.year}${t.month.toString().padLeft(2, '0')}';
      final dir = Directory(p.join(newRoot, photo.plantId, month));
      if (!await dir.exists()) {
        await dir.create(recursive: true);
      }

      final fullName = p.basename(photo.storagePath);
      final thumbName = p.basename(photo.thumbPath);
      final newFullPath = p.join(dir.path, fullName);
      final newThumbPath = p.join(dir.path, thumbName);

      try {
        if (!await File(newFullPath).exists()) {
          await oldFull.copy(newFullPath);
        }
        final oldThumb = File(p.join(docs.path, photo.thumbPath));
        if (await oldThumb.exists() && !await File(newThumbPath).exists()) {
          await oldThumb.copy(newThumbPath);
        }

        await db.update(
          'photo',
          {
            'storage_path': p.relative(newFullPath, from: newRoot),
            'thumb_path': p.relative(newThumbPath, from: docs.path),
          },
          where: 'id = ?',
          whereArgs: [photo.id],
        );

        await oldFull.delete();
        if (await oldThumb.exists()) await oldThumb.delete();
        moved += 1;
        scanned.add(newFullPath);
      } catch (_) {
        // 单张失败留在旧目录，下次启动再试
      }
    }

    if (scanned.isNotEmpty) {
      await PhotoStorage.scan(scanned);
    }
    return moved;
  }
}
