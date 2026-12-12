import 'package:material_ui/material_ui.dart';

/// 紧凑的三级日期选择：年 → 月 → 日。
///
/// 点标题进入年份列表，选完年自动进月份列表，选完月回到日历；
/// 只有点具体某一天才确认关闭，没有「取消 / 确定」按钮。
Future<DateTime?> showQuickDatePicker({
  required BuildContext context,
  required DateTime initialDate,
  required DateTime firstDate,
  required DateTime lastDate,
}) {
  return showDialog<DateTime>(
    context: context,
    builder: (ctx) => _QuickDatePickerDialog(
      initialDate: initialDate,
      firstDate: firstDate,
      lastDate: lastDate,
    ),
  );
}

enum _PickerMode { day, month, year }

class _QuickDatePickerDialog extends StatefulWidget {
  final DateTime initialDate;
  final DateTime firstDate;
  final DateTime lastDate;

  const _QuickDatePickerDialog({
    required this.initialDate,
    required this.firstDate,
    required this.lastDate,
  });

  @override
  State<_QuickDatePickerDialog> createState() => _QuickDatePickerDialogState();
}

class _QuickDatePickerDialogState extends State<_QuickDatePickerDialog> {
  static const _green = Color(0xFF2E7D5B);
  static const _restYear = 2000;

  late DateTime _selected;
  late DateTime _displayed;
  late int _pickedYear;
  _PickerMode _mode = _PickerMode.day;

  ScrollController? _yearController;
  late final PageController _pageController;

  @override
  void initState() {
    super.initState();
    final d = widget.initialDate;
    _selected = DateTime(d.year, d.month, d.day);
    _displayed = DateTime(d.year, d.month, 1);
    _pickedYear = d.year;
    _pageController = PageController(initialPage: _monthIndex(_displayed));
  }

  @override
  void dispose() {
    _pageController.dispose();
    _yearController?.dispose();
    super.dispose();
  }

  int _monthIndex(DateTime d) => (d.year - _restYear) * 12 + (d.month - 1);

  DateTime _monthAt(int index) => DateTime(_restYear, 1 + index, 1);

  int get _maxIndex =>
      (widget.lastDate.year - _restYear) * 12 + (widget.lastDate.month - 1);

  bool _disabled(DateTime d) =>
      d.isBefore(widget.firstDate) || d.isAfter(widget.lastDate);

  String get _title {
    switch (_mode) {
      case _PickerMode.day:
        return '${_displayed.year}年${_displayed.month}月';
      case _PickerMode.month:
        return '$_pickedYear年';
      case _PickerMode.year:
        return '选择年份';
    }
  }

  void _toggleYearMode() {
    setState(() {
      _mode = _mode == _PickerMode.year ? _PickerMode.day : _PickerMode.year;
      _pickedYear = _displayed.year;
    });
  }

  void _pickYear(int year) {
    setState(() {
      _pickedYear = year;
      _mode = _PickerMode.month;
    });
  }

  void _pickMonth(int month) {
    final target = DateTime(_pickedYear, month, 1);
    setState(() {
      _displayed = target;
      _mode = _PickerMode.day;
    });
    // 此刻 PageView 还没重建（上一帧是月份网格），等这一帧画完再跳，
    // 否则 controller 没有 client，跳转会静默失败、日历停在旧月份。
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _syncPage(target);
    });
  }

  /// 把 PageView 定位到某个月。
  void _syncPage(DateTime month, {bool animate = false}) {
    final index = _monthIndex(month);
    if (!_pageController.hasClients) return;
    final current = _pageController.page?.round() ?? index;
    if (current == index) return;
    if (animate) {
      _pageController.animateToPage(
        index,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
      );
    } else {
      _pageController.jumpToPage(index);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 40),
      clipBehavior: Clip.antiAlias,
      child: SizedBox(
        width: 320,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _header(),
            AnimatedSize(
              duration: const Duration(milliseconds: 160),
              alignment: Alignment.topCenter,
              child: switch (_mode) {
                _PickerMode.day => _dayView(),
                _PickerMode.month => _monthView(),
                _PickerMode.year => _yearView(),
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _header() {
    return InkWell(
      onTap: _toggleYearMode,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 10),
        child: Row(
          children: [
            Text(
              _title,
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: Color(0xFF1F2A24),
              ),
            ),
            const SizedBox(width: 2),
            Icon(
              _mode == _PickerMode.year
                  ? Icons.arrow_drop_up
                  : Icons.arrow_drop_down,
              size: 20,
              color: Colors.black54,
            ),
          ],
        ),
      ),
    );
  }

  // ---------------- 日 ----------------

  Widget _dayView() {
    // 固定按「最满的 6 行」留高度：4/5 行的月份底部会有一点空，
    // 但滑动翻月时窗口大小始终不变，不会一跳一跳的。
    const height = 32.0 + 6 * 38.0 + 12.0;

    return SizedBox(
      height: height,
      // PageView 原生支持左右滑动，跨月跨年自动衔接
      child: PageView.builder(
        controller: _pageController,
        itemCount: _maxIndex + 1,
        onPageChanged: (index) => setState(() => _displayed = _monthAt(index)),
        itemBuilder: (context, index) => _calendarPage(_monthAt(index)),
      ),
    );
  }

  /// 单个月份的日历页
  Widget _calendarPage(DateTime month) {
    const weekdays = ['一', '二', '三', '四', '五', '六', '日'];
    final first = DateTime(month.year, month.month, 1);
    final daysInMonth = DateTime(month.year, month.month + 1, 0).day;
    final leading = first.weekday - 1; // 周一为第一列

    final cells = <Widget>[];
    for (var i = 0; i < leading; i++) {
      cells.add(const SizedBox.shrink());
    }
    for (var d = 1; d <= daysInMonth; d++) {
      final date = DateTime(month.year, month.month, d);
      final isSelected =
          date.year == _selected.year &&
          date.month == _selected.month &&
          date.day == _selected.day;
      final isDisabled = _disabled(date);

      cells.add(
        GestureDetector(
          onTap: isDisabled ? null : () => _pickDayOn(month, d),
          behavior: HitTestBehavior.opaque,
          child: Center(
            child: Container(
              width: 32,
              height: 32,
              alignment: Alignment.center,
              decoration: isSelected
                  ? const BoxDecoration(color: _green, shape: BoxShape.circle)
                  : null,
              child: Text(
                '$d',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: isSelected ? FontWeight.w600 : FontWeight.normal,
                  color: isSelected
                      ? Colors.white
                      : (isDisabled ? Colors.black26 : Colors.black87),
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              for (final w in weekdays)
                Expanded(
                  child: Center(
                    child: Text(
                      w,
                      style: const TextStyle(
                        fontSize: 11,
                        color: Colors.black45,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 4),
          GridView.count(
            crossAxisCount: 7,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 2,
            childAspectRatio: 1.15,
            children: cells,
          ),
        ],
      ),
    );
  }

  void _pickDayOn(DateTime month, int day) {
    final picked = DateTime(month.year, month.month, day);
    if (_disabled(picked)) return;
    Navigator.of(context).pop(picked);
  }

  /// 翻月。[delta] 为 ±1，跨年由 DateTime 自动处理。
  // ---------------- 月 ----------------

  Widget _monthView() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
      child: GridView.count(
        crossAxisCount: 3,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        mainAxisSpacing: 8,
        crossAxisSpacing: 8,
        childAspectRatio: 2.1,
        children: [
          for (var m = 1; m <= 12; m++)
            GestureDetector(
              onTap: () => _pickMonth(m),
              behavior: HitTestBehavior.opaque,
              child: Container(
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color:
                      (m == _displayed.month && _pickedYear == _displayed.year)
                      ? _green.withValues(alpha: 0.08)
                      : const Color(0xFFF4F6F4),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  '$m月',
                  style: TextStyle(
                    fontSize: 13,
                    color:
                        (m == _displayed.month &&
                            _pickedYear == _displayed.year)
                        ? _green
                        : Colors.black87,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  // ---------------- 年 ----------------

  Widget _yearView() {
    final maxYear = widget.lastDate.year;
    // 往后多铺 7 个年份，置灰不可选，让用户知道大致到哪
    final displayLast = maxYear + 7;
    final years = <int>[];
    for (var y = _restYear; y <= displayLast; y++) {
      years.add(y);
    }

    // 每行三个，横向更紧凑；打开时滚动到当前年份附近
    const rowHeight = 44.0;
    const rowGap = 8.0;
    _yearController ??= ScrollController(
      initialScrollOffset:
          ((_displayed.year - _restYear) ~/ 3 * (rowHeight + rowGap) - 60)
              .clamp(0.0, double.infinity),
    );

    return SizedBox(
      height: 250,
      child: GridView.builder(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        controller: _yearController,
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 3,
          mainAxisSpacing: rowGap,
          crossAxisSpacing: 8,
          childAspectRatio: 2.1,
        ),
        itemCount: years.length,
        itemBuilder: (context, index) {
          final y = years[index];
          final isSelected = y == _displayed.year;
          final isFuture = y > maxYear;
          return GestureDetector(
            onTap: isFuture ? null : () => _pickYear(y),
            behavior: HitTestBehavior.opaque,
            child: Container(
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: isFuture
                    ? const Color(0xFFF7F8F7)
                    : (isSelected
                          ? _green.withValues(alpha: 0.08)
                          : const Color(0xFFF4F6F4)),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                '$y年',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: isSelected ? FontWeight.w600 : FontWeight.normal,
                  color: isFuture
                      ? Colors.black26
                      : (isSelected ? _green : Colors.black87),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
