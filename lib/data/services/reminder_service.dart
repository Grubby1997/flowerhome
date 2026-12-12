import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../models/care_schedule.dart';
import '../repos/plant_reminder_repo.dart';
import '../repos/plant_repo.dart';
import '../repos/schedule_repo.dart';
import '../repos/setting_repo.dart';

/// 某天要提醒的一项养护
class ReminderItem {
  final String plantId;
  final String plantName;
  final String taskType;

  const ReminderItem({
    required this.plantId,
    required this.plantName,
    required this.taskType,
  });
}

/// 每日养护提醒。
///
/// 做法：每次数据变动（打卡、改周期、增删花株）时，把未来 30 天
/// "哪一天该提醒什么"算好，逐天排成系统闹钟。这样通知内容是精确的，
/// 不依赖后台任务，App 没在跑也能准时弹。
class ReminderService {
  ReminderService._();

  static final instance = ReminderService._();

  /// 往后排多少天
  static const _horizonDays = 30;

  /// 渠道的重要性 / 声音在创建后就改不了，所以加了版本号：
  /// 以后要调声音或响铃方式，改这个后缀重建渠道即可。
  static const _channelId = 'care_reminder_v6';
  static const _channelName = '每日养护提醒';

  /// 历史渠道，启动时清掉，避免系统里堆一堆同名通知分类
  static const _legacyChannelIds = [
    'care_reminder',
    'care_reminder_v2',
    'care_reminder_v3',
    'care_reminder_v4',
    'care_reminder_v5',
  ];

  final _plugin = FlutterLocalNotificationsPlugin();
  bool _ready = false;

  /// 通知被点开时回调，参数是 payload（plant:植物id 或空）
  void Function(String? payload)? onNotificationTap;

  AndroidFlutterLocalNotificationsPlugin? get _android => _plugin
      .resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin
      >();

  /// App 启动时调用一次。
  Future<void> init() async {
    if (_ready) return;
    if (!Platform.isAndroid) {
      _ready = true;
      return;
    }

    tzdata.initializeTimeZones();
    try {
      final name = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(name.identifier));
    } catch (_) {
      // 拿不到时区就退回东八区，国内设备够用
      tz.setLocalLocation(tz.getLocation('Asia/Shanghai'));
    }

    const android = AndroidInitializationSettings('@mipmap/ic_launcher');
    await _plugin.initialize(
      settings: const InitializationSettings(android: android),
      onDidReceiveNotificationResponse: (response) {
        onNotificationTap?.call(response.payload);
      },
    );

    final androidImpl = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();

    // 清掉历史版本的渠道，否则系统通知设置里会堆好几条「养护提醒」
    for (final old in _legacyChannelIds) {
      try {
        await androidImpl?.deleteNotificationChannel(channelId: old);
      } catch (_) {}
    }

    await androidImpl?.createNotificationChannel(
      AndroidNotificationChannel(
        _channelId,
        _channelName,
        description: '每天提醒该浇水、喷雾、换水的花',
        // DEFAULT：有声音和振动，但不弹悬浮横幅（对齐系统里「悬浮通知」关闭）
        importance: Importance.defaultImportance,
        playSound: true,
        // 走媒体音量通道：声音跟着媒体音量走，比铃声音量更响也更易调
        audioAttributesUsage: AudioAttributesUsage.media,
        enableVibration: true,
        vibrationPattern: Int64List.fromList([0, 500, 250, 500]),
      ),
    );

    _ready = true;
  }

  /// 申请通知权限和精确闹钟权限。返回是否拿到了通知权限。
  Future<bool> ensurePermissions() async {
    await init();
    final android = _android;
    if (android == null) return true;

    final granted = await android.requestNotificationsPermission() ?? false;
    if (granted) {
      // 精确闹钟是"能按时弹"的关键，拿不到就退化成不精确
      try {
        await android.requestExactAlarmsPermission();
      } catch (_) {}
    }
    return granted;
  }

  /// 当前是否允许弹通知（不主动申请）。
  Future<bool> hasPermission() async {
    await init();
    final android = _android;
    if (android == null) return true;
    return await android.areNotificationsEnabled() ?? false;
  }

  /// 重新排期未来 30 天的提醒。任何影响到期日的数据变动后都要调。
  Future<void> reschedule() async {
    await init();
    if (!Platform.isAndroid) return;

    await _plugin.cancelAll();

    final enabled = await SettingRepo.instance.getReminderEnabled();
    if (!enabled) return;

    // 没单独设置的花统一用默认时间（10:00），不读存储里可能残留的旧值
    const globalHour = SettingRepo.defaultReminderHour;
    const globalMinute = SettingRepo.defaultReminderMinute;

    // 每盆花自己的提醒时间；没设过的沿用全局时间
    final perPlant = await PlantReminderRepo.instance.allGrouped();

    final plants = await PlantRepo.instance.list();
    // key 是「哪天 + 几点几分 + 哪盆花」，每盆花单独一条通知
    final bySlot =
        <
          ({DateTime day, int hour, int minute, String plantId}),
          List<ReminderItem>
        >{};

    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final horizon = today.add(const Duration(days: _horizonDays));

    for (final plant in plants) {
      try {
        final slots = perPlant[plant.id];
        final times = (slots == null || slots.isEmpty)
            ? [(hour: globalHour, minute: globalMinute)]
            : slots.map((e) => (hour: e.hour, minute: e.minute)).toList();

        final schedules = await ScheduleRepo.instance.byPlant(plant.id);
        for (final s in schedules) {
          if (!s.enabled) continue;
          final due = s.nextDueAt;
          var day = DateTime(due.year, due.month, due.day);

          // 已经逾期的项从今天开始每天提醒一次，直到打卡处理掉——
          // 否则逾期超过几天就彻底不提醒了，等于漏掉。
          if (day.isBefore(today)) day = today;

          while (!day.isAfter(horizon)) {
            for (final t in times) {
              // 每盆花单独一个通知槽，即使时间撞了也不合并
              bySlot
                  .putIfAbsent((
                    day: day,
                    hour: t.hour,
                    minute: t.minute,
                    plantId: plant.id,
                  ), () => [])
                  .add(
                    ReminderItem(
                      plantId: plant.id,
                      plantName: plant.name,
                      taskType: s.taskType,
                    ),
                  );
            }
            day = day.add(const Duration(days: 1));
          }
        }
      } catch (e) {
        // 单盆花出错不能让整批排期中断
        debugPrint('提醒排期失败（${plant.name}）：$e');
      }
    }

    debugPrint('提醒排期：${plants.length} 盆花，${bySlot.length} 个时间点');

    var scheduled = 0;
    var skipped = 0;
    var failed = 0;

    for (final entry in bySlot.entries) {
      final slot = entry.key;
      final day = slot.day;
      final items = entry.value;
      if (items.isEmpty) continue;

      // 这条通知只属于一盆花：标题写花名，正文列它今天要做的事
      final plantName = items.first.plantName;

      // 同一件事只提一次
      final seen = <String>{};
      final taskLabels = <String>[];
      for (final it in items) {
        if (seen.add(it.taskType)) {
          taskLabels.add(TaskTypes.labelOf(it.taskType));
        }
      }
      final body = taskLabels.join('、');

      final when = tz.TZDateTime(
        tz.local,
        day.year,
        day.month,
        day.day,
        slot.hour,
        slot.minute,
      );
      // 已经过去的时刻排不了，直接跳过（不跳过会抛异常刷满日志）
      if (!when.isAfter(tz.TZDateTime.now(tz.local))) {
        skipped += 1;
        continue;
      }

      try {
        await _plugin.zonedSchedule(
          id: _idFor(day, slot.hour, slot.minute, slot.plantId),
          title: '$plantName 该养护了',
          body: body,
          scheduledDate: when,
          notificationDetails: const NotificationDetails(
            android: AndroidNotificationDetails(
              _channelId,
              _channelName,
              channelDescription: '每天提醒该浇水、喷雾、换水的花',
              importance: Importance.defaultImportance,
              priority: Priority.defaultPriority,
              playSound: true,
              enableVibration: true,
              // 锁屏也要显示完整内容，否则只会偷偷躺在通知栏
              visibility: NotificationVisibility.public,
              // 走媒体音量通道，声音更明显，也跟随系统媒体音量
              audioAttributesUsage: AudioAttributesUsage.media,
              styleInformation: BigTextStyleInformation(''),
            ),
          ),
          androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
          // 一条通知只对应一盆花，点开直接进详情
          payload: 'plant:${slot.plantId}',
        );
        scheduled += 1;
      } catch (e) {
        failed += 1;
        debugPrint(
          '排期失败 ${day.month}-${day.day} ${slot.hour}:${slot.minute}：$e',
        );
      }
    }

    debugPrint('排期结果：成功 $scheduled，跳过 $skipped，失败 $failed');
  }

  Future<void> cancelAll() async {
    await init();
    await _plugin.cancelAll();
  }

  /// 通知 id：日 + 时分 + 花株序号，保证同一天同一时刻的不同花是不同通知。
  /// Android 通知 id 是 32 位整数，这里控制在范围内。
  int _idFor(DateTime day, int hour, int minute, String plantId) {
    final slot = hour * 60 + minute; // 0~1439
    final plantKey = plantId.hashCode.abs() % 100; // 0~99
    return day.month * 10000000 + day.day * 100000 + slot * 100 + plantKey;
  }

  /// 立刻发一条，用来验证权限和渠道是否正常
  Future<void> showTest() async {
    await init();
    await _plugin.show(
      id: 999999,
      title: '这是一条测试通知',
      body: '能看到这条说明通知渠道正常，到点会按时提醒',
      notificationDetails: const NotificationDetails(
        android: AndroidNotificationDetails(
          _channelId,
          _channelName,
          importance: Importance.defaultImportance,
          priority: Priority.defaultPriority,
          playSound: true,
          enableVibration: true,
          visibility: NotificationVisibility.public,
          audioAttributesUsage: AudioAttributesUsage.media,
        ),
      ),
    );
  }
}
