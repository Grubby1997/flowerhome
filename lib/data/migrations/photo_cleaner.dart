import '../db/app_database.dart';
import '../models/photo.dart';
import '../services/photo_service.dart';

/// 清理"记录还在、文件已经没了"的照片。
///
/// 换过存储格式（webp → jpg）、或者用户手动删了文件之后，照片表里会留下
/// 读不出来的行。启动时扫一遍，把这类记录连同它挂在记录/封面上的引用一起清掉，
/// 避免界面上一堆"照片文件缺失"。
class PhotoCleaner {
  PhotoCleaner._();

  static Future<int> run() async {
    try {
      await AppDatabase.open();
    } catch (_) {
      return 0;
    }

    final db = await AppDatabase.open();
    final rows = await db.query('photo');
    if (rows.isEmpty) return 0;

    var removed = 0;
    for (final row in rows) {
      final photo = Photo.fromMap(row);
      final full = await PhotoService.instance.absoluteFile(photo);
      if (await full.exists()) continue;

      // 原图没了，这条记录没有意义
      await db.update(
        'care_log',
        {'photo_id': null},
        where: 'photo_id = ?',
        whereArgs: [photo.id],
      );
      await db.update(
        'plant',
        {'cover_photo_id': null},
        where: 'cover_photo_id = ?',
        whereArgs: [photo.id],
      );
      await db.delete('photo', where: 'id = ?', whereArgs: [photo.id]);

      // 缩略图残留也清掉
      try {
        final thumb = await PhotoService.instance.absoluteFile(
          photo,
          thumb: true,
        );
        if (await thumb.exists()) await thumb.delete();
      } catch (_) {}

      removed += 1;
    }
    return removed;
  }
}
