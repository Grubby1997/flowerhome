/// 花株档案。
///
/// 与 plant 表一一对应。字段较多，但都是建表时就定好的，
/// 新增字段需要同步改 schema.dart 与这里。
class Plant {
  final String id;
  final String familyId;
  final String name;
  final String? speciesId;
  final String? locationId;

  /// soil（土培）或 hydro（水培）
  final String medium;

  final String? lightPref;
  final String? waterPref;
  final int? tempMin;
  final int? tempMax;
  final int? humidityMin;
  final int? humidityMax;

  /// 0 无毒，1 对宠物有毒，2 对儿童有毒，3 两者皆有毒，4 有毒
  final int toxicity;

  /// 描述：这盆花是什么、来自哪里、有什么特点
  final String? description;

  /// 注意事项：养护时要特别留意的事，最多 1500 字
  final String? note;

  final String? coverPhotoId;

  /// 首页排序位置，越小越靠前
  final int sortOrder;

  /// active 或 archived
  final String status;
  final int version;
  final String createdAt;
  final String updatedAt;
  final String deletedFlag;

  const Plant({
    required this.id,
    required this.familyId,
    required this.name,
    this.speciesId,
    this.locationId,
    required this.medium,
    this.lightPref,
    this.waterPref,
    this.tempMin,
    this.tempMax,
    this.humidityMin,
    this.humidityMax,
    this.toxicity = 0,
    this.description,
    this.note,
    this.coverPhotoId,
    this.sortOrder = 0,
    this.status = 'active',
    this.version = 1,
    required this.createdAt,
    required this.updatedAt,
    this.deletedFlag = 'N',
  });

  bool get isHydro => medium == 'hydro';

  String get mediumLabel => isHydro ? '水培' : '土培';

  factory Plant.fromMap(Map<String, Object?> m) {
    return Plant(
      id: m['id'] as String,
      familyId: m['family_id'] as String,
      name: m['name'] as String,
      speciesId: m['species_id'] as String?,
      locationId: m['location_id'] as String?,
      medium: m['medium'] as String? ?? 'soil',
      lightPref: m['light_pref'] as String?,
      waterPref: m['water_pref'] as String?,
      tempMin: m['temp_min'] as int?,
      tempMax: m['temp_max'] as int?,
      humidityMin: m['humidity_min'] as int?,
      humidityMax: m['humidity_max'] as int?,
      toxicity: m['toxicity'] as int? ?? 0,
      description: m['description'] as String?,
      note: m['note'] as String?,
      coverPhotoId: m['cover_photo_id'] as String?,
      sortOrder: m['sort_order'] as int? ?? 0,
      status: m['status'] as String? ?? 'active',
      version: m['version'] as int? ?? 1,
      createdAt: m['created_at'] as String,
      updatedAt: m['updated_at'] as String,
      deletedFlag: m['deleted_flag'] as String? ?? 'N',
    );
  }

  Map<String, Object?> toMap() {
    return {
      'id': id,
      'family_id': familyId,
      'name': name,
      'species_id': speciesId,
      'location_id': locationId,
      'medium': medium,
      'light_pref': lightPref,
      'water_pref': waterPref,
      'temp_min': tempMin,
      'temp_max': tempMax,
      'humidity_min': humidityMin,
      'humidity_max': humidityMax,
      'toxicity': toxicity,
      'description': description,
      'note': note,
      'cover_photo_id': coverPhotoId,
      'sort_order': sortOrder,
      'status': status,
      'version': version,
      'created_at': createdAt,
      'updated_at': updatedAt,
      'deleted_flag': deletedFlag,
    };
  }

  /// 注意：copyWith 用 `??` 保留原值，**无法把字段改回 null**。
  /// 需要清空字段的场景（如编辑页把温度删空）请直接构造新对象。
  Plant copyWith({
    String? name,
    String? speciesId,
    String? locationId,
    String? medium,
    String? lightPref,
    String? waterPref,
    int? tempMin,
    int? tempMax,
    int? humidityMin,
    int? humidityMax,
    int? toxicity,
    String? description,
    String? note,
    String? coverPhotoId,
    int? sortOrder,
    String? status,
    int? version,
    String? updatedAt,
    String? deletedFlag,
  }) {
    return Plant(
      id: id,
      familyId: familyId,
      name: name ?? this.name,
      speciesId: speciesId ?? this.speciesId,
      locationId: locationId ?? this.locationId,
      medium: medium ?? this.medium,
      lightPref: lightPref ?? this.lightPref,
      waterPref: waterPref ?? this.waterPref,
      tempMin: tempMin ?? this.tempMin,
      tempMax: tempMax ?? this.tempMax,
      humidityMin: humidityMin ?? this.humidityMin,
      humidityMax: humidityMax ?? this.humidityMax,
      toxicity: toxicity ?? this.toxicity,
      description: description ?? this.description,
      note: note ?? this.note,
      coverPhotoId: coverPhotoId ?? this.coverPhotoId,
      sortOrder: sortOrder ?? this.sortOrder,
      status: status ?? this.status,
      version: version ?? this.version,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      deletedFlag: deletedFlag ?? this.deletedFlag,
    );
  }
}
