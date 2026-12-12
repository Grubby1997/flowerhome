/// 17 位时间戳编号生成器。
///
/// 格式：`yyyyMMddHHmmss` + 3 位同秒序号，共 17 位纯数字。
/// 例：`202612020042001` 表示 2026-12-02 00:42:00 这一秒内生成的第 1 条记录。
///
/// 为什么不用 UUID：UUID 不可读、不便人工核对；时间戳编号可直接看出创建时间，
/// 且 17 位定长数字的字典序等于时间序，排序即按创建时间排序。
///
/// 为什么用 TEXT 存储而不是 INTEGER：17 位数字超过 JavaScript 安全整数范围
/// （2^53 ≈ 9.0×10^15），以数字类型经 JSON 传输会静默丢精度。
class IdGenerator {
  IdGenerator._();

  /// 上一次生成时使用的时间戳前缀（14 位）
  static String _lastTs = '';

  /// 当前时间戳前缀下已使用的序号
  static int _seq = 0;

  /// 序号上限，超过后进位到下一秒
  static const int _maxSeq = 999;

  /// 生成一个新的 17 位编号。
  ///
  /// [now] 仅用于测试注入固定时间，正常调用不传。
  static String next([DateTime? now]) {
    final t = now ?? DateTime.now();
    final ts = _formatTs(t);

    if (ts == _lastTs) {
      _seq++;
      if (_seq > _maxSeq) {
        // 同一秒内超过 999 条，进位到下一秒重新开始
        return next(t.add(const Duration(seconds: 1)));
      }
    } else {
      _lastTs = ts;
      _seq = 1;
    }

    return '$ts${_seq.toString().padLeft(3, '0')}';
  }

  /// 从编号中解析出生成时间（取前 14 位）。
  /// 编号格式不合法时返回 null。
  static DateTime? parseTime(String id) {
    if (id.length != 17) return null;
    if (!RegExp(r'^\d{17}$').hasMatch(id)) return null;

    final y = int.parse(id.substring(0, 4));
    final mo = int.parse(id.substring(4, 6));
    final d = int.parse(id.substring(6, 8));
    final h = int.parse(id.substring(8, 10));
    final mi = int.parse(id.substring(10, 12));
    final s = int.parse(id.substring(12, 14));

    if (mo < 1 || mo > 12 || d < 1 || d > 31) return null;
    if (h > 23 || mi > 59 || s > 59) return null;

    return DateTime(y, mo, d, h, mi, s);
  }

  /// 取出 3 位序号。
  static int parseSeq(String id) {
    if (id.length != 17) return 0;
    return int.tryParse(id.substring(14)) ?? 0;
  }

  /// 是否是合法的 17 位编号。
  static bool isValid(String id) => RegExp(r'^\d{17}$').hasMatch(id);

  static String _formatTs(DateTime t) {
    String p(int n, int w) => n.toString().padLeft(w, '0');
    return '${p(t.year, 4)}${p(t.month, 2)}${p(t.day, 2)}'
        '${p(t.hour, 2)}${p(t.minute, 2)}${p(t.second, 2)}';
  }

  /// 仅测试使用：重置内部计数器。
  static void resetForTest() {
    _lastTs = '';
    _seq = 0;
  }
}
