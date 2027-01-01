import 'dart:async';

import 'package:flutter/material.dart';

import '../../api/funread_api.dart';
import '../../app_scope.dart';
import '../../models/models.dart';
import '../../theme/app_colors.dart';
import '../../theme/design_tokens.dart';

enum _ReadRecordSort { recent, duration, name }

/// 1:1 复刻 funread-android `ReadRecordScreen` + `SharedMonthHeatMap`：
/// 7 列月度阅读热力图 + 6 级色阶图例 + 搜索筛选 + 时间/时长/书名三档排序 + 书籍阅读时长排行。
class ReadRecordScreen extends StatefulWidget {
  const ReadRecordScreen({super.key});

  @override
  State<ReadRecordScreen> createState() => _ReadRecordScreenState();
}

class _ReadRecordScreenState extends State<ReadRecordScreen> {
  final TextEditingController _query = TextEditingController();
  late int _year = DateTime.now().year;
  late int _month = DateTime.now().month;
  int _selectedDay = 0;
  _ReadRecordSort _sort = _ReadRecordSort.recent;

  ReadRecordsSummary? _summary;
  bool _loading = true;
  String? _error;
  bool _initialized = false;

  String get _monthParam => '$_year-${_month.toString().padLeft(2, '0')}';

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialized) return;
    _initialized = true;
    unawaited(_load());
  }

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final FunreadApi api = AppScope.of(context).api;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final ReadRecordsSummary data =
          await api.features.listReadRecords(month: _monthParam);
      if (!mounted) return;
      setState(() {
        _summary = data;
        _loading = false;
      });
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.message;
        _loading = false;
      });
    }
  }

  void _shiftMonth(int delta) {
    final DateTime next = DateTime(_year, _month + delta, 1);
    setState(() {
      _year = next.year;
      _month = next.month;
      _selectedDay = 0;
    });
    unawaited(_load());
  }

  Future<void> _deleteRecord(BookReadRecord item) async {
    try {
      await AppScope.of(context).api.features.deleteReadRecord(item.bookKey);
      if (!mounted) return;
      await _load();
    } on ApiException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error.message)));
    }
  }

  List<BookReadRecord> _filteredAndSortedBooks() {
    final List<BookReadRecord> raw =
        _summary?.books ?? const <BookReadRecord>[];
    final String needle = _query.text.trim().toLowerCase();
    final List<BookReadRecord> list = <BookReadRecord>[
      for (final BookReadRecord item in raw)
        if (needle.isEmpty ||
            item.bookName.toLowerCase().contains(needle) ||
            item.bookKey.toLowerCase().contains(needle))
          item,
    ];
    list.sort((BookReadRecord a, BookReadRecord b) {
      switch (_sort) {
        case _ReadRecordSort.recent:
          return b.lastReadAt.compareTo(a.lastReadAt);
        case _ReadRecordSort.duration:
          return b.durationMs.compareTo(a.durationMs);
        case _ReadRecordSort.name:
          return a.bookName.compareTo(b.bookName);
      }
    });
    return list;
  }

  static String formatDuration(int ms) {
    final int seconds = (ms / 1000).floor();
    if (seconds < 60) return '$seconds 秒';
    final int minutes = seconds ~/ 60;
    if (minutes < 60) return '$minutes 分钟';
    final int hours = minutes ~/ 60;
    final int remMin = minutes % 60;
    return remMin == 0 ? '$hours 小时' : '$hours 小时 $remMin 分';
  }

  @override
  Widget build(BuildContext context) {
    final AppColors colors = AppColors.of(context);
    final Map<int, int> dayDurationMap = <int, int>{};
    if (_summary != null) {
      for (final DailyHeatmapPoint point in _summary!.dailyHeatmap) {
        final List<String> parts = point.date.split('-');
        if (parts.length == 3) {
          final int? d = int.tryParse(parts[2]);
          if (d != null) dayDurationMap[d] = point.durationMs;
        }
      }
    }
    final List<BookReadRecord> visibleBooks = _filteredAndSortedBooks();

    return Scaffold(
      appBar: AppBar(
        title: const Text('阅读记录'),
        actions: <Widget>[
          PopupMenuButton<_ReadRecordSort>(
            tooltip: '排序方式',
            initialValue: _sort,
            onSelected: (_ReadRecordSort v) => setState(() => _sort = v),
            itemBuilder: (BuildContext context) =>
                const <PopupMenuEntry<_ReadRecordSort>>[
              PopupMenuItem<_ReadRecordSort>(
                value: _ReadRecordSort.recent,
                child: Text('按最近阅读排序'),
              ),
              PopupMenuItem<_ReadRecordSort>(
                value: _ReadRecordSort.duration,
                child: Text('按阅读时长排序'),
              ),
              PopupMenuItem<_ReadRecordSort>(
                value: _ReadRecordSort.name,
                child: Text('按书名排序'),
              ),
            ],
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: _loading && _summary == null
            ? const Center(child: CircularProgressIndicator())
            : _error != null && _summary == null
                ? Center(child: Text(_error!))
                : ListView(
                    padding: const EdgeInsets.all(DesignTokens.spacingLg),
                    children: <Widget>[
                      _SummaryRow(
                        totalMs: _summary?.totalMs ?? 0,
                        bookCount: _summary?.books.length ?? 0,
                        activeDays: dayDurationMap.length,
                        colors: colors,
                      ),
                      const SizedBox(height: DesignTokens.spacingLg),
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(DesignTokens.spacingMd),
                          child: Column(
                            children: <Widget>[
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: <Widget>[
                                  IconButton(
                                    tooltip: '上个月',
                                    onPressed: () => _shiftMonth(-1),
                                    icon: const Icon(Icons.chevron_left),
                                  ),
                                  Text(
                                    '$_year 年 $_month 月阅读热力图',
                                    style: TextStyle(
                                      color: colors.primaryText,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  IconButton(
                                    tooltip: '下个月',
                                    onPressed: () => _shiftMonth(1),
                                    icon: const Icon(Icons.chevron_right),
                                  ),
                                ],
                              ),
                              Center(
                                child: ConstrainedBox(
                                  constraints:
                                      const BoxConstraints(maxWidth: 260),
                                  child: MonthHeatMap(
                                    year: _year,
                                    month: _month,
                                    dataMs: dayDurationMap,
                                    selectedDay: _selectedDay,
                                    onSelectDay: (int day) => setState(
                                      () => _selectedDay =
                                          _selectedDay == day ? 0 : day,
                                    ),
                                  ),
                                ),
                              ),
                              if (_selectedDay > 0) ...<Widget>[
                                const SizedBox(height: 8),
                                Text(
                                  '$_year-$_month-$_selectedDay：'
                                  '${formatDuration(dayDurationMap[_selectedDay] ?? 0)}',
                                  style: TextStyle(
                                    color: colors.accent,
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: DesignTokens.spacingMd),
                      Row(
                        children: <Widget>[
                          Expanded(
                            child: Text(
                              '书籍阅读排行',
                              style: TextStyle(
                                color: colors.primaryText,
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          SizedBox(
                            width: 168,
                            height: 36,
                            child: TextField(
                              controller: _query,
                              onChanged: (_) => setState(() {}),
                              style: const TextStyle(fontSize: 13),
                              decoration: InputDecoration(
                                hintText: '筛选书名',
                                isDense: true,
                                contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 6,
                                ),
                                prefixIcon: const Icon(Icons.search, size: 16),
                                prefixIconConstraints: const BoxConstraints(
                                  minWidth: 32,
                                  minHeight: 32,
                                ),
                                suffixIcon: _query.text.isNotEmpty
                                    ? IconButton(
                                        padding: EdgeInsets.zero,
                                        constraints: const BoxConstraints(
                                          minWidth: 28,
                                          minHeight: 28,
                                        ),
                                        icon: const Icon(Icons.close, size: 15),
                                        onPressed: () =>
                                            setState(() => _query.clear()),
                                      )
                                    : null,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: DesignTokens.spacingDefault),
                      if (visibleBooks.isEmpty)
                        Padding(
                          padding: const EdgeInsets.all(24),
                          child: Center(
                            child: Text(
                              '暂无阅读记录',
                              style: TextStyle(color: colors.secondaryText),
                            ),
                          ),
                        )
                      else
                        for (final BookReadRecord item in visibleBooks)
                          ListTile(
                            contentPadding: EdgeInsets.zero,
                            title: Text(
                              item.bookName.isEmpty
                                  ? item.bookKey
                                  : item.bookName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            subtitle: Text(
                              '累计阅读 ${formatDuration(item.durationMs)}',
                              style: TextStyle(
                                color: colors.secondaryText,
                                fontSize: 12,
                              ),
                            ),
                            trailing: IconButton(
                              tooltip: '删除记录',
                              onPressed: () => unawaited(_deleteRecord(item)),
                              icon: const Icon(Icons.delete_outline, size: 18),
                            ),
                          ),
                    ],
                  ),
      ),
    );
  }
}

class _SummaryRow extends StatelessWidget {
  const _SummaryRow({
    required this.totalMs,
    required this.bookCount,
    required this.activeDays,
    required this.colors,
  });

  final int totalMs;
  final int bookCount;
  final int activeDays;
  final AppColors colors;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: <Widget>[
        _StatCard(
          label: '总阅读时长',
          value: _ReadRecordScreenState.formatDuration(totalMs),
          colors: colors,
        ),
        const SizedBox(width: 8),
        _StatCard(label: '已读书籍', value: '$bookCount 本', colors: colors),
        const SizedBox(width: 8),
        _StatCard(label: '本月活跃', value: '$activeDays 天', colors: colors),
      ],
    );
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard({
    required this.label,
    required this.value,
    required this.colors,
  });

  final String label;
  final String value;
  final AppColors colors;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: colors.bottomBackground,
          borderRadius: DesignTokens.borderRadiusDefault,
        ),
        child: Column(
          children: <Widget>[
            Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: colors.primaryText,
                fontSize: 15,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              label,
              style: TextStyle(color: colors.secondaryText, fontSize: 11),
            ),
          ],
        ),
      ),
    );
  }
}

/// 1:1 对齐 funread-android `SharedMonthHeatMap`（周一至周日 7 列 + 6 级色阶）。
class MonthHeatMap extends StatelessWidget {
  const MonthHeatMap({
    required this.year,
    required this.month,
    required this.dataMs,
    required this.selectedDay,
    required this.onSelectDay,
    super.key,
  });

  final int year;
  final int month;
  final Map<int, int> dataMs;
  final int selectedDay;
  final ValueChanged<int> onSelectDay;

  static const List<String> _weekdays = <String>[
    '一',
    '二',
    '三',
    '四',
    '五',
    '六',
    '日',
  ];

  int _levelFor(int ms) {
    if (ms <= 0) return 0;
    final int minutes = ms ~/ 60000;
    if (minutes < 15) return 1;
    if (minutes < 30) return 2;
    if (minutes < 60) return 3;
    if (minutes < 120) return 4;
    return 5;
  }

  Color _colorForLevel(int level, AppColors colors) {
    if (level == 0) {
      return colors.divider.withValues(alpha: colors.isDark ? 0.5 : 0.6);
    }
    const List<double> alphas = <double>[0.0, 0.2, 0.4, 0.6, 0.8, 1.0];
    return colors.accent.withValues(alpha: alphas[level.clamp(0, 5)]);
  }

  @override
  Widget build(BuildContext context) {
    final AppColors colors = AppColors.of(context);
    final int firstWeekday = DateTime(year, month, 1).weekday;
    final int leadingBlanks = firstWeekday - 1;
    final int daysInMonth = DateTime(year, month + 1, 0).day;
    final int totalCells = leadingBlanks + daysInMonth;

    return Column(
      children: <Widget>[
        Row(
          children: <Widget>[
            for (final String w in _weekdays)
              Expanded(
                child: Center(
                  child: Text(
                    w,
                    style: TextStyle(color: colors.secondaryText, fontSize: 11),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 6),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 7,
            mainAxisSpacing: 4,
            crossAxisSpacing: 4,
          ),
          itemCount: totalCells,
          itemBuilder: (BuildContext context, int idx) {
            if (idx < leadingBlanks) return const SizedBox.shrink();
            final int day = idx - leadingBlanks + 1;
            final int ms = dataMs[day] ?? 0;
            final int level = _levelFor(ms);
            final bool isSelected = day == selectedDay;
            return InkWell(
              onTap: () => onSelectDay(day),
              borderRadius: DesignTokens.borderRadiusSm,
              child: Container(
                decoration: BoxDecoration(
                  color: _colorForLevel(level, colors),
                  borderRadius: DesignTokens.borderRadiusSm,
                  border: isSelected
                      ? Border.all(color: colors.primaryText, width: 1.5)
                      : null,
                ),
                alignment: Alignment.center,
                child: Text(
                  '$day',
                  style: TextStyle(
                    fontSize: 11,
                    color: level >= 4 ? Colors.white : colors.primaryText,
                  ),
                ),
              ),
            );
          },
        ),
        const SizedBox(height: 8),
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: <Widget>[
            Text(
              '少 ',
              style: TextStyle(color: colors.secondaryText, fontSize: 10),
            ),
            for (int level = 0; level <= 5; level++)
              Container(
                width: 12,
                height: 12,
                margin: const EdgeInsets.symmetric(horizontal: 2),
                decoration: BoxDecoration(
                  color: _colorForLevel(level, colors),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            Text(
              ' 多',
              style: TextStyle(color: colors.secondaryText, fontSize: 10),
            ),
          ],
        ),
      ],
    );
  }
}
