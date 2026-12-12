/// 品种模板。
///
/// 内置模板（is_builtin = 1）全局共享、只读；用户可以把某盆花的配置
/// 另存为家庭模板（is_builtin = 0，带 family_id），V1.5 起可见。
class SpeciesTemplate {
  final String id;
  final String name;
  final String? alias;
  final String? category;

  final String? lightPref;
  final String? waterPref;
  final int? tempMin;
  final int? tempMax;
  final int? humidityMin;
  final int? humidityMax;

  /// 土培默认浇水间隔（天）
  final int? soilIntervalDays;

  /// 水培默认换水间隔（天）
  final int? hydroIntervalDays;

  /// 营养液默认间隔（天）
  final int? nutrientIntervalDays;

  final String? nutrientRatio;
  final String? tips;
  final int isBuiltin;
  final String? familyId;

  const SpeciesTemplate({
    required this.id,
    required this.name,
    this.alias,
    this.category,
    this.lightPref,
    this.waterPref,
    this.tempMin,
    this.tempMax,
    this.humidityMin,
    this.humidityMax,
    this.soilIntervalDays,
    this.hydroIntervalDays,
    this.nutrientIntervalDays,
    this.nutrientRatio,
    this.tips,
    this.isBuiltin = 1,
    this.familyId,
  });

  /// 按培养方式取默认间隔。
  int? defaultInterval(String medium) =>
      medium == 'hydro' ? hydroIntervalDays : soilIntervalDays;

  factory SpeciesTemplate.fromMap(Map<String, Object?> m) {
    return SpeciesTemplate(
      id: m['id'] as String,
      name: m['name'] as String,
      alias: m['alias'] as String?,
      category: m['category'] as String?,
      lightPref: m['light_pref'] as String?,
      waterPref: m['water_pref'] as String?,
      tempMin: m['temp_min'] as int?,
      tempMax: m['temp_max'] as int?,
      humidityMin: m['humidity_min'] as int?,
      humidityMax: m['humidity_max'] as int?,
      soilIntervalDays: m['soil_interval_days'] as int?,
      hydroIntervalDays: m['hydro_interval_days'] as int?,
      nutrientIntervalDays: m['nutrient_interval_days'] as int?,
      nutrientRatio: m['nutrient_ratio'] as String?,
      tips: m['tips'] as String?,
      isBuiltin: m['is_builtin'] as int? ?? 1,
      familyId: m['family_id'] as String?,
    );
  }

  Map<String, Object?> toMap() {
    return {
      'id': id,
      'name': name,
      'alias': alias,
      'category': category,
      'light_pref': lightPref,
      'water_pref': waterPref,
      'temp_min': tempMin,
      'temp_max': tempMax,
      'humidity_min': humidityMin,
      'humidity_max': humidityMax,
      'soil_interval_days': soilIntervalDays,
      'hydro_interval_days': hydroIntervalDays,
      'nutrient_interval_days': nutrientIntervalDays,
      'nutrient_ratio': nutrientRatio,
      'tips': tips,
      'is_builtin': isBuiltin,
      'family_id': familyId,
      'created_at': '',
      'updated_at': '',
      'deleted_flag': 'N',
    };
  }

  String get lightLabel => switch (lightPref) {
    'strong' => '强光',
    'medium' => '散射光',
    'low' => '耐阴',
    _ => '未设置',
  };

  String get waterLabel => switch (waterPref) {
    'dry_before_water' => '见干见湿',
    'keep_moist' => '保持湿润',
    'drought_tolerant' => '耐旱',
    _ => '未设置',
  };
}
