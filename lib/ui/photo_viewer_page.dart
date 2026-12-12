import 'dart:io';

import 'package:material_ui/material_ui.dart';

/// 全屏看大图：左右滑动切换、双指缩放，点任意处关闭。
class PhotoViewerPage extends StatefulWidget {
  final List<File> files;
  final int initialIndex;
  final String? title;

  const PhotoViewerPage({
    super.key,
    required this.files,
    this.initialIndex = 0,
    this.title,
  });

  /// 单张的便捷构造
  factory PhotoViewerPage.single({
    Key? key,
    required File file,
    String? title,
  }) {
    return PhotoViewerPage(key: key, files: [file], title: title);
  }

  @override
  State<PhotoViewerPage> createState() => _PhotoViewerPageState();
}

class _PhotoViewerPageState extends State<PhotoViewerPage> {
  late final PageController _controller;
  late int _index;

  @override
  void initState() {
    super.initState();
    _index = widget.initialIndex;
    _controller = PageController(initialPage: _index);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final total = widget.files.length;
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        elevation: 0,
        title: Text(
          total > 1
              ? '${widget.title ?? '照片'}  ${_index + 1}/$total'
              : (widget.title ?? '照片'),
        ),
      ),
      body: PageView.builder(
        controller: _controller,
        itemCount: total,
        onPageChanged: (i) => setState(() => _index = i),
        itemBuilder: (context, i) {
          return InteractiveViewer(
            minScale: 1,
            maxScale: 5,
            child: Center(
              child: Image.file(
                widget.files[i],
                fit: BoxFit.contain,
                errorBuilder: (_, _, _) => const Padding(
                  padding: EdgeInsets.all(32),
                  child: Text(
                    '照片文件缺失',
                    style: TextStyle(color: Colors.white54),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
