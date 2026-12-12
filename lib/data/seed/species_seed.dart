/// 内置品种模板（20 种常见室内植物）。
///
/// 参数取自需求文档附录 A，是春秋季常见环境下的经验区间，
/// 用户建档后可以逐项修改。数值只作为默认值，不构成专业园艺建议。
///
/// 模板主键同样用 17 位编号，`20260101000000001` 表示"内置模板第 1 条"，
/// 固定不变，便于跨版本引用。
class SpeciesSeed {
  SpeciesSeed._();

  static String _id(int n) => '20260101${n.toString().padLeft(9, '0')}';

  static List<Map<String, Object?>> rows() {
    final list = <Map<String, Object?>>[];
    var n = 1;

    void add({
      required String name,
      String? alias,
      String category = 'foliage',
      String light = 'medium',
      String water = 'dry_before_water',
      int? soil,
      int? hydro,
      int? nutrient,
      String? tips,
      int? tempMin,
      int? tempMax,
      String? ratio,
    }) {
      list.add({
        'id': _id(n++),
        'name': name,
        'alias': alias,
        'category': category,
        'light_pref': light,
        'water_pref': water,
        'temp_min': tempMin ?? 15,
        'temp_max': tempMax ?? 28,
        'soil_interval_days': soil,
        'hydro_interval_days': hydro,
        'nutrient_interval_days': nutrient,
        'nutrient_ratio': ratio,
        'tips': tips,
        'is_builtin': 1,
        'family_id': null,
      });
    }

    add(
      name: '绿萝',
      alias: '黄金葛',
      light: 'medium',
      water: 'dry_before_water',
      soil: 6,
      hydro: 8,
      nutrient: 30,
      tips: '忌强光直射；土干至半干再浇',
      tempMin: 15,
      tempMax: 30,
    );
    add(
      name: '吊兰',
      alias: '挂兰',
      light: 'medium',
      soil: 6,
      hydro: 10,
      nutrient: 30,
      tips: '叶尖干枯多为空气干燥，可适当喷雾',
    );
    add(
      name: '虎皮兰',
      alias: '千岁兰',
      light: 'low',
      water: 'drought_tolerant',
      soil: 17,
      nutrient: 60,
      tips: '极耐旱，宁干勿湿；忌积水',
      tempMin: 15,
      tempMax: 30,
    );
    add(
      name: '龟背竹',
      light: 'medium',
      soil: 7,
      hydro: 12,
      nutrient: 30,
      tips: '喜湿但怕涝；叶面可常喷雾',
      tempMin: 18,
      tempMax: 30,
    );
    add(
      name: '发财树',
      alias: '马拉巴栗',
      light: 'medium',
      water: 'drought_tolerant',
      soil: 12,
      nutrient: 60,
      tips: '怕积水，盆土干透再浇',
      tempMin: 18,
      tempMax: 30,
    );
    add(
      name: '文竹',
      light: 'low',
      water: 'keep_moist',
      soil: 6,
      nutrient: 30,
      tips: '喜湿润，忌闷热与强光',
    );
    add(
      name: '白掌',
      alias: '一帆风顺',
      light: 'low',
      water: 'keep_moist',
      soil: 6,
      hydro: 8,
      nutrient: 30,
      tips: '缺水时叶片明显下垂，是浇水信号',
    );
    add(
      name: '芦荟',
      light: 'strong',
      water: 'drought_tolerant',
      soil: 17,
      nutrient: 60,
      tips: '耐旱，冬季可断水',
      tempMin: 10,
      tempMax: 30,
    );
    add(
      name: '多肉（景天科）',
      alias: '石莲花',
      category: 'succulent',
      light: 'strong',
      water: 'drought_tolerant',
      soil: 12,
      nutrient: 75,
      tips: '休眠期控水；忌叶心积水',
      tempMin: 10,
      tempMax: 28,
    );
    add(
      name: '薄荷',
      category: 'herb',
      light: 'strong',
      water: 'keep_moist',
      soil: 3,
      nutrient: 30,
      tips: '喜水喜光，缺水迅速萎蔫',
    );
    add(
      name: '常春藤',
      light: 'medium',
      soil: 6,
      hydro: 9,
      nutrient: 30,
      tips: '喜凉爽，夏季注意通风',
      tempMin: 10,
      tempMax: 26,
    );
    add(
      name: '君子兰',
      category: 'flower',
      light: 'medium',
      soil: 9,
      nutrient: 38,
      tips: '忌积水；浇水避开心叶',
    );
    add(
      name: '茉莉',
      category: 'flower',
      light: 'strong',
      water: 'keep_moist',
      soil: 3,
      nutrient: 18,
      tips: '喜肥喜光，花后修剪',
      tempMin: 18,
      tempMax: 32,
    );
    add(
      name: '月季',
      alias: '月月红',
      category: 'flower',
      light: 'strong',
      soil: 3,
      nutrient: 15,
      tips: '注意通风，防白粉病',
      tempMin: 15,
      tempMax: 30,
    );
    add(
      name: '蝴蝶兰',
      category: 'flower',
      light: 'medium',
      water: 'dry_before_water',
      soil: 9,
      nutrient: 30,
      tips: '多为水苔栽培，浸盆后沥干',
      tempMin: 18,
      tempMax: 28,
    );
    add(
      name: '富贵竹',
      category: 'hydro',
      light: 'medium',
      water: 'keep_moist',
      hydro: 9,
      nutrient: 30,
      tips: '以水培为主；水位下降及时补水',
    );
    add(
      name: '铜钱草',
      light: 'strong',
      water: 'keep_moist',
      soil: 2,
      hydro: 6,
      nutrient: 15,
      tips: '水培需保持有水，忌缺水',
    );
    add(
      name: '豆瓣绿',
      alias: '椒草',
      light: 'medium',
      soil: 7,
      nutrient: 30,
      tips: '喜湿润，忌强光',
    );
    add(
      name: '栀子花',
      category: 'flower',
      light: 'strong',
      water: 'keep_moist',
      soil: 4,
      nutrient: 30,
      tips: '喜酸性土壤，忌碱化',
      tempMin: 15,
      tempMax: 28,
    );
    add(
      name: '橡皮树',
      light: 'medium',
      soil: 9,
      nutrient: 30,
      tips: '叶片积灰影响光合，定期擦拭',
      tempMin: 15,
      tempMax: 30,
    );

    return list;
  }
}
