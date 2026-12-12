import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../core/time_utils.dart';
import '../data/models/photo.dart';
import '../data/repos/log_repo.dart';
import '../data/repos/plant_repo.dart';
import '../data/repos/photo_repo.dart';
import '../data/services/photo_service.dart';
import 'photo_viewer_page.dart';

/// 一盆花的全部照片，按月份分组的网格。
class PhotoGalleryPage extends StatefulWidget {
  final String plantId;
  final String plantName;

  const PhotoGalleryPage({
    super.key,
    required this.plantId,
    required this.plantName,
  });

  @override
  State<PhotoGalleryPage> createState() => _PhotoGalleryPageState();
}

class _PhotoGalleryPageState extends State<PhotoGalleryPage> {
  static const _green = Color(0xFF2E7D5B);

  List<Photo> _photos = [];
  final Map<String, File> _thumbs = {};
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final list = await PhotoRepo.instance.byGrowthLogs(widget.plantId);
    final thumbs = <String, File>{};
    for (final p in list) {
      thumbs[p.id] = await PhotoService.instance.absoluteFile(p, thumb: true);
    }
    if (!mounted) return;
    setState(() {
      _photos = list;
      _thumbs
        ..clear()
        ..addAll(thumbs);
      _loading = false;
    });
  }

  /// 删除一张照片：文件、元数据、记录引用、封面引用一起清理。
  Future<void> _delete(Photo p) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('删除这张照片？'),
        content: const Text('会同时删除原图文件，无法恢复。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFFC62828),
            ),
            child: const Text('删除'),
          ),
        ],
      ),
    );
    if (ok != true) return;

    try {
      await PhotoService.instance.deleteFiles(p);
    } catch (_) {}

    await PhotoRepo.instance.hardDelete(p.id);

    // 记录上的照片引用
    if (p.logId != null && p.logId!.isNotEmpty) {
      await LogRepo.instance.setPhotoId(p.logId!, null);
    }

    // 如果这张是封面，清掉
    final plant = await PlantRepo.instance.findById(widget.plantId);
    if (plant?.coverPhotoId == p.id) {
      await PlantRepo.instance.setCoverPhoto(widget.plantId, null);
    }

    await _load();
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('已删除照片')));
  }

  Future<void> _open(Photo p) async {
    final index = _photos.indexOf(p);
    final files = <File>[];
    for (final item in _photos) {
      files.add(await PhotoService.instance.absoluteFile(item));
    }
    if (!mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => PhotoViewerPage(
          files: files,
          initialIndex: index < 0 ? 0 : index,
          title: widget.plantName,
        ),
      ),
    );
  }

  /// 按记录的「完成时间」分组到日，不是拍照时刻
  Map<String, List<Photo>> _grouped() {
    final map = <String, List<Photo>>{};
    for (final p in _photos) {
      final raw = p.logDoneAt ?? p.takenAt;
      final t = TimeUtils.parse(raw) ?? DateTime.now();
      final key =
          '${t.year}-${t.month.toString().padLeft(2, '0')}-'
          '${t.day.toString().padLeft(2, '0')}';
      map.putIfAbsent(key, () => []).add(p);
    }
    return map;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF7FAF8),
      appBar: AppBar(
        title: Text('${widget.plantName} · 照片'),
        backgroundColor: _green,
        foregroundColor: Colors.white,
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _photos.isEmpty
          ? _emptyView()
          : _content(),
    );
  }

  Widget _emptyView() {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.photo_library_outlined,
            size: 64,
            color: _green.withValues(alpha: 0.3),
          ),
          const SizedBox(height: 12),
          const Text(
            '还没有照片',
            style: TextStyle(fontSize: 16, color: Colors.black54),
          ),
          const SizedBox(height: 6),
          const Text(
            '在「生长记录」里打卡时拍照，照片会出现在这里',
            style: TextStyle(fontSize: 12, color: Colors.black38),
          ),
        ],
      ),
    );
  }

  Widget _content() {
    final groups = _grouped();
    final children = <Widget>[];

    for (final entry in groups.entries) {
      children.add(
        Padding(
          padding: EdgeInsets.only(
            top: children.isEmpty ? 4 : 20,
            bottom: 8,
            left: 4,
          ),
          child: Row(
            children: [
              Text(
                entry.key,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: Colors.black54,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '${entry.value.length} 张',
                style: const TextStyle(fontSize: 11, color: Colors.black38),
              ),
            ],
          ),
        ),
      );
      children.add(_grid(entry.value));
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 120),
      children: children,
    );
  }

  Widget _grid(List<Photo> photos) {
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        crossAxisSpacing: 6,
        mainAxisSpacing: 6,
      ),
      itemCount: photos.length,
      itemBuilder: (context, index) {
        final p = photos[index];
        final file = _thumbs[p.id];
        return GestureDetector(
          onTap: () => _open(p),
          onLongPress: () => _delete(p),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: file == null
                ? Container(color: const Color(0xFFE8EDE9))
                : Image.file(
                    file,
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => Container(
                      color: const Color(0xFFE8EDE9),
                      alignment: Alignment.center,
                      child: const Icon(
                        Icons.broken_image_outlined,
                        size: 20,
                        color: Colors.black26,
                      ),
                    ),
                  ),
          ),
        );
      },
    );
  }
}
