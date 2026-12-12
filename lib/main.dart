import 'dart:async';

import 'package:material_ui/material_ui.dart';
// material_ui 已重新导出 GlobalMaterialLocalizations，这里只取另外两个，
// 否则同名符号会冲突。
import 'package:flutter_localizations/flutter_localizations.dart'
    hide GlobalMaterialLocalizations;

import 'data/db/app_database.dart';
import 'data/migrations/photo_cleaner.dart';
import 'data/migrations/photo_migrator.dart';
import 'data/services/reminder_service.dart';
import 'ui/home_page.dart';
import 'ui/plant_detail_page.dart';

/// 通知点开时需要在任意位置跳页面，靠这个 key
final navigatorKey = GlobalKey<NavigatorState>();

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  Object? initError;
  try {
    await AppDatabase.open();
    // 启动后的准备工作：搬照片、清失效记录、把未来 30 天的提醒重新排一遍
    unawaited(() async {
      await PhotoMigrator.run();
      await PhotoCleaner.run();
      await ReminderService.instance.init();
      // 点开通知时，只提醒了一盆花就直接进那盆的详情
      ReminderService.instance.onNotificationTap = (payload) {
        if (payload == null || !payload.startsWith('plant:')) return;
        final plantId = payload.substring('plant:'.length);
        if (plantId.isEmpty) return;
        navigatorKey.currentState?.push(
          MaterialPageRoute(builder: (_) => PlantDetailPage(plantId: plantId)),
        );
      };
      await ReminderService.instance.reschedule();
    }());
  } catch (e) {
    initError = e;
  }

  runApp(FlowerHomeApp(initError: initError));
}

class FlowerHomeApp extends StatelessWidget {
  final Object? initError;

  const FlowerHomeApp({super.key, this.initError});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      navigatorKey: navigatorKey,
      title: '养花管理助手',
      debugShowCheckedModeBanner: false,
      // 中文界面：日期选择器、时间格式等系统组件跟随中文
      locale: const Locale('zh', 'CN'),
      supportedLocales: const [
        Locale('zh', 'CN'),
        Locale('zh'),
        Locale('en', 'US'),
      ],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ],
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF2E7D5B),
          brightness: Brightness.light,
        ),
        useMaterial3: true,
      ),
      darkTheme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF2E7D5B),
          brightness: Brightness.dark,
        ),
        useMaterial3: true,
      ),
      home: initError == null
          ? const HomePage()
          : _InitErrorPage(error: initError!),
    );
  }
}

class _InitErrorPage extends StatelessWidget {
  final Object error;

  const _InitErrorPage({required this.error});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('启动失败')),
      body: Padding(
        padding: const EdgeInsets.all(20),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                '数据库初始化失败，请把下面的信息发给开发者：',
                style: TextStyle(fontSize: 15),
              ),
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                color: const Color(0xFFFDECEA),
                child: SelectableText('$error'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
