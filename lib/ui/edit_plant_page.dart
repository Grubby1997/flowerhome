import 'package:material_ui/material_ui.dart';

import '../core/time_utils.dart';
import '../data/models/plant.dart';
import '../data/repos/plant_repo.dart';
import 'widgets/text_input_dialog.dart';

/// 编辑花株档案。
///
/// 覆盖 plant 表里所有用户可改的字段。位置、光照、浇水偏好都支持自定义文本：
/// 下拉末项选「自定义」，输入后直接存进对应字段。
class EditPlantPage extends StatefulWidget {
  final Plant plant;

  const EditPlantPage({super.key, required this.plant});

  @override
  State<EditPlantPage> createState() => _EditPlantPageState();
}

class _EditPlantPageState extends State<EditPlantPage> {
  static const _green = Color(0xFF2E7D5B);

  /// 下拉里"自定义"的占位值，不会写进数据库。
  static const _customSentinel = '__custom__';

  late final TextEditingController _nameCtrl;
  late final TextEditingController _descCtrl;
  late final TextEditingController _noteCtrl;
  late final TextEditingController _tempMinCtrl;
  late final TextEditingController _tempMaxCtrl;
  late final TextEditingController _humidityMinCtrl;
  late final TextEditingController _humidityMaxCtrl;

  late DateTime _createdAt;
  late String _medium;
  String? _locationId;
  String? _lightPref;
  String? _waterPref;
  int _toxicity = 0;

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

  @override
  void initState() {
    super.initState();
    final p = widget.plant;
    _nameCtrl = TextEditingController(text: p.name);
    _descCtrl = TextEditingController(text: p.description ?? '');
    _noteCtrl = TextEditingController(text: p.note ?? '');
    _tempMinCtrl = TextEditingController(text: p.tempMin?.toString() ?? '');
    _tempMaxCtrl = TextEditingController(text: p.tempMax?.toString() ?? '');
    _humidityMinCtrl = TextEditingController(
      text: p.humidityMin?.toString() ?? '',
    );
    _humidityMaxCtrl = TextEditingController(
      text: p.humidityMax?.toString() ?? '',
    );
    _createdAt = TimeUtils.parse(p.createdAt) ?? DateTime.now();
    _medium = p.medium;
    _locationId = p.locationId;
    _lightPref = p.lightPref;
    _waterPref = p.waterPref;
    _toxicity = p.toxicity;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _descCtrl.dispose();
    _noteCtrl.dispose();
    _tempMinCtrl.dispose();
    _tempMaxCtrl.dispose();
    _humidityMinCtrl.dispose();
    _humidityMaxCtrl.dispose();
    super.dispose();
  }

  int? _intOf(TextEditingController c) {
    final t = c.text.trim();
    if (t.isEmpty) return null;
    return int.tryParse(t);
  }

  Future<void> _save() async {
    final name = _nameCtrl.text.trim();
    if (name.isEmpty) {
      setState(() => _error = '花株名称不能为空');
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });

    try {
      final p = widget.plant;
      // 直接构造而不是 copyWith：copyWith 用 `??` 保留旧值，
      // 用户把温度删空时无法写回 null。
      final updated = Plant(
        id: p.id,
        familyId: p.familyId,
        name: name,
        speciesId: p.speciesId,
        locationId: _locationId,
        medium: _medium,
        lightPref: _lightPref,
        waterPref: _waterPref,
        tempMin: _intOf(_tempMinCtrl),
        tempMax: _intOf(_tempMaxCtrl),
        humidityMin: _intOf(_humidityMinCtrl),
        humidityMax: _intOf(_humidityMaxCtrl),
        toxicity: _toxicity,
        description: _descCtrl.text.trim().isEmpty
            ? null
            : _descCtrl.text.trim(),
        note: _noteCtrl.text.trim().isEmpty ? null : _noteCtrl.text.trim(),
        coverPhotoId: p.coverPhotoId,
        // 排序是首页拖出来的，改档案不能把它冲掉
        sortOrder: p.sortOrder,
        status: p.status,
        version: p.version,
        createdAt: TimeUtils.iso(_createdAt),
        updatedAt: p.updatedAt,
        deletedFlag: p.deletedFlag,
      );
      await PlantRepo.instance.update(updated);

      // 保证主周期项与当前培养方式一致。幂等：重复保存不会产生重复规则，
      // 只是把 water / change_water 纠正成对应的那一个。
      await PlantRepo.instance.syncMediumSchedules(p.id, _medium);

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

  Future<void> _pickCreatedDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _createdAt,
      firstDate: DateTime(2000),
      lastDate: DateTime.now(),
      helpText: '选择建档日期',
      cancelText: '取消',
      confirmText: '确定',
    );
    if (picked == null) return;
    setState(() {
      // 只改日期，时分秒保留原值
      _createdAt = DateTime(
        picked.year,
        picked.month,
        picked.day,
        _createdAt.hour,
        _createdAt.minute,
        _createdAt.second,
      );
    });
  }

  Future<void> _pickCustom(
    String title,
    String? current,
    void Function(String) apply,
  ) async {
    final v = await showTextInputDialog(
      context,
      title: title,
      initialValue: current ?? '',
      hint: '输入自定义名称，最多 20 字',
      maxLength: 20,
      confirmLabel: '使用',
    );
    if (v == null || v.isEmpty) return;
    apply(v);
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF7FAF8),
      appBar: AppBar(
        title: const Text('编辑档案'),
        backgroundColor: _green,
        foregroundColor: Colors.white,
        actions: [
          if (_saving)
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 18),
              child: Center(
                child: SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                ),
              ),
            )
          else
            IconButton(
              onPressed: _save,
              icon: const Icon(Icons.check, size: 26),
              tooltip: '保存',
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
        children: [
          _label('花株名称', required: true),
          TextField(
            controller: _nameCtrl,
            decoration: _decoration('例如：客厅绿萝'),
            maxLength: 30,
          ),

          const SizedBox(height: 8),
          _label('培养方式', required: true),
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'soil', label: Text('土培')),
              ButtonSegment(value: 'hydro', label: Text('水培')),
            ],
            selected: {_medium},
            onSelectionChanged: (s) => setState(() => _medium = s.first),
            style: SegmentedButton.styleFrom(
              selectedBackgroundColor: _green,
              selectedForegroundColor: Colors.white,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            _medium == 'hydro'
                ? '水培：主周期项为「换水」。切换后会在保存时更新周期类型。'
                : '土培：主周期项为「浇水」。切换后会在保存时更新周期类型。',
            style: const TextStyle(fontSize: 11, color: Colors.black45),
          ),

          const SizedBox(height: 20),
          _label('描述', hint: '介绍这盆花的来历、特点，最多 500 字'),
          TextField(
            controller: _descCtrl,
            maxLines: 5,
            maxLength: 500,
            decoration: _decoration('例如：朋友送的开业礼物，已养两年'),
          ),

          const SizedBox(height: 8),
          _label('摆放位置', hint: '可选下拉项，也可自定义'),
          _customDropdown(
            value: _locationId,
            presets: _locations,
            fieldLabel: '位置',
            onChanged: (v) => setState(() => _locationId = v),
          ),

          const SizedBox(height: 20),
          _label('光照偏好', hint: '可选下拉项，也可自定义'),
          _customDropdown(
            value: _lightPref,
            presets: _lights,
            fieldLabel: '光照',
            onChanged: (v) => setState(() => _lightPref = v),
          ),

          const SizedBox(height: 20),
          _label('浇水偏好', hint: '可选下拉项，也可自定义'),
          _customDropdown(
            value: _waterPref,
            presets: _waters,
            fieldLabel: '浇水',
            onChanged: (v) => setState(() => _waterPref = v),
          ),

          const SizedBox(height: 20),
          _label('适宜温度', hint: '单位 ℃，可只填一项，留空表示不限'),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _tempMinCtrl,
                  keyboardType: TextInputType.number,
                  decoration: _decoration('最低'),
                ),
              ),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 10),
                child: Text('—'),
              ),
              Expanded(
                child: TextField(
                  controller: _tempMaxCtrl,
                  keyboardType: TextInputType.number,
                  decoration: _decoration('最高'),
                ),
              ),
            ],
          ),

          const SizedBox(height: 20),
          _label('适宜湿度', hint: '单位 %，可不填'),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _humidityMinCtrl,
                  keyboardType: TextInputType.number,
                  decoration: _decoration('最低'),
                ),
              ),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 10),
                child: Text('—'),
              ),
              Expanded(
                child: TextField(
                  controller: _humidityMaxCtrl,
                  keyboardType: TextInputType.number,
                  decoration: _decoration('最高'),
                ),
              ),
            ],
          ),

          const SizedBox(height: 20),
          _label('毒性提示', hint: '影响家里有宠物或小孩时的摆放'),
          DropdownButtonFormField<int>(
            initialValue: _toxicity,
            decoration: _decoration('选择'),
            items: [
              for (final e in _toxicityLabels.entries)
                DropdownMenuItem<int>(value: e.key, child: Text(e.value)),
            ],
            onChanged: (v) => setState(() => _toxicity = v ?? 0),
          ),

          const SizedBox(height: 20),
          _label('创建时间', hint: '默认建档当天，可改'),
          InkWell(
            onTap: _pickCreatedDate,
            borderRadius: BorderRadius.circular(10),
            child: InputDecorator(
              decoration: _decoration('选择日期'),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      TimeUtils.date(_createdAt),
                      style: const TextStyle(fontSize: 14),
                    ),
                  ),
                  const Icon(
                    Icons.calendar_today_outlined,
                    size: 18,
                    color: Colors.black45,
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 20),
          _label('注意事项', hint: '最多 1500 字'),
          TextField(
            controller: _noteCtrl,
            maxLines: 6,
            maxLength: 1500,
            decoration: _decoration('例如：忌强光直射，土干至半干再浇，冬季控水'),
          ),

          if (_error != null) ...[
            const SizedBox(height: 8),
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

          const SizedBox(height: 100),
        ],
      ),
    );
  }

  /// 可自定义的下拉：预设项 + 「自定义」入口。
  /// 当前值不在预设里时，把它作为一个临时项显示，避免 Dropdown 断言失败。
  Widget _customDropdown({
    required String? value,
    required Map<String, String> presets,
    required String fieldLabel,
    required ValueChanged<String?> onChanged,
  }) {
    final isCustom = value != null && !presets.containsKey(value);

    return DropdownButtonFormField<String>(
      initialValue: value,
      isExpanded: true,
      decoration: _decoration('选择或自定义'),
      items: [
        const DropdownMenuItem<String>(value: '', child: Text('未设置')),
        if (isCustom)
          DropdownMenuItem<String>(value: value, child: Text(value)),
        for (final e in presets.entries)
          DropdownMenuItem<String>(value: e.key, child: Text(e.value)),
        const DropdownMenuItem<String>(
          value: _customSentinel,
          child: Text('自定义…'),
        ),
      ],
      onChanged: (v) async {
        if (v == _customSentinel) {
          await _pickCustom(
            '自定义$fieldLabel',
            isCustom ? value : null,
            (String v) => onChanged(v),
          );
          return;
        }
        onChanged((v == null || v.isEmpty) ? null : v);
      },
    );
  }

  Widget _label(String text, {bool required = false, String? hint}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            text,
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
          ),
          if (required)
            const Text(' *', style: TextStyle(color: Colors.red, fontSize: 13)),
          if (hint != null) ...[
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                hint,
                style: const TextStyle(fontSize: 11, color: Colors.black45),
              ),
            ),
          ],
        ],
      ),
    );
  }

  InputDecoration _decoration(String hint) {
    return InputDecoration(
      hintText: hint,
      // 提示语用浅灰，和用户真正输入的黑字区分开
      hintStyle: const TextStyle(color: Color(0xFFB6BDB8), fontSize: 14),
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
