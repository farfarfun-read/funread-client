import 'dart:async';

import 'package:flutter/material.dart';

import '../app_scope.dart';
import '../config/settings_store.dart';
import '../models/models.dart';
import '../state/auth_controller.dart';
import '../state/book_search_controller.dart';
import '../theme/app_colors.dart';
import '../theme/design_tokens.dart';
import 'book_cover.dart';
import 'book_sheet.dart';

/// 1:1 对齐 funread-android `SearchScreen`：
/// 搜索历史持久化芯片、精准匹配过滤开关、多源结果卡片与统计栏。
class SearchScreen extends StatefulWidget {
  const SearchScreen({this.settingsStore, super.key});

  final SettingsStore? settingsStore;

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final TextEditingController _keyword = TextEditingController();
  BookSearchController? _search;
  late final SettingsStore _store = widget.settingsStore ?? SettingsStore();

  List<String> _history = const <String>[];
  bool _precisionMode = false;
  bool _initialized = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialized) return;
    _initialized = true;
    _search = BookSearchController(AppScope.of(context).api);
    unawaited(_loadHistory());
  }

  @override
  void dispose() {
    _keyword.dispose();
    _search?.dispose();
    super.dispose();
  }

  Future<void> _loadHistory() async {
    final List<String> saved = await _store.loadSearchHistory();
    if (!mounted) return;
    setState(() => _history = saved);
  }

  Future<void> _recordHistory(String term) async {
    final String clean = term.trim();
    if (clean.isEmpty) return;
    final List<String> next = <String>[
      clean,
      for (final String item in _history)
        if (item != clean) item,
    ].take(20).toList();
    setState(() => _history = next);
    await _store.saveSearchHistory(next);
  }

  Future<void> _removeHistory(String term) async {
    final List<String> next =
        _history.where((String item) => item != term).toList();
    setState(() => _history = next);
    await _store.saveSearchHistory(next);
  }

  Future<void> _clearHistory() async {
    setState(() => _history = const <String>[]);
    await _store.saveSearchHistory(const <String>[]);
  }

  void _runSearch([String? overrideKeyword]) {
    final String kw = (overrideKeyword ?? _keyword.text).trim();
    if (overrideKeyword != null) _keyword.text = kw;
    if (kw.isEmpty) return;
    final BookSearchController? search = _search;
    if (search == null) return;
    unawaited(_recordHistory(kw));
    unawaited(search.search(kw));
  }

  void _onLogoutPressed() {
    unawaited(AppScope.of(context).auth.logout());
  }

  @override
  Widget build(BuildContext context) {
    final AuthController auth = AppScope.of(context).auth;
    final BookSearchController search = _search!;
    final AppColors colors = AppColors.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('搜索'),
        actions: <Widget>[
          ListenableBuilder(
            listenable: auth,
            builder: (BuildContext context, Widget? child) => Center(
              child: Padding(
                padding: const EdgeInsets.only(right: 4),
                child: Text(
                  auth.session.displayName,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
            ),
          ),
          IconButton(
            tooltip: '退出登录',
            onPressed: _onLogoutPressed,
            icon: const Icon(Icons.logout),
          ),
        ],
      ),
      body: Column(
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
            child: TextField(
              controller: _keyword,
              textInputAction: TextInputAction.search,
              onSubmitted: (String value) => _runSearch(value),
              decoration: InputDecoration(
                hintText: '书名或作者',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    if (_keyword.text.isNotEmpty)
                      IconButton(
                        tooltip: '清空',
                        onPressed: () {
                          _keyword.clear();
                          setState(() {});
                        },
                        icon: const Icon(Icons.close, size: 18),
                      ),
                    IconButton(
                      tooltip: '搜索',
                      onPressed: _runSearch,
                      icon: const Icon(Icons.arrow_forward),
                    ),
                  ],
                ),
              ),
              onChanged: (_) => setState(() {}),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: <Widget>[
                FilterChip(
                  label: const Text('精准匹配'),
                  selected: _precisionMode,
                  visualDensity: VisualDensity.compact,
                  onSelected: (bool v) => setState(() => _precisionMode = v),
                ),
                const SizedBox(width: 8),
                if (_precisionMode)
                  Text(
                    '仅显示书名或作者精确包含关键词的结果',
                    style: TextStyle(color: colors.summaryText, fontSize: 11),
                  ),
              ],
            ),
          ),
          Expanded(
            child: ListenableBuilder(
              listenable: search,
              builder: (BuildContext context, Widget? child) => _SearchBody(
                search: search,
                keyword: _keyword.text.trim(),
                precisionMode: _precisionMode,
                history: _history,
                onTapHistory: (String term) => _runSearch(term),
                onDeleteHistory: (String term) =>
                    unawaited(_removeHistory(term)),
                onClearHistory: () => unawaited(_clearHistory()),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SearchBody extends StatelessWidget {
  const _SearchBody({
    required this.search,
    required this.keyword,
    required this.precisionMode,
    required this.history,
    required this.onTapHistory,
    required this.onDeleteHistory,
    required this.onClearHistory,
  });

  final BookSearchController search;
  final String keyword;
  final bool precisionMode;
  final List<String> history;
  final ValueChanged<String> onTapHistory;
  final ValueChanged<String> onDeleteHistory;
  final VoidCallback onClearHistory;

  @override
  Widget build(BuildContext context) {
    final AppColors colors = AppColors.of(context);
    if (search.loading) return const _Searching();
    final String? error = search.error;
    if (error != null) return _Message(icon: Icons.error_outline, text: error);
    final SearchPage? page = search.page;
    if (page == null) {
      if (history.isNotEmpty) {
        return ListView(
          padding: const EdgeInsets.all(DesignTokens.spacingLg),
          children: <Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    '搜索历史',
                    style: TextStyle(
                      color: colors.primaryText,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: onClearHistory,
                  child: const Text('清空'),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: <Widget>[
                for (final String term in history)
                  InputChip(
                    label: Text(term),
                    onPressed: () => onTapHistory(term),
                    onDeleted: () => onDeleteHistory(term),
                  ),
              ],
            ),
          ],
        );
      }
      return const _Message(
        icon: Icons.menu_book_outlined,
        text: '输入书名或作者开始搜索。\n一次搜索会实时扇出到几十个书源，请耐心等几秒。',
      );
    }

    final String needle = keyword.toLowerCase();
    final List<SearchBook> items = precisionMode && needle.isNotEmpty
        ? <SearchBook>[
            for (final SearchBook b in page.items)
              if (b.name.toLowerCase().contains(needle) ||
                  b.author.toLowerCase().contains(needle))
                b,
          ]
        : page.items;

    if (items.isEmpty) {
      return _Message(
        icon: Icons.search_off,
        text: precisionMode && page.items.isNotEmpty
            ? '精准匹配过滤后无结果，可关闭「精准匹配」查看全部 ${page.items.length} 条结果。'
            : '没有结果。\n\n${page.stats.explainEmpty()}',
      );
    }
    return Column(
      children: <Widget>[
        Expanded(
          child: ListView.separated(
            itemCount: items.length,
            separatorBuilder: (BuildContext context, int index) =>
                const Divider(height: 1),
            itemBuilder: (BuildContext context, int index) =>
                _BookTile(book: items[index]),
          ),
        ),
        _StatsBar(stats: page.stats),
      ],
    );
  }
}

class _Searching extends StatelessWidget {
  const _Searching();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          CircularProgressIndicator(),
          SizedBox(height: 16),
          Text('正在向多个书源并发查询…'),
          SizedBox(height: 4),
          Text(
            '书源池里能跑通的只有个位数百分比，十几秒是正常的',
            style: TextStyle(fontSize: 12),
          ),
        ],
      ),
    );
  }
}

class _Message extends StatelessWidget {
  const _Message({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(icon, size: 40, color: Theme.of(context).disabledColor),
            const SizedBox(height: 12),
            Text(text, textAlign: TextAlign.center),
          ],
        ),
      ),
    );
  }
}

class _StatsBar extends StatelessWidget {
  const _StatsBar({required this.stats});

  final SearchStats stats;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Material(
      color: theme.colorScheme.surfaceContainerHighest,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Text(
          stats.summaryLine(),
          style: theme.textTheme.bodySmall,
        ),
      ),
    );
  }
}

class _BookTile extends StatelessWidget {
  const _BookTile({required this.book});

  final SearchBook book;

  @override
  Widget build(BuildContext context) {
    final AppColors colors = AppColors.of(context);
    final List<String> tags = <String>[
      if (book.kind.isNotEmpty) book.kind,
      if (book.wordCount.isNotEmpty) book.wordCount,
    ];
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      leading: ClipRRect(
        borderRadius: DesignTokens.borderRadiusSm,
        child: BookCover(
          url: book.coverUrl,
          title: book.name,
          author: book.author,
          width: 48,
          height: 68,
        ),
      ),
      title: Row(
        children: <Widget>[
          Expanded(
            child: Text(
              book.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const SizedBox(width: 6),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: colors.accent.withValues(alpha: 0.12),
              borderRadius: DesignTokens.borderRadiusSm,
            ),
            child: Text(
              '${book.sources.length} 源',
              style: TextStyle(color: colors.accent, fontSize: 11),
            ),
          ),
        ],
      ),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          const SizedBox(height: 2),
          Text(
            <String>[
              if (book.author.isNotEmpty) book.author,
              ...tags,
            ].join(' · '),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: colors.secondaryText, fontSize: 12),
          ),
          if (book.lastChapter.isNotEmpty)
            Text(
              '最新：${book.lastChapter}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: colors.summaryText, fontSize: 12),
            ),
          if (book.intro.isNotEmpty)
            Text(
              book.intro.replaceAll('\n', ' '),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: colors.summaryText, fontSize: 11),
            ),
        ],
      ),
      onTap: () => showBookSheet(context, book),
    );
  }
}
