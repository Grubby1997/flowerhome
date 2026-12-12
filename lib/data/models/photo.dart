/// 一张养护照片。
///
/// 文件按 `photos/{plant_id}/{yyyyMM}/{时间戳}.webp` 存储，目录只用 id，
/// 不用植物名字——改名、重名、非法字符都不会弄丢路径。
class Photo {
  final String id;
  final String familyId;
  final String plantId;

  /// 关联的养护记录，拍照时还没打卡则为 null，打卡后回填
  final String? logId;

  /// 原图相对路径（相对应用文档目录）
  final String storagePath;

  /// 缩略图相对路径
  final String thumbPath;

  final String takenAt;
  final String uploaderId;
  final int width;
  final int height;
  final int sizeBytes;
  final String? originalName;
  final String? fileHash;

  /// 单机版恒为 ready；V1.5 上云后会有 uploading / failed
  final String status;

  /// 关联养护记录的完成时间。只读，来自 care_log.done_at，不入 photo 表。
  /// 生长照片的排序和分组都以它为准，而不是拍照时刻。
  final String? logDoneAt;

  final String createdAt;
  final String updatedAt;
  final String deletedFlag;

  const Photo({
    required this.id,
    required this.familyId,
    required this.plantId,
    this.logId,
    required this.storagePath,
    required this.thumbPath,
    required this.takenAt,
    required this.uploaderId,
    this.width = 0,
    this.height = 0,
    this.sizeBytes = 0,
    this.originalName,
    this.fileHash,
    this.status = 'ready',
    this.logDoneAt,
    required this.createdAt,
    required this.updatedAt,
    this.deletedFlag = 'N',
  });

  factory Photo.fromMap(Map<String, Object?> m) {
    return Photo(
      id: m['id'] as String,
      familyId: m['family_id'] as String,
      plantId: m['plant_id'] as String,
      logId: m['log_id'] as String?,
      storagePath: m['storage_path'] as String,
      thumbPath: m['thumb_path'] as String,
      takenAt: m['taken_at'] as String,
      uploaderId: m['uploader_id'] as String,
      width: m['width'] as int? ?? 0,
      height: m['height'] as int? ?? 0,
      sizeBytes: m['size_bytes'] as int? ?? 0,
      originalName: m['original_name'] as String?,
      fileHash: m['file_hash'] as String?,
      status: m['status'] as String? ?? 'ready',
      logDoneAt: m['log_done_at'] as String?,
      createdAt: m['created_at'] as String,
      updatedAt: m['updated_at'] as String,
      deletedFlag: m['deleted_flag'] as String? ?? 'N',
    );
  }

  Map<String, Object?> toMap() {
    return {
      'id': id,
      'family_id': familyId,
      'plant_id': plantId,
      'log_id': logId,
      'storage_path': storagePath,
      'thumb_path': thumbPath,
      'taken_at': takenAt,
      'uploader_id': uploaderId,
      'width': width,
      'height': height,
      'size_bytes': sizeBytes,
      'original_name': originalName,
      'file_hash': fileHash,
      'status': status,
      'created_at': createdAt,
      'updated_at': updatedAt,
      'deleted_flag': deletedFlag,
    };
  }

  Photo copyWith({String? logId, String? updatedAt}) {
    return Photo(
      id: id,
      familyId: familyId,
      plantId: plantId,
      logId: logId ?? this.logId,
      storagePath: storagePath,
      thumbPath: thumbPath,
      takenAt: takenAt,
      uploaderId: uploaderId,
      width: width,
      height: height,
      sizeBytes: sizeBytes,
      originalName: originalName,
      fileHash: fileHash,
      status: status,
      logDoneAt: logDoneAt,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      deletedFlag: deletedFlag,
    );
  }

  /// 大小展示：320 KB / 1.2 MB
  String get sizeLabel {
    if (sizeBytes < 1024) return '$sizeBytes B';
    if (sizeBytes < 1024 * 1024) {
      return '${(sizeBytes / 1024).round()} KB';
    }
    return '${(sizeBytes / 1024 / 1024).toStringAsFixed(1)} MB';
  }
}
