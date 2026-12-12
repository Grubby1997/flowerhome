import 'dart:io';

import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../core/id_generator.dart';
import '../../core/time_utils.dart';
import '../db/app_database.dart';
import '../db/schema.dart';
import '../models/photo.dart';
import '../repos/photo_repo.dart';
import 'photo_storage.dart';

/// 照片的选取、压缩、落盘。
///
/// 原图统一压到长边 1600、质量 82 的 webp；另外存一张 300px 的缩略图。
/// 这样一条打卡照片通常 100–200 KB，一千张也就两百兆以内。
class PhotoService {
  PhotoService._();

  static final instance = PhotoService._();

  final _picker = ImagePicker();

  /// 从相机或相册选一张，压缩保存后写库。
  ///
  /// [logId] 为空表示先拍照、打卡后再回填。
  Future<Photo?> pickAndSave({
    required String plantId,
    ImageSource source = ImageSource.camera,
    String? logId,
  }) async {
    final picked = await _picker.pickImage(
      source: source,
      // 先在系统层降一次尺寸，减少内存占用；精细压缩在后面做
      maxWidth: 3000,
      maxHeight: 3000,
      imageQuality: 95,
    );
    if (picked == null) return null;
    return saveFile(File(picked.path), plantId: plantId, logId: logId);
  }

  /// 压缩并保存一张本地图片文件。
  Future<Photo> saveFile(
    File src, {
    required String plantId,
    String? logId,
    String? originalName,
  }) async {
    final now = DateTime.now();
    final dir = await _monthDir(plantId, now);
    final stamp = _fileStamp(now);

    // 原图进公共相册目录（jpg —— 小米等 ROM 的相册对 webp 支持不稳），
    // 缩略图放应用私有目录，避免污染系统相册。
    final fullPath = p.join(dir.path, '$stamp.jpg');
    final thumbDir = await _thumbDir(plantId, now);
    final thumbPath = p.join(thumbDir.path, '${stamp}_t.jpg');

    final compressed = await FlutterImageCompress.compressAndGetFile(
      src.path,
      fullPath,
      quality: 88,
      minWidth: 1600,
      minHeight: 1600,
      format: CompressFormat.jpeg,
    );
    if (compressed == null) {
      throw Exception('图片压缩失败');
    }

    final thumb = await FlutterImageCompress.compressAndGetFile(
      src.path,
      thumbPath,
      quality: 75,
      minWidth: 300,
      minHeight: 300,
      format: CompressFormat.jpeg,
    );

    final fullFile = File(compressed.path);
    final nowIso = TimeUtils.nowIso();

    // 原图相对公共根，缩略图相对私有根
    final root = await _rootPath();
    final docs = await getApplicationDocumentsDirectory();
    final relFull = p.relative(fullFile.path, from: root);
    final relThumb = p.relative(thumb?.path ?? fullPath, from: docs.path);

    final photo = Photo(
      id: IdGenerator.next(),
      familyId: Schema.localFamilyId,
      plantId: plantId,
      logId: logId,
      storagePath: relFull,
      thumbPath: relThumb,
      takenAt: nowIso,
      uploaderId: Schema.localUserId,
      sizeBytes: await fullFile.length(),
      originalName: originalName ?? p.basename(src.path),
      createdAt: nowIso,
      updatedAt: nowIso,
    );

    await PhotoRepo.instance.insert(photo);

    // 只把原图交给相册，缩略图不该出现在相册里
    await PhotoStorage.scan([fullFile.path]);

    return photo;
  }

  /// 把相对路径还原成绝对文件路径。
  ///
  /// 原图在公共目录，缩略图在应用私有目录，两者根不同。
  Future<File> absoluteFile(Photo photo, {bool thumb = false}) async {
    if (thumb) {
      final docs = await getApplicationDocumentsDirectory();
      return File(p.join(docs.path, photo.thumbPath));
    }
    final root = await _rootPath();
    return File(p.join(root, photo.storagePath));
  }

  /// 删除照片文件（缩略图一起）。数据库行的删除由 PhotoRepo 负责。
  Future<void> deleteFiles(Photo photo) async {
    final root = await _rootPath();
    final docs = await getApplicationDocumentsDirectory();
    final targets = <File>[
      File(p.join(root, photo.storagePath)),
      File(p.join(docs.path, photo.thumbPath)),
    ];
    for (final f in targets) {
      if (await f.exists()) {
        await f.delete();
      }
    }
  }

  Future<String> _rootPath() => PhotoStorage.rootPath();

  Future<Directory> _monthDir(String plantId, DateTime t) async {
    final root = await _rootPath();
    final month = '${t.year}${t.month.toString().padLeft(2, '0')}';
    final dir = Directory(p.join(root, plantId, month));
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  /// 缩略图放应用私有目录，不进系统相册
  Future<Directory> _thumbDir(String plantId, DateTime t) async {
    final docs = await getApplicationDocumentsDirectory();
    final month = '${t.year}${t.month.toString().padLeft(2, '0')}';
    final dir = Directory(p.join(docs.path, 'thumbs', plantId, month));
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  /// 20261208_231530_482，带毫秒，避免连拍重名
  String _fileStamp(DateTime t) {
    String p2(int n) => n.toString().padLeft(2, '0');
    final ms = t.millisecond.toString().padLeft(3, '0');
    return '${t.year}${p2(t.month)}${p2(t.day)}_'
        '${p2(t.hour)}${p2(t.minute)}${p2(t.second)}_$ms';
  }
}

/// 供 PhotoRepo 初始化时复用（避免循环依赖时的空实现）
Future<void> warmUpPhotoDatabase() async {
  await AppDatabase.open();
}
