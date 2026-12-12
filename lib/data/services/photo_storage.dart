import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';

/// 照片的落盘位置：公共目录 `Pictures/flowerHome/`。
///
/// 放在公共目录而不是应用私有目录，用户才能在系统相册和文件管理器里
/// 直接找到、备份和分享这些照片；代价是卸载 App 后照片会保留。
class PhotoStorage {
  PhotoStorage._();

  static const _channel = MethodChannel('com.chengbiao.flowerhome/media');

  static const folderName = 'flowerHome';

  static String? _cachedRoot;

  /// 形如 `/storage/emulated/0/Pictures/flowerHome`
  static Future<String> rootPath() async {
    if (_cachedRoot != null) return _cachedRoot!;
    final ext = await getExternalStorageDirectory();
    if (ext == null) {
      throw Exception('无法定位外部存储');
    }
    // /storage/emulated/0/Android/data/<pkg>/files -> /storage/emulated/0
    final volume = ext.path.split('${p.separator}Android${p.separator}').first;
    final root = p.join(volume, 'Pictures', folderName);
    _cachedRoot = root;
    return root;
  }

  /// 当前是否已获得公共目录的读写权限。
  static Future<bool> hasPermission() async {
    if (!Platform.isAndroid) return true;
    try {
      return (await Permission.manageExternalStorage.status).isGranted;
    } catch (_) {
      return false;
    }
  }

  /// 确保有「所有文件访问」权限，没有就弹系统授权页。
  static Future<bool> ensurePermission() async {
    // Android 11 以下不需要这个权限，直接放行
    if (!Platform.isAndroid) return true;

    var status = await Permission.manageExternalStorage.status;
    if (status.isGranted) return true;

    // 已经拒绝过两次，系统不会再弹框，只能引导去设置页
    if (status.isPermanentlyDenied) {
      await openAppSettings();
      return false;
    }

    status = await Permission.manageExternalStorage.request();
    if (status.isGranted) return true;

    if (status.isPermanentlyDenied) {
      await openAppSettings();
    }
    return false;
  }

  /// 让系统相册立刻索引到这些文件。
  static Future<void> scan(List<String> paths) async {
    final existing = paths.where((e) => File(e).existsSync()).toList();
    if (existing.isEmpty) return;
    try {
      await _channel.invokeMethod<int>('scan', {'paths': existing});
    } catch (_) {
      // 扫描失败不影响文件本身，相册会在下次媒体扫描时收录
    }
  }
}
