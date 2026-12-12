/// 周期规则。
///
/// 一条规则对应一个养护项（浇水、换水、营养液……）。
/// 下一次到期时间 = last_done_at（或 first_due_at）+ interval_days。
class CareSchedule {
  final String id;
  final String familyId;
  final String plantId;

  /// water / change_water / nutrient / mist / loosen / rotate / prune / clean / pest_check
  final String taskType;

  final bool enabled;
  final int intervalDays;

  /// rolling（滚动制）或 fixed（固定日制）
  final String baseMode;

  final int? fixedWeekday;
  final String firstDueAt;
  final String? lastDoneAt;
  final String windowStart;
  final String windowEnd;
  final int overdueL1Days;
  final int overdueL2Days;
  final String? defaultAssignee;
  final String? seasonIntervalJson;
  final String? note;

  /// 养护类型在详情页的排列顺序，越小越靠前
  final int sortOrder;
  final int version;
  final String createdAt;
  final String updatedAt;
  final String deletedFlag;

  const CareSchedule({
    required this.id,
    required this.familyId,
    required this.plantId,
    required this.taskType,
    this.enabled = true,
    required this.intervalDays,
    this.baseMode = 'rolling',
    this.fixedWeekday,
    required this.firstDueAt,
    this.lastDoneAt,
    this.windowStart = '08:00',
    this.windowEnd = '21:00',
    this.overdueL1Days = 1,
    this.overdueL2Days = 3,
    this.defaultAssignee,
    this.seasonIntervalJson,
    this.note,
    this.sortOrder = 0,
    this.version = 1,
    required this.createdAt,
    required this.updatedAt,
    this.deletedFlag = 'N',
  });

  factory CareSchedule.fromMap(Map<String, Object?> m) {
    return CareSchedule(
      id: m['id'] as String,
      familyId: m['family_id'] as String,
      plantId: m['plant_id'] as String,
      taskType: m['task_type'] as String,
      enabled: (m['enabled'] as int? ?? 1) == 1,
      intervalDays: m['interval_days'] as int,
      baseMode: m['base_mode'] as String? ?? 'rolling',
      fixedWeekday: m['fixed_weekday'] as int?,
      firstDueAt: m['first_due_at'] as String,
      lastDoneAt: m['last_done_at'] as String?,
      windowStart: m['window_start'] as String? ?? '08:00',
      windowEnd: m['window_end'] as String? ?? '21:00',
      overdueL1Days: m['overdue_l1_days'] as int? ?? 1,
      overdueL2Days: m['overdue_l2_days'] as int? ?? 3,
      defaultAssignee: m['default_assignee'] as String?,
      seasonIntervalJson: m['season_interval_json'] as String?,
      note: m['note'] as String?,
      sortOrder: m['sort_order'] as int? ?? 0,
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
      'plant_id': plantId,
      'task_type': taskType,
      'enabled': enabled ? 1 : 0,
      'interval_days': intervalDays,
      'base_mode': baseMode,
      'fixed_weekday': fixedWeekday,
      'first_due_at': firstDueAt,
      'last_done_at': lastDoneAt,
      'window_start': windowStart,
      'window_end': windowEnd,
      'overdue_l1_days': overdueL1Days,
      'overdue_l2_days': overdueL2Days,
      'default_assignee': defaultAssignee,
      'season_interval_json': seasonIntervalJson,
      'note': note,
      'sort_order': sortOrder,
      'version': version,
      'created_at': createdAt,
      'updated_at': updatedAt,
      'deleted_flag': deletedFlag,
    };
  }

  /// 下一次到期时间。
  ///
  /// - 从未打卡：按首次到期时间（建档当天就该做第一次）
  /// - 打过卡：按这次完成时间 + 间隔
  DateTime get nextDueAt {
    final done = DateTime.tryParse(lastDoneAt ?? '');
    if (done != null) {
      return done.add(Duration(days: intervalDays));
    }
    return DateTime.tryParse(firstDueAt) ?? DateTime.now();
  }

  /// 距离下一次到期还有几天（可为负，表示已逾期）。
  int get daysUntilDue {
    final now = DateTime.now();
    final due = nextDueAt;
    return DateTime(
      due.year,
      due.month,
      due.day,
    ).difference(DateTime(now.year, now.month, now.day)).inDays;
  }

  CareSchedule copyWith({
    bool? enabled,
    int? intervalDays,
    String? baseMode,
    String? firstDueAt,
    String? lastDoneAt,
    String? updatedAt,
    int? version,
  }) {
    return CareSchedule(
      id: id,
      familyId: familyId,
      plantId: plantId,
      taskType: taskType,
      enabled: enabled ?? this.enabled,
      intervalDays: intervalDays ?? this.intervalDays,
      baseMode: baseMode ?? this.baseMode,
      fixedWeekday: fixedWeekday,
      firstDueAt: firstDueAt ?? this.firstDueAt,
      lastDoneAt: lastDoneAt ?? this.lastDoneAt,
      windowStart: windowStart,
      windowEnd: windowEnd,
      overdueL1Days: overdueL1Days,
      overdueL2Days: overdueL2Days,
      defaultAssignee: defaultAssignee,
      seasonIntervalJson: seasonIntervalJson,
      note: note,
      version: version ?? this.version,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      deletedFlag: deletedFlag,
    );
  }
}

/// 养护项类型的中文名与默认间隔参考。
class TaskTypes {
  TaskTypes._();

  static const water = 'water';
  static const changeWater = 'change_water';
  static const nutrient = 'nutrient';
  static const mist = 'mist';
  static const loosen = 'loosen';
  static const rotate = 'rotate';
  static const prune = 'prune';
  static const clean = 'clean';
  static const pestCheck = 'pest_check';

  /// 生长记录：唯一允许拍照的养护类型，每盆花默认必有、不可删除
  static const growth = 'growth';

  static const labels = <String, String>{
    water: '浇水',
    changeWater: '换水',
    nutrient: '营养液',
    mist: '叶面喷雾',
    loosen: '松土',
    rotate: '转盆',
    prune: '修剪',
    clean: '叶面清洁',
    pestCheck: '病虫害检查',
    growth: '生长记录',
  };

  /// 土培默认启用项
  static const soilDefaults = <String>[water, nutrient, mist, loosen, rotate];

  /// 水培默认启用项
  static const hydroDefaults = <String>[
    changeWater,
    nutrient,
    mist,
    clean,
    pestCheck,
  ];

  static String labelOf(String type) => labels[type] ?? type;

  static List<String> defaultsFor(String medium) =>
      medium == 'hydro' ? hydroDefaults : soilDefaults;
}
