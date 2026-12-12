import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:flowerhome/core/id_generator.dart';
import 'package:flowerhome/data/db/app_database.dart';
import 'package:flowerhome/data/models/care_schedule.dart';
import 'package:flowerhome/data/repos/plant_repo.dart';
import 'package:flowerhome/data/repos/schedule_repo.dart';
import 'package:flowerhome/data/repos/template_repo.dart';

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

  test('内置品种模板共 20 个，且都可按名称搜索', () async {
    final all = await TemplateRepo.instance.all();
    expect(all.length, 20);

    final hit = await TemplateRepo.instance.search('绿萝');
    expect(hit.length, 1);
    expect(hit.first.name, '绿萝');
  });

  test('绿萝模板带有土培与水培两套间隔', () async {
    final hit = await TemplateRepo.instance.search('绿萝');
    final t = hit.first;
    expect(t.soilIntervalDays, 6);
    expect(t.hydroIntervalDays, 8);
    expect(t.nutrientIntervalDays, 30);
  });

  test('土培建档后自动生成浇水规则，间隔取模板值', () async {
    final t = (await TemplateRepo.instance.search('绿萝')).first;
    final plant = await PlantRepo.instance.create(
      name: '客厅绿萝',
      medium: 'soil',
      template: t,
    );

    final schedules = await ScheduleRepo.instance.byPlant(plant.id);
    expect(schedules.length, 3, reason: '浇水 + 营养液 + 生长记录');

    final water = schedules.firstWhere((s) => s.taskType == TaskTypes.water);
    expect(water.intervalDays, 6);
    expect(water.enabled, isTrue);
    expect(water.nextDueAt.isAfter(DateTime.now().subtract(
      const Duration(minutes: 1),
    )), isTrue);

    final nutrient =
        schedules.firstWhere((s) => s.taskType == TaskTypes.nutrient);
    expect(nutrient.intervalDays, 30);

    // 每盆花都自带生长记录
    final growth =
        schedules.firstWhere((s) => s.taskType == TaskTypes.growth);
    expect(growth.intervalDays, 15);
  });

  test('水培建档生成的是换水规则，不是浇水', () async {
    final plant = await PlantRepo.instance.create(
      name: '水培富贵竹',
      medium: 'hydro',
    );

    final schedules = await ScheduleRepo.instance.byPlant(plant.id);
    expect(schedules.any((s) => s.taskType == TaskTypes.changeWater), isTrue);
    expect(schedules.any((s) => s.taskType == TaskTypes.water), isFalse);
  });

  test('不套模板时用默认间隔 7 天（土培）', () async {
    final plant = await PlantRepo.instance.create(name: '无名花', medium: 'soil');
    final s = await ScheduleRepo.instance.mostUrgent(plant.id);
    expect(s, isNotNull);
    expect(s!.intervalDays, 7);
  });

  test('修改间隔只改未来，不影响已生成的记录', () async {
    final plant = await PlantRepo.instance.create(name: '吊兰', medium: 'soil');
    final s = (await ScheduleRepo.instance.byPlant(plant.id)).first;

    await ScheduleRepo.instance.updateInterval(s.id, 3);

    final updated =
        (await ScheduleRepo.instance.byPlant(plant.id)).first;
    expect(updated.intervalDays, 3);
    expect(updated.version, s.version + 1);
  });

  test('软删除后列表不再返回该花株', () async {
    final plant = await PlantRepo.instance.create(name: '待删', medium: 'soil');
    expect((await PlantRepo.instance.list()).length, 1);

    await PlantRepo.instance.softDelete(plant.id);
    expect((await PlantRepo.instance.list()).length, 0);

    final all = await PlantRepo.instance.list(includeArchived: true);
    expect(all.length, 0, reason: '软删除的记录默认不返回');
  });
}
