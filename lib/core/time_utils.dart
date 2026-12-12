/// 时间格式化工具。
///
/// 单机版统一用本地时间的 ISO 字符串（不带时区后缀），
/// 便于按字典序排序，也便于直接展示。
class TimeUtils {
  TimeUtils._();

  static String _p2(int n) => n.toString().padLeft(2, '0');

  /// 2026-12-02T01:30:00
  static String iso(DateTime t) =>
      '${t.year}-${_p2(t.month)}-${_p2(t.day)}'
      'T${_p2(t.hour)}:${_p2(t.minute)}:${_p2(t.second)}';

  static String nowIso() => iso(DateTime.now());

  /// 2026-12-02 01:30
  static String display(DateTime t) =>
      '${t.year}-${_p2(t.month)}-${_p2(t.day)} '
      '${_p2(t.hour)}:${_p2(t.minute)}';

  /// 2026-12-02
  static String date(DateTime t) => '${t.year}-${_p2(t.month)}-${_p2(t.day)}';

  /// 把"还有 3 天 / 今天 / 已逾期 2 天"转成展示文案。
  static String countdown(int days) {
    if (days > 0) return '还有 $days 天';
    if (days == 0) return '今天';
    return '已逾期 ${-days} 天';
  }

  /// 解析 ISO 字符串，失败返回 null。
  static DateTime? parse(String? s) {
    if (s == null || s.isEmpty) return null;
    return DateTime.tryParse(s);
  }

  /// 两个时间相差的自然日数（按日期比较，忽略时分秒）。
  static int daysBetween(DateTime from, DateTime to) {
    final a = DateTime(from.year, from.month, from.day);
    final b = DateTime(to.year, to.month, to.day);
    return b.difference(a).inDays;
  }
}
