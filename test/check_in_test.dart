import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:flowerhome/core/id_generator.dart';
import 'package:flowerhome/core/time_utils.dart';
import 'package:flowerhome/data/db/app_database.dart';
import 'package:flowerhome/data/repos/log_repo.dart';
import 'package:flowerhome/data/repos/plant_repo.dart';
import 'package:flowerhome/data/repos/schedule_repo.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() async {
    IdGenerator.resetForTest();
    await AppDatabase.open(overridePath: inMemoryDatabasePath);
  });

  tearDown(() async {
    await AppDatabase.close();
  });

  test('从未打卡时，下次到期就是首次到期（建档当天）', () async {
    final plant = await PlantRepo.instance.create(name: '绿萝', medium: 'soil');
    final s = (await ScheduleRepo.instance.byPlant(plant.id)).first;

    expect(s.lastDoneAt, isNull);
    final first = DateTime.parse(s.firstDueAt);
    expect(s.nextDueAt, first);
  });

  test('打卡写入一条记录，并更新规则的完成时间', () async {
    final plant = await PlantRepo.instance.create(name: '吊兰', medium: 'soil');
    final s = (await ScheduleRepo.instance.byPlant(plant.id)).first;

    final log = await LogRepo.instance.checkIn(
      schedule: s,
      note: '叶子有点干',
      amountValue: 200,
      amountUnit: 'ml',
    );

    expect(log.plantId, plant.id);
    expect(log.taskType, s.taskType);
    expect(log.memberId, '0001');
    expect(log.note, '叶子有点干');
    expect(log.amountLabel, '200ml');

    final updated = (await ScheduleRepo.instance.byPlant(plant.id))
        .firstWhere((e) => e.id == s.id);
    expect(updated.lastDoneAt, isNotNull);
  });

  test('打卡后下次到期往后顺延一个间隔', () async {
    final plant = await PlantRepo.instance.create(name: '龟背竹', medium: 'soil');
    final s = (await ScheduleRepo.instance.byPlant(plant.id)).first;
    final before = s.nextDueAt;

    await LogRepo.instance.checkIn(schedule: s);

    final updated = (await ScheduleRepo.instance.byPlant(plant.id))
        .firstWhere((e) => e.id == s.id);
    final after = updated.nextDueAt;

    expect(after.isAfter(before), isTrue);
    expect(after.difference(before).inDays, s.intervalDays);
  });

  test('连续打卡两次，记录有两条且按时间倒序', () async {
    final plant = await PlantRepo.instance.create(name: '发财树', medium: 'soil');
    final s = (await ScheduleRepo.instance.byPlant(plant.id)).first;

    await LogRepo.instance.checkIn(
        schedule: s, doneAt: DateTime.now().subtract(const Duration(days: 3)));
    await LogRepo.instance.checkIn(schedule: s);

    final logs = await LogRepo.instance.byPlant(plant.id);
    expect(logs.length, 2);
    expect(
      DateTime.parse(logs[0].doneAt)
          .isAfter(DateTime.parse(logs[1].doneAt)),
      isTrue,
    );
    expect(await LogRepo.instance.countByPlant(plant.id), 2);
  });

  test('补录一条旧记录，不会把周期往回倒', () async {
    final plant = await PlantRepo.instance.create(name: '虎皮兰', medium: 'soil');
    final s = (await ScheduleRepo.instance.byPlant(plant.id)).first;

    // 先按今天打卡
    await LogRepo.instance.checkIn(schedule: s);
    final mid = (await ScheduleRepo.instance.byPlant(plant.id))
        .firstWhere((e) => e.id == s.id);
    final afterFirst = mid.lastDoneAt;

    // 再补一条很久以前的
    await LogRepo.instance.checkIn(
      schedule: mid,
      doneAt: DateTime.now().subtract(const Duration(days: 30)),
    );
    final finalRow = (await ScheduleRepo.instance.byPlant(plant.id))
        .firstWhere((e) => e.id == s.id);

    expect(finalRow.lastDoneAt, afterFirst,
        reason: '补录旧记录不应覆盖更近的完成时间');
  });

  test('按养护项查最近一次记录', () async {
    final plant = await PlantRepo.instance.create(name: '白掌', medium: 'hydro');
    final schedules = await ScheduleRepo.instance.byPlant(plant.id);
    final main = schedules.first;

    await LogRepo.instance.checkIn(schedule: main);
    final last = await LogRepo.instance.lastOfSchedule(
      plantId: plant.id,
      taskType: main.taskType,
    );

    expect(last, isNotNull);
    expect(last!.taskType, main.taskType);
  });

  test('删除记录是硬删除，行被移除但下次到期时间不变', () async {
    final plant = await PlantRepo.instance.create(name: '芦荟', medium: 'soil');
    final s = (await ScheduleRepo.instance.byPlant(plant.id)).first;
    final log = await LogRepo.instance.checkIn(schedule: s);

    final beforeDelete = (await ScheduleRepo.instance.byPlant(plant.id))
        .firstWhere((e) => e.id == s.id)
        .lastDoneAt;

    await LogRepo.instance.hardDelete(log.id);

    expect(await LogRepo.instance.countByPlant(plant.id), 0);
    // 硬删除后连原始行都不该存在
    expect(await LogRepo.instance.findById(log.id), isNull);
    final after = (await ScheduleRepo.instance.byPlant(plant.id))
        .firstWhere((e) => e.id == s.id)
        .lastDoneAt;
    expect(after, beforeDelete);
  });

  test('批量硬删除按 id 集合移除记录', () async {
    final plant = await PlantRepo.instance.create(name: '文竹', medium: 'soil');
    final s = (await ScheduleRepo.instance.byPlant(plant.id)).first;

    final a = await LogRepo.instance.checkIn(schedule: s);
    final b = await LogRepo.instance.checkIn(schedule: s);
    final c = await LogRepo.instance.checkIn(schedule: s);
    expect(await LogRepo.instance.countByPlant(plant.id), 3);

    final removed =
        await LogRepo.instance.hardDeleteMany([a.id, c.id]);
    expect(removed, 2);
    expect(await LogRepo.instance.countByPlant(plant.id), 1);
    expect(await LogRepo.instance.findById(b.id), isNotNull);
  });

  test('删除养护项后规则消失，但历史记录保留', () async {
    final plant = await PlantRepo.instance.create(name: '吊兰', medium: 'soil');
    final s = (await ScheduleRepo.instance.byPlant(plant.id)).first;
    await LogRepo.instance.checkIn(schedule: s);

    await ScheduleRepo.instance.delete(s.id);

    final left = await ScheduleRepo.instance.byPlant(plant.id);
    expect(left.any((e) => e.id == s.id), isFalse);
    // 记录不级联删除
    expect(await LogRepo.instance.countByPlant(plant.id), 1);
  });

  test('时间格式化工具的三态', () {
    expect(TimeUtils.countdown(3), '还有 3 天');
    expect(TimeUtils.countdown(0), '今天');
    expect(TimeUtils.countdown(-2), '已逾期 2 天');
  });
}
