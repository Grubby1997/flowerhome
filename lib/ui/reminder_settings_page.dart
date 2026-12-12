import 'package:material_ui/material_ui.dart';
import 'package:permission_handler/permission_handler.dart';

import '../data/models/plant.dart';
import '../data/repos/plant_reminder_repo.dart';
import '../data/repos/plant_repo.dart';
import '../data/repos/setting_repo.dart';
import '../data/services/reminder_service.dart';
import 'widgets/wheel_time_picker.dart';

/// 提醒设置：总开关 + 每盆花的提醒时间。
///
/// 没有单独设置的花沿用默认时间（09:00），也可以在这里给任意一盆加时间。
class ReminderSettingsPage extends StatefulWidget {
  const ReminderSettingsPage({super.key});

  @override
  State<ReminderSettingsPage> createState() => _ReminderSettingsPageState();
}

class _ReminderSettingsPageState extends State<ReminderSettingsPage> {
  static const _green = Color(0xFF2E7D5B);

  bool _enabled = true;
  bool _permitted = true;
  bool _loading = true;
  bool _busy = false;

  List<Plant> _plants = [];
  final Map<String, List<PlantReminder>> _byPlant = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final enabled = await SettingRepo.instance.getReminderEnabled();
    final permitted = await ReminderService.instance.hasPermission();
    final plants = await PlantRepo.instance.list();
    final grouped = await PlantReminderRepo.instance.allGrouped();

    if (!mounted) return;
    setState(() {
      _enabled = enabled;
      _permitted = permitted;
      _plants = plants;
      _byPlant
        ..clear()
        ..addAll(grouped);
      _loading = false;
    });
  }

  Future<void> _toggleEnabled(bool value) async {
    setState(() => _enabled = value);
    await SettingRepo.instance.setReminderEnabled(value);
    if (value) {
      final ok = await ReminderService.instance.ensurePermissions();
      if (!mounted) return;
      setState(() => _permitted = ok);
      if (!ok) {
        _toast('还没有通知权限，提醒不会弹出');
        return;
      }
    }
    await ReminderService.instance.reschedule();
    if (!mounted) return;
    _toast(value ? '已开启提醒' : '已关闭提醒');
  }

  /// 给某盆花加一条提醒时间
  Future<void> _addTime(Plant plant) async {
    final picked = await showWheelTimePicker(
      context: context,
      initialTime: const TimeOfDay(hour: 10, minute: 0),
      title: '${plant.name} 几点提醒',
    );
    if (picked == null) return;

    await PlantReminderRepo.instance.add(
      plantId: plant.id,
      hour: picked.hour,
      minute: picked.minute,
    );
    await ReminderService.instance.reschedule();
    await _load();
    if (!mounted) return;
    _toast(
      '${plant.name} 提醒时间已加 '
      '${picked.hour.toString().padLeft(2, '0')}:'
      '${picked.minute.toString().padLeft(2, '0')}',
    );
  }

  /// 点时间标签直接改时间
  Future<void> _editTime(Plant plant, PlantReminder r) async {
    final picked = await showWheelTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: r.hour, minute: r.minute),
      title: '修改 ${plant.name} 的提醒时间',
    );
    if (picked == null) return;
    if (picked.hour == r.hour && picked.minute == r.minute) return;

    await PlantReminderRepo.instance.update(r.id, picked.hour, picked.minute);
    await ReminderService.instance.reschedule();
    await _load();
    if (!mounted) return;
    final newLabel =
        '${picked.hour.toString().padLeft(2, '0')}:'
        '${picked.minute.toString().padLeft(2, '0')}';
    _toast('${plant.name} 改为 $newLabel 提醒');
  }

  Future<void> _removeTime(Plant plant, PlantReminder r) async {
    await PlantReminderRepo.instance.remove(r.id);
    await ReminderService.instance.reschedule();
    await _load();
    if (!mounted) return;
    _toast('已删除 ${plant.name} 的 ${r.label}');
  }

  void _toast(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF7FAF8),
      appBar: AppBar(
        title: const Text('养护提醒'),
        backgroundColor: _green,
        foregroundColor: Colors.white,
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
              children: [
                _card(
                  child: Row(
                    children: [
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '每天提醒',
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            SizedBox(height: 2),
                            Text(
                              '到期当天提醒，逾期后每天提醒直到打卡',
                              style: TextStyle(
                                fontSize: 11,
                                color: Colors.black45,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Switch(
                        value: _enabled,
                        activeThumbColor: _green,
                        onChanged: _toggleEnabled,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),

                const Padding(
                  padding: EdgeInsets.only(left: 4, bottom: 8),
                  child: Text(
                    '各花株提醒时间',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                  ),
                ),

                if (_plants.isEmpty)
                  _card(
                    child: const Text(
                      '还没有花株',
                      style: TextStyle(fontSize: 12, color: Colors.black45),
                    ),
                  )
                else
                  for (final plant in _plants) ...[
                    _plantCard(plant),
                    const SizedBox(height: 10),
                  ],

                const SizedBox(height: 10),
                if (!_permitted) ...[
                  _card(
                    color: const Color(0xFFFFF4E5),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.notifications_off_outlined,
                          size: 18,
                          color: Color(0xFFEF6C00),
                        ),
                        const SizedBox(width: 8),
                        const Expanded(
                          child: Text(
                            '通知权限没打开，提醒不会弹出',
                            style: TextStyle(
                              fontSize: 12,
                              color: Color(0xFFEF6C00),
                            ),
                          ),
                        ),
                        TextButton(
                          onPressed: _busy ? null : _test,
                          child: const Text(
                            '去开启',
                            style: TextStyle(
                              fontSize: 12,
                              color: Color(0xFFEF6C00),
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                _card(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        '手机设置建议',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 8),
                      _tip('允许「通知」，并把通知设为「重要」或「横幅」'),
                      _tip('通知分类里认准「每日养护提醒」，那是当前在用的一个'),
                      _tip('允许「闹钟和提醒」权限，否则可能延迟几分钟'),
                      _tip('小米/红米：设置里把本应用的「自启动」打开'),
                      _tip('省电策略选「无限制」，避免后台被清理'),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                // 测试按钮跟着列表滚，不占底部固定区
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: _busy ? null : _test,
                    icon: const Icon(
                      Icons.notifications_active_outlined,
                      size: 18,
                    ),
                    label: Text(_busy ? '发送中…' : '发一条测试通知'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: _green,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                  ),
                ),
              ],
            ),
      // 只把「打开系统设置」固定在底部
      bottomNavigationBar: SafeArea(
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 8),
          decoration: const BoxDecoration(
            color: Color(0xFFF7FAF8),
            border: Border(top: BorderSide(color: Color(0xFFE3EAE5))),
          ),
          child: SizedBox(
            width: double.infinity,
            child: TextButton.icon(
              onPressed: () => openAppSettings(),
              icon: const Icon(Icons.settings_outlined, size: 18),
              label: const Text('打开系统通知设置'),
              style: TextButton.styleFrom(
                foregroundColor: Colors.black54,
                padding: const EdgeInsets.symmetric(vertical: 12),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// 一盆花一张卡：花名 + 已有时间标签 + 添加
  Widget _plantCard(Plant plant) {
    final times = _byPlant[plant.id] ?? const <PlantReminder>[];
    final defaultTime =
        '${SettingRepo.defaultReminderHour.toString().padLeft(2, '0')}:'
        '${SettingRepo.defaultReminderMinute.toString().padLeft(2, '0')}';

    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  plant.name,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              TextButton.icon(
                onPressed: _enabled ? () => _addTime(plant) : null,
                icon: const Icon(Icons.add, size: 16),
                label: const Text('添加时间'),
                style: TextButton.styleFrom(
                  foregroundColor: _green,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          if (times.isEmpty)
            Text(
              '未单独设置，默认 $defaultTime 提醒',
              style: const TextStyle(fontSize: 12, color: Colors.black45),
            )
          else
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final r in times)
                  Container(
                    padding: const EdgeInsets.fromLTRB(10, 6, 4, 6),
                    decoration: BoxDecoration(
                      color: _green.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        // 点时间直接改，不用先删再加
                        GestureDetector(
                          onTap: () => _editTime(plant, r),
                          behavior: HitTestBehavior.opaque,
                          child: Text(
                            r.label,
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: _green,
                            ),
                          ),
                        ),
                        const SizedBox(width: 2),
                        GestureDetector(
                          onTap: () => _removeTime(plant, r),
                          behavior: HitTestBehavior.opaque,
                          child: const Padding(
                            padding: EdgeInsets.all(2),
                            child: Icon(
                              Icons.cancel,
                              size: 16,
                              color: Colors.black26,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
        ],
      ),
    );
  }

  Future<void> _test() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final ok = await ReminderService.instance.ensurePermissions();
      if (!mounted) return;
      setState(() => _permitted = ok);
      if (!ok) {
        _toast('通知权限被拒绝了，去系统设置里打开');
        return;
      }
      await ReminderService.instance.showTest();
      if (!mounted) return;
      _toast('已发一条测试通知，下拉通知栏看看');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _tip(String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.only(top: 4),
            child: Icon(Icons.circle, size: 4, color: Colors.black38),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(fontSize: 12, color: Colors.black54),
            ),
          ),
        ],
      ),
    );
  }

  Widget _card({required Widget child, Color? color}) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: color ?? Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE3EAE5)),
      ),
      child: child,
    );
  }
}
