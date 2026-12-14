import 'package:material_ui/material_ui.dart';

import '../data/models/species_template.dart';
import '../data/repos/plant_repo.dart';
import '../data/repos/template_repo.dart';
import '../data/services/reminder_service.dart';
import 'widgets/wheel_time_picker.dart';

/// 新增花株。
///
/// 必填只有名称和培养方式，其余可以留空、由品种模板预填。
/// 同一页里也能把档案信息、提醒时间、额外的养护类型一次配好。
class AddPlantPage extends StatefulWidget {
  const AddPlantPage({super.key});

  @override
  State<AddPlantPage> createState() => _AddPlantPageState();
}

class _AddPlantPageState extends State<AddPlantPage> {
  static const _green = Color(0xFF2E7D5B);

  final _nameCtrl = TextEditingController();
  final _intervalCtrl = TextEditingController();
  final _noteCtrl = TextEditingController();
  final _descCtrl = TextEditingController();

  List<SpeciesTemplate> _templates = [];
  SpeciesTemplate? _selectedTemplate;
  String _medium = 'soil';
  String? _locationId = 'living';

  // 档案信息（不填就用模板里的）
  String? _lightPref;
  String? _waterPref;
  int _toxicity = 0;

  // 提醒时间，可以加多条
  final List<TimeOfDay> _reminders = [];

  // 额外养护类型：taskType -> 间隔天数
  final Map<String, int> _extraSchedules = {};

  bool _saving = false;
  String? _error;

  static const _locations = <String, String>{
    'living': '客厅',
    'bedroom': '卧室',
    'study': '书房',
    'balcony': '阳台',
    'bathroom': '卫生间',
    'kitchen': '厨房',
    'office': '办公室',
  };

  static const _lights = <String, String>{
    'strong': '强光',
    'medium': '散射光',
    'low': '耐阴',
  };

  static const _waters = <String, String>{
    'dry_before_water': '见干见湿',
    'keep_moist': '保持湿润',
    'drought_tolerant': '耐旱',
  };

  /// 0 无毒 / 1 对宠物有毒 / 2 对儿童有毒 / 3 两者皆有毒 / 4 有毒
  static const _toxicityLabels = <int, String>{
    0: '无毒',
    1: '对宠物有毒',
    2: '对儿童有毒',
    3: '两者皆有毒',
    4: '有毒',
  };

  /// 可额外勾选的养护类型和默认间隔
  static const _extraOptions = <String, int>{
    'mist': 7,
    'prune': 30,
    'rotate': 15,
    'pest_check': 30,
  };

  static const _extraLabels = <String, String>{
    'mist': '叶面喷雾',
    'prune': '修剪',
    'rotate': '转盆',
    'pest_check': '病虫害检查',
  };

  @override
  void initState() {
    super.initState();
    _loadTemplates();
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _intervalCtrl.dispose();
    _noteCtrl.dispose();
    _descCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadTemplates() async {
    final list = await TemplateRepo.instance.all();
    if (!mounted) return;
    setState(() => _templates = list);
  }

  void _applyTemplate(SpeciesTemplate? t) {
    setState(() {
      _selectedTemplate = t;
      if (t != null) {
        _lightPref = t.lightPref;
        _waterPref = t.waterPref;
      }
      final days = t?.defaultInterval(_medium);
      if (days != null) _intervalCtrl.text = '$days';
    });
  }

  void _changeMedium(String medium) {
    setState(() {
      _medium = medium;
      final days = _selectedTemplate?.defaultInterval(medium);
      if (days != null) _intervalCtrl.text = '$days';
    });
  }

  Future<void> _addReminder() async {
    final picked = await showWheelTimePicker(
      context: context,
      initialTime: const TimeOfDay(hour: 10, minute: 0),
      title: '几点提醒',
    );
    if (picked == null) return;
    if (_reminders.any(
      (r) => r.hour == picked.hour && r.minute == picked.minute,
    )) {
      return;
    }
    setState(() => _reminders.add(picked));
  }

  Future<void> _save() async {
    final name = _nameCtrl.text.trim();
    if (name.isEmpty) {
      setState(() => _error = '请填写花株名称');
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });

    try {
      await PlantRepo.instance.create(
        name: name,
        medium: _medium,
        template: _selectedTemplate,
        locationId: _locationId,
        waterIntervalDays: int.tryParse(_intervalCtrl.text.trim()),
        note: _noteCtrl.text.trim().isEmpty ? null : _noteCtrl.text.trim(),
        lightPref: _lightPref,
        waterPref: _waterPref,
        toxicity: _toxicity,
        description: _descCtrl.text.trim().isEmpty
            ? null
            : _descCtrl.text.trim(),
        reminders: [
          for (final r in _reminders) (hour: r.hour, minute: r.minute),
        ],
        extraSchedules: [
          for (final e in _extraSchedules.entries)
            (taskType: e.key, intervalDays: e.value),
        ],
      );
      // 新加了提醒时间，排期要跟着更新
      if (_reminders.isNotEmpty) {
        await ReminderService.instance.reschedule();
      }
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = '保存失败：$e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF7FAF8),
      appBar: AppBar(
        title: const Text('添加花株'),
        backgroundColor: _green,
        foregroundColor: Colors.white,
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _label('花株名称', required: true),
          TextField(
            controller: _nameCtrl,
            autofocus: true,
            decoration: _decoration('例如：客厅绿萝'),
            maxLength: 30,
          ),

          const SizedBox(height: 8),
          _label('品种模板', hint: '选一个会自动填入习性与间隔'),
          DropdownButtonFormField<SpeciesTemplate?>(
            initialValue: _selectedTemplate,
            isExpanded: true,
            decoration: _decoration('可不选'),
            items: [
              const DropdownMenuItem<SpeciesTemplate?>(
                value: null,
                child: Text('不套用模板'),
              ),
              for (final t in _templates)
                DropdownMenuItem<SpeciesTemplate?>(
                  value: t,
                  child: Text(
                    t.alias == null ? t.name : '${t.name}（${t.alias}）',
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
            ],
            onChanged: _applyTemplate,
          ),

          const SizedBox(height: 20),
          _label('培养方式', required: true),
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'soil', label: Text('土培')),
              ButtonSegment(value: 'hydro', label: Text('水培')),
            ],
            selected: {_medium},
            onSelectionChanged: (s) => _changeMedium(s.first),
            style: SegmentedButton.styleFrom(
              selectedBackgroundColor: _green,
              selectedForegroundColor: Colors.white,
            ),
          ),

          const SizedBox(height: 20),
          _label('位置'),
          DropdownButtonFormField<String>(
            initialValue: _locationId,
            decoration: _decoration('选择摆放位置'),
            items: [
              for (final e in _locations.entries)
                DropdownMenuItem(value: e.key, child: Text(e.value)),
            ],
            onChanged: (v) => setState(() => _locationId = v),
          ),

          const SizedBox(height: 20),
          _label(_medium == 'hydro' ? '换水间隔' : '浇水间隔', hint: '1 到 365 天'),
          TextField(
            controller: _intervalCtrl,
            keyboardType: TextInputType.number,
            decoration: _decoration('例如：7').copyWith(suffixText: '天'),
          ),

          if (_selectedTemplate != null) ...[
            const SizedBox(height: 20),
            _templateInfo(_selectedTemplate!),
          ],

          const SizedBox(height: 28),
          _sectionTitle('档案信息'),
          const SizedBox(height: 12),
          _label('光照偏好'),
          DropdownButtonFormField<String?>(
            initialValue: _lightPref,
            decoration: _decoration('可不选'),
            items: [
              const DropdownMenuItem<String?>(value: null, child: Text('未设置')),
              for (final e in _lights.entries)
                DropdownMenuItem<String?>(value: e.key, child: Text(e.value)),
            ],
            onChanged: (v) => setState(() => _lightPref = v),
          ),

          const SizedBox(height: 16),
          _label('浇水偏好'),
          DropdownButtonFormField<String?>(
            initialValue: _waterPref,
            decoration: _decoration('可不选'),
            items: [
              const DropdownMenuItem<String?>(value: null, child: Text('未设置')),
              for (final e in _waters.entries)
                DropdownMenuItem<String?>(value: e.key, child: Text(e.value)),
            ],
            onChanged: (v) => setState(() => _waterPref = v),
          ),

          const SizedBox(height: 16),
          _label('毒性'),
          DropdownButtonFormField<int>(
            initialValue: _toxicity,
            decoration: _decoration('选择'),
            items: [
              for (final e in _toxicityLabels.entries)
                DropdownMenuItem(value: e.key, child: Text(e.value)),
            ],
            onChanged: (v) => setState(() => _toxicity = v ?? 0),
          ),

          const SizedBox(height: 16),
          _label('备注'),
          TextField(
            controller: _noteCtrl,
            maxLines: 2,
            decoration: _decoration('比如放在阳台东侧'),
          ),

          const SizedBox(height: 28),
          _sectionTitle('提醒时间'),
          const SizedBox(height: 8),
          if (_reminders.isEmpty)
            const Text(
              '没有单独设置的话，跟随默认时间 10:00 提醒',
              style: TextStyle(fontSize: 12, color: Colors.black45),
            )
          else
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final r in _reminders)
                  Container(
                    padding: const EdgeInsets.fromLTRB(10, 6, 4, 6),
                    decoration: BoxDecoration(
                      color: _green.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          '${r.hour.toString().padLeft(2, '0')}:'
                          '${r.minute.toString().padLeft(2, '0')}',
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: _green,
                          ),
                        ),
                        const SizedBox(width: 2),
                        GestureDetector(
                          onTap: () => setState(() => _reminders.remove(r)),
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
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: _addReminder,
              icon: const Icon(Icons.add, size: 16),
              label: const Text('添加时间'),
              style: TextButton.styleFrom(
                foregroundColor: _green,
                padding: EdgeInsets.zero,
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
            ),
          ),

          const SizedBox(height: 28),
          _sectionTitle('养护类型'),
          const SizedBox(height: 4),
          const Text(
            '浇水和换水会按培养方式自动建，生长记录默认 15 天。下面可以再勾几个。',
            style: TextStyle(fontSize: 12, color: Colors.black45),
          ),
          const SizedBox(height: 8),
          for (final e in _extraOptions.entries)
            CheckboxListTile(
              value: _extraSchedules.containsKey(e.key),
              onChanged: (v) => setState(() {
                if (v == true) {
                  _extraSchedules[e.key] = e.value;
                } else {
                  _extraSchedules.remove(e.key);
                }
              }),
              dense: true,
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              title: Text(
                '${_extraLabels[e.key]}  每 ${_extraSchedules[e.key] ?? e.value} 天',
                style: const TextStyle(fontSize: 13),
              ),
            ),

          if (_error != null) ...[
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFFFDECEA),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                _error!,
                style: const TextStyle(color: Color(0xFFB3261E)),
              ),
            ),
          ],

          const SizedBox(height: 32),
          FilledButton(
            onPressed: _saving ? null : _save,
            style: FilledButton.styleFrom(
              backgroundColor: _green,
              padding: const EdgeInsets.symmetric(vertical: 14),
            ),
            child: _saving
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Text('保存并生成养护计划'),
          ),
          const SizedBox(height: 12),
          const Text(
            '保存后会按培养方式自动生成浇水或换水任务，首次到期为今天。',
            style: TextStyle(fontSize: 12, color: Colors.black45),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 120),
        ],
      ),
    );
  }

  Widget _sectionTitle(String text) {
    return Text(
      text,
      style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
    );
  }

  Widget _templateInfo(SpeciesTemplate t) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _green.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: _green.withValues(alpha: 0.15)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${t.name} 的习性',
            style: const TextStyle(fontWeight: FontWeight.w600, color: _green),
          ),
          const SizedBox(height: 8),
          _infoRow('光照', t.lightLabel),
          _infoRow('浇水偏好', t.waterLabel),
          if (t.tempMin != null && t.tempMax != null)
            _infoRow('适宜温度', '${t.tempMin}—${t.tempMax} ℃'),
          if (t.nutrientIntervalDays != null)
            _infoRow('营养液间隔', '${t.nutrientIntervalDays} 天'),
          if (t.tips != null && t.tips!.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                t.tips!,
                style: const TextStyle(fontSize: 12, color: Colors.black54),
              ),
            ),
        ],
      ),
    );
  }

  Widget _infoRow(String k, String v) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          SizedBox(
            width: 76,
            child: Text(
              k,
              style: const TextStyle(fontSize: 12, color: Colors.black45),
            ),
          ),
          Expanded(child: Text(v, style: const TextStyle(fontSize: 12))),
        ],
      ),
    );
  }

  Widget _label(String text, {bool required = false, String? hint}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Text(
            text,
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
          ),
          if (required)
            const Text(' *', style: TextStyle(color: Colors.red, fontSize: 13)),
          if (hint != null) ...[
            const SizedBox(width: 6),
            Text(
              hint,
              style: const TextStyle(fontSize: 11, color: Colors.black45),
            ),
          ],
        ],
      ),
    );
  }

  InputDecoration _decoration(String hint) {
    return InputDecoration(
      hintText: hint,
      filled: true,
      fillColor: Colors.white,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: Color(0xFFE0E6E2)),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: Color(0xFFE0E6E2)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: _green, width: 1.5),
      ),
    );
  }
}
