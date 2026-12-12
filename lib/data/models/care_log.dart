/// 养护记录：一次真实发生的操作。
///
/// 与 care_schedule 的区别：规则说"每 6 天浇水"，记录说"12 月 2 日 14:30
/// 浇了 200ml"。记录是数据资产，规则可以改，记录不能丢。
class CareLog {
  final String id;
  final String familyId;
  final String plantId;

  /// 关联的任务实例，单机版直接打卡时为 null
  final String? taskId;

  /// 与 CareSchedule.taskType 一致
  final String taskType;

  /// 实际完成时间
  final String doneAt;

  /// 谁做的，单机版固定 '0001'
  final String memberId;

  /// 用量数值（如 200），可空
  final double? amountValue;

  /// 用量单位（ml / L / 滴 / 次）
  final String? amountUnit;

  /// 稀释比例（如 1:1000）
  final String? dilution;

  final String? note;
  final String? photoId;
  final bool isBackfill;
  final String? clientOpId;
  final String createdAt;
  final String deletedFlag;

  const CareLog({
    required this.id,
    required this.familyId,
    required this.plantId,
    this.taskId,
    required this.taskType,
    required this.doneAt,
    required this.memberId,
    this.amountValue,
    this.amountUnit,
    this.dilution,
    this.note,
    this.photoId,
    this.isBackfill = false,
    this.clientOpId,
    required this.createdAt,
    this.deletedFlag = 'N',
  });

  factory CareLog.fromMap(Map<String, Object?> m) {
    return CareLog(
      id: m['id'] as String,
      familyId: m['family_id'] as String,
      plantId: m['plant_id'] as String,
      taskId: m['task_id'] as String?,
      taskType: m['task_type'] as String,
      doneAt: m['done_at'] as String,
      memberId: m['member_id'] as String? ?? '0001',
      amountValue: (m['amount_value'] as num?)?.toDouble(),
      amountUnit: m['amount_unit'] as String?,
      dilution: m['dilution'] as String?,
      note: m['note'] as String?,
      photoId: m['photo_id'] as String?,
      isBackfill: (m['is_backfill'] as int? ?? 0) == 1,
      clientOpId: m['client_op_id'] as String?,
      createdAt: m['created_at'] as String,
      deletedFlag: m['deleted_flag'] as String? ?? 'N',
    );
  }

  Map<String, Object?> toMap() {
    return {
      'id': id,
      'family_id': familyId,
      'plant_id': plantId,
      'task_id': taskId,
      'task_type': taskType,
      'done_at': doneAt,
      'member_id': memberId,
      'amount_value': amountValue,
      'amount_unit': amountUnit,
      'dilution': dilution,
      'note': note,
      'photo_id': photoId,
      'is_backfill': isBackfill ? 1 : 0,
      'client_op_id': clientOpId,
      'created_at': createdAt,
      'deleted_flag': deletedFlag,
    };
  }

  /// 用量展示：200 ml / 1 次
  String? get amountLabel {
    if (amountValue == null) return null;
    final v = amountValue!;
    final num = v == v.roundToDouble() ? v.toInt().toString() : v.toString();
    return '$num${amountUnit ?? ''}';
  }
}
