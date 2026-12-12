import 'package:sqflite/sqflite.dart';

import '../db/app_database.dart';

/// 界面与偏好设置，落在 app_setting 表（key-value）。
///
/// 这些不属于业务数据，不参与将来的家庭同步，每台设备各自保存。
class SettingRepo {
  SettingRepo._();

  static final instance = SettingRepo._();

  static const String homeTitleKey = 'home_title';
  static const String defaultHomeTitle = '花房';

  Future<String> getString(String key, String fallback) async {
    final db = await AppDatabase.open();
    final rows = await db.query(
      'app_setting',
      where: 'key = ?',
      whereArgs: [key],
      limit: 1,
    );
    if (rows.isEmpty) return fallback;
    final v = rows.first['value'] as String?;
    return (v == null || v.trim().isEmpty) ? fallback : v;
  }

  Future<void> setString(String key, String value) async {
    final db = await AppDatabase.open();
    await db.insert('app_setting', {
      'key': key,
      'value': value,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<String> getHomeTitle() => getString(homeTitleKey, defaultHomeTitle);

  Future<void> setHomeTitle(String title) =>
      setString(homeTitleKey, title.trim());

  // ---------------- 提醒 ----------------

  static const String reminderEnabledKey = 'reminder_enabled';
  static const String reminderHourKey = 'reminder_hour';
  static const String reminderMinuteKey = 'reminder_minute';

  /// 没有单独设置时，默认早上 10:00 提醒
  static const int defaultReminderHour = 10;
  static const int defaultReminderMinute = 0;

  Future<bool> getReminderEnabled() async {
    final v = await getString(reminderEnabledKey, '1');
    return v == '1';
  }

  Future<void> setReminderEnabled(bool enabled) =>
      setString(reminderEnabledKey, enabled ? '1' : '0');

  Future<int> getReminderHour() async {
    final v = await getString(reminderHourKey, '$defaultReminderHour');
    final h = int.tryParse(v) ?? defaultReminderHour;
    return h.clamp(0, 23);
  }

  Future<void> setReminderHour(int hour) =>
      setString(reminderHourKey, '${hour.clamp(0, 23)}');

  Future<int> getReminderMinute() async {
    final v = await getString(reminderMinuteKey, '$defaultReminderMinute');
    final m = int.tryParse(v) ?? defaultReminderMinute;
    return m.clamp(0, 59);
  }

  Future<void> setReminderMinute(int minute) =>
      setString(reminderMinuteKey, '${minute.clamp(0, 59)}');

  /// 时间展示成 09:00
  String formatReminderTime(int hour, int minute) =>
      '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';

  // ---------------- 备份 ----------------

  static const String lastBackupKey = 'last_backup_at';

  /// 上次导出的时间点（ISO 字符串），从没导出过返回 null
  Future<String?> getLastBackupAt() async {
    final v = await getString(lastBackupKey, '');
    return v.trim().isEmpty ? null : v;
  }

  Future<void> setLastBackupAt(String iso) => setString(lastBackupKey, iso);
}
