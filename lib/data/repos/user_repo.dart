import '../db/app_database.dart';
import '../../core/time_utils.dart';

/// 本地用户。
class AppUser {
  final String id;
  final String nameEn;
  final String nameCn;

  const AppUser({required this.id, required this.nameEn, required this.nameCn});

  String get displayName {
    if (nameCn.trim().isNotEmpty) return nameCn;
    if (nameEn.trim().isNotEmpty) return nameEn;
    return id;
  }
}

/// 用户信息读写。
///
/// 单机版只有一个用户（0001 / 程彪），只是记在 app_user 表里，
/// 名字可以自己改，改完打卡记录里的署名会跟着变。
class UserRepo {
  UserRepo._();

  static final instance = UserRepo._();

  /// 本地用户 id（与 Schema.localUserId 一致）
  static const localId = '0001';

  Future<AppUser?> me() async {
    final db = await AppDatabase.open();
    final rows = await db.query(
      'app_user',
      where: 'id = ?',
      whereArgs: [localId],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    final r = rows.first;
    return AppUser(
      id: r['id'] as String,
      nameEn: (r['name_en'] as String?) ?? '',
      nameCn: (r['name_cn'] as String?) ?? '',
    );
  }

  /// 取用户的显示名：优先中文名，其次英文名，都没有就回退 id。
  Future<String> displayName(String userId) async {
    final db = await AppDatabase.open();
    final rows = await db.query(
      'app_user',
      where: 'id = ?',
      whereArgs: [userId],
      limit: 1,
    );
    if (rows.isEmpty) return userId;

    final cn = (rows.first['name_cn'] as String?)?.trim();
    if (cn != null && cn.isNotEmpty) return cn;

    final en = (rows.first['name_en'] as String?)?.trim();
    if (en != null && en.isNotEmpty) return en;

    return userId;
  }

  Future<void> update({required String nameCn, required String nameEn}) async {
    final db = await AppDatabase.open();
    await db.update(
      'app_user',
      {
        'name_cn': nameCn.trim(),
        'name_en': nameEn.trim(),
        'updated_at': TimeUtils.nowIso(),
      },
      where: 'id = ?',
      whereArgs: [localId],
    );
  }
}
