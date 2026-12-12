import 'package:flutter_test/flutter_test.dart';

import 'package:flowerhome/core/id_generator.dart';

void main() {
  setUp(() => IdGenerator.resetForTest());

  test('生成 17 位纯数字', () {
    final id = IdGenerator.next();
    expect(id.length, 17);
    expect(RegExp(r'^\d{17}$').hasMatch(id), isTrue);
    expect(IdGenerator.isValid(id), isTrue);
  });

  test('时间前缀为 14 位，序号 3 位', () {
    final id = IdGenerator.next(DateTime(2026, 12, 2, 0, 42, 0));
    expect(id.length, 17);
    expect(id.substring(0, 14), '20261202004200');
    expect(id.substring(14), '001');
  });

  test('同一秒内序号递增', () {
    final t = DateTime(2026, 12, 2, 0, 42, 0);
    expect(IdGenerator.next(t), '20261202004200001');
    expect(IdGenerator.next(t), '20261202004200002');
    expect(IdGenerator.next(t), '20261202004200003');
  });

  test('跨秒后序号重置为 001', () {
    final t1 = DateTime(2026, 12, 2, 0, 42, 0);
    final t2 = DateTime(2026, 12, 2, 0, 42, 1);
    IdGenerator.next(t1);
    IdGenerator.next(t1);
    expect(IdGenerator.next(t2), '20261202004201001');
  });

  test('同一秒超过 999 条时进位到下一秒', () {
    final t = DateTime(2026, 12, 2, 0, 42, 0);
    for (var i = 0; i < 999; i++) {
      IdGenerator.next(t);
    }
    final overflow = IdGenerator.next(t);
    // 第 1000 条落到下一秒的 001
    expect(overflow, '20261202004201001');
  });

  test('字典序等于时间序', () {
    final ids = [
      IdGenerator.next(DateTime(2026, 12, 2, 10, 0, 0)),
      IdGenerator.next(DateTime(2026, 12, 2, 9, 0, 0)),
      IdGenerator.next(DateTime(2026, 11, 30, 23, 59, 59)),
    ];
    ids.sort();
    expect(ids.first.substring(0, 8), '20261130');
    expect(ids.last.substring(0, 8), '20261202');
  });

  test('parseTime 能解析回生成时间', () {
    final t = DateTime(2026, 12, 2, 0, 42, 0);
    final id = IdGenerator.next(t);
    expect(IdGenerator.parseTime(id), t);
    expect(IdGenerator.parseSeq(id), 1);
  });

  test('连续生成的编号严格递增', () {
    final t = DateTime(2026, 12, 2, 0, 42, 0);
    final a = IdGenerator.next(t);
    final b = IdGenerator.next(t);
    final c = IdGenerator.next(t);
    expect(a.compareTo(b) < 0, isTrue);
    expect(b.compareTo(c) < 0, isTrue);
  });

  test('非法编号解析返回 null', () {
    expect(IdGenerator.parseTime('abc'), isNull);
    expect(IdGenerator.parseTime('20261202004201'), isNull);
    expect(IdGenerator.isValid('2026-12-02T00:42:00'), isFalse);
    expect(IdGenerator.isValid('20261202004200001'), isTrue);
  });
}
