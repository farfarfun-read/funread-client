import 'dart:async';

import 'package:flutter/material.dart';

import '../../api/funread_api.dart';
import '../../app_scope.dart';
import '../../models/models.dart';
import '../../theme/app_colors.dart';
import '../../theme/design_tokens.dart';
import '../book_cover.dart';
import '../book_detail_screen.dart';
import '../rss/rss_screens.dart';
import '../widgets/funread_icon.dart';

/// 1:1 复刻 funread-android `ExploreScreen`：
/// 置顶发现 + 可搜索发现书源折叠列表 + 分类芯片 + 长按置顶 + RSS 订阅入口。
class ExploreScreen extends StatefulWidget {
  const ExploreScreen({required this.onOpenSearch, super.key});

  final VoidCallback onOpenSearch;

  @override
  State<ExploreScreen> createState() => _ExploreScreenState();
}

class _ExploreScreenState extends State<ExploreScreen>
    with AutomaticKeepAliveClientMixin<ExploreScreen> {
  final TextEditingController _query = TextEditingController();
  List<ExploreSource> _sources = const <ExploreSource>[];
  List<ExplorePin> _pins = const <ExplorePin>[];
  final Map<int, List<ExploreKind>> _kindsCache = <int, List<ExploreKind>>{};
  final Set<int> _loadingKinds = <int>{};
  bool _loading = true;
  String? _error;
  bool _initialized = false;

  @override
  bool get wantKeepAlive => true;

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
      final List<Object?> res = await Future.wait<Object?>(<Future<Object?>>[
        api.reader.exploreSources(q: _query.text.trim()),
        api.features.listExplorePins().catchError((_) => const <ExplorePin>[]),
      ]);
      if (!mounted) return;
      setState(() {
        _sources = res[0] as List<ExploreSource>;
        _pins = res[1] as List<ExplorePin>;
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

  Future<void> _loadKinds(int urlId) async {
    if (_kindsCache.containsKey(urlId) || _loadingKinds.contains(urlId)) return;
    setState(() => _loadingKinds.add(urlId));
    try {
      final List<ExploreKind> kinds =
          await AppScope.of(context).api.reader.exploreKinds(urlId);
      if (!mounted) return;
      setState(() {
        _kindsCache[urlId] = kinds;
        _loadingKinds.remove(urlId);
      });
    } on ApiException {
      if (!mounted) return;
      setState(() => _loadingKinds.remove(urlId));
    }
  }

  Future<void> _pinKind(ExploreSource source, ExploreKind kind) async {
    try {
      final ExplorePin pin = await AppScope.of(context).api.features.createExplorePin(
            urlId: source.urlId,
            sourceName: source.name,
            kindName: kind.name,
            kindUrl: kind.url,
          );
      if (!mounted) return;
      setState(() => _pins = <ExplorePin>[..._pins, pin]);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('已置顶「${source.name} · ${kind.name}」')),
      );
    } on ApiException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error.message)));
    }
  }

  Future<void> _deletePin(ExplorePin pin) async {
    try {
      await AppScope.of(context).api.features.deleteExplorePin(pin.id);
      if (!mounted) return;
      setState(() {
        _pins = _pins.where((ExplorePin item) => item.id != pin.id).toList();
      });
    } on ApiException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error.message)));
    }
  }

  void _openExploreKind({
    required int urlId,
    required String sourceName,
    required String kindName,
    required String kindUrl,
  }) {
    unawaited(
      Navigator.of(context).push<void>(
        MaterialPageRoute<void>(
          builder: (BuildContext context) => ExploreShowScreen(
            urlId: urlId,
            sourceName: sourceName,
            kindName: kindName,
            kindUrl: kindUrl,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final AppColors colors = AppColors.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('发现'),
        actions: <Widget>[
          IconButton(
            tooltip: 'RSS 订阅',
            onPressed: () => unawaited(
              Navigator.of(context).push<void>(
                MaterialPageRoute<void>(
                  builder: (BuildContext context) => const RssListScreen(),
                ),
              ),
            ),
            icon: const FunReadIcon('ic_web_outline', size: 22),
          ),
          IconButton(
            tooltip: '搜索',
            onPressed: widget.onOpenSearch,
            icon: const FunReadIcon('ic_search', size: 22),
          ),
        ],
      ),
      body: Column(
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
            child: TextField(
              controller: _query,
              textInputAction: TextInputAction.search,
              onSubmitted: (_) => unawaited(_load()),
              decoration: InputDecoration(
                hintText: '筛选发现书源',
                prefixIcon: const Icon(Icons.search, size: 20),
                suffixIcon: IconButton(
                  tooltip: '搜索书源',
                  onPressed: () => unawaited(_load()),
                  icon: const Icon(Icons.arrow_forward, size: 18),
                ),
              ),
            ),
          ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: _load,
              child: _buildList(colors),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildList(AppColors colors) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Text(_error!, style: TextStyle(color: colors.secondaryText)),
            const SizedBox(height: 8),
            OutlinedButton(
              onPressed: () => unawaited(_load()),
              child: const Text('重试'),
            ),
          ],
        ),
      );
    }

    return ListView(
      children: <Widget>[
        if (_pins.isNotEmpty) ...<Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 6),
            child: Text(
              '置顶发现',
              style: TextStyle(
                color: colors.accent,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: <Widget>[
                for (final ExplorePin pin in _pins)
                  InputChip(
                    label: Text('${pin.sourceName} · ${pin.kindName}'),
                    onPressed: () => _openExploreKind(
                      urlId: pin.urlId,
                      sourceName: pin.sourceName,
                      kindName: pin.kindName,
                      kindUrl: pin.kindUrl,
                    ),
                    onDeleted: () => unawaited(_deletePin(pin)),
                  ),
              ],
            ),
          ),
          const Divider(height: 20),
        ],
        if (_sources.isEmpty)
          Padding(
            padding: const EdgeInsets.all(32),
            child: Center(
              child: Text(
                '暂无可浏览的发现书源',
                style: TextStyle(color: colors.secondaryText),
              ),
            ),
          )
        else
          for (final ExploreSource source in _sources)
            ExpansionTile(
              title: Text(source.name),
              subtitle: source.kinds.isEmpty
                  ? null
                  : Text(
                      source.kinds.take(5).join(' / '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: colors.summaryText, fontSize: 12),
                    ),
              onExpansionChanged: (bool expanded) {
                if (expanded) unawaited(_loadKinds(source.urlId));
              },
              children: <Widget>[
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                  child: _buildKindsArea(source, colors),
                ),
              ],
            ),
      ],
    );
  }

  Widget _buildKindsArea(ExploreSource source, AppColors colors) {
    if (_loadingKinds.contains(source.urlId)) {
      return const Padding(
        padding: EdgeInsets.all(12),
        child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
      );
    }
    final List<ExploreKind>? kinds = _kindsCache[source.urlId];
    if (kinds == null || kinds.isEmpty) {
      return Text(
        '该书源暂无可用分类',
        style: TextStyle(color: colors.secondaryText, fontSize: 12),
      );
    }
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: <Widget>[
        for (final ExploreKind kind in kinds)
          GestureDetector(
            onLongPress: () => unawaited(_pinKind(source, kind)),
            child: ActionChip(
              label: Text(kind.name),
              onPressed: () => _openExploreKind(
                urlId: source.urlId,
                sourceName: source.name,
                kindName: kind.name,
                kindUrl: kind.url,
              ),
            ),
          ),
      ],
    );
  }
}

/// 1:1 复刻 funread-android `ExploreShowScreen`：单个书源分类下的分页书籍流。
class ExploreShowScreen extends StatefulWidget {
  const ExploreShowScreen({
    required this.urlId,
    required this.sourceName,
    required this.kindName,
    required this.kindUrl,
    super.key,
  });

  final int urlId;
  final String sourceName;
  final String kindName;
  final String kindUrl;

  @override
  State<ExploreShowScreen> createState() => _ExploreShowScreenState();
}

class _ExploreShowScreenState extends State<ExploreShowScreen> {
  final List<SearchBook> _items = <SearchBook>[];
  int _page = 1;
  bool _loading = true;
  bool _hasMore = true;
  String? _error;
  bool _initialized = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialized) return;
    _initialized = true;
    unawaited(_loadPage(reset: true));
  }

  Future<void> _loadPage({bool reset = false}) async {
    final FunreadApi api = AppScope.of(context).api;
    final int targetPage = reset ? 1 : _page + 1;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final ExploreBooksPage res = await api.reader.exploreBooks(
        urlId: widget.urlId,
        url: widget.kindUrl,
        page: targetPage,
      );
      if (!mounted) return;
      setState(() {
        if (reset) _items.clear();
        _items.addAll(res.items);
        _page = targetPage;
        _hasMore = res.items.isNotEmpty;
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

  Future<void> _pinThis() async {
    try {
      await AppScope.of(context).api.features.createExplorePin(
            urlId: widget.urlId,
            sourceName: widget.sourceName,
            kindName: widget.kindName,
            kindUrl: widget.kindUrl,
          );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('已置顶「${widget.kindName}」')),
      );
    } on ApiException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error.message)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final AppColors colors = AppColors.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text('${widget.kindName} · ${widget.sourceName}'),
        actions: <Widget>[
          IconButton(
            tooltip: '置顶该分类',
            onPressed: () => unawaited(_pinThis()),
            icon: const Icon(Icons.push_pin_outlined, size: 20),
          ),
        ],
      ),
      body: _items.isEmpty && _loading
          ? const Center(child: CircularProgressIndicator())
          : _items.isEmpty && _error != null
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Text(_error!, style: TextStyle(color: colors.secondaryText)),
                      const SizedBox(height: 8),
                      OutlinedButton(
                        onPressed: () => unawaited(_loadPage(reset: true)),
                        child: const Text('重试'),
                      ),
                    ],
                  ),
                )
              : ListView.separated(
                  itemCount: _items.length + (_hasMore ? 1 : 0),
                  separatorBuilder: (BuildContext context, int index) =>
                      const Divider(),
                  itemBuilder: (BuildContext context, int index) {
                    if (index == _items.length) {
                      return Padding(
                        padding: const EdgeInsets.all(16),
                        child: Center(
                          child: _loading
                              ? const CircularProgressIndicator(strokeWidth: 2)
                              : OutlinedButton(
                                  onPressed: () => unawaited(_loadPage()),
                                  child: const Text('加载下一页'),
                                ),
                        ),
                      );
                    }
                    final SearchBook book = _items[index];
                    return ListTile(
                      leading: ClipRRect(
                        borderRadius: DesignTokens.borderRadiusSm,
                        child:
                            BookCover(url: book.coverUrl, width: 46, height: 64),
                      ),
                      title: Text(
                        book.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: Text(
                        <String>[
                          if (book.author.isNotEmpty) book.author,
                          if (book.kind.isNotEmpty) book.kind,
                          if (book.intro.isNotEmpty) book.intro,
                        ].join(' · '),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      onTap: () {
                        if (book.sources.isEmpty) return;
                        unawaited(
                          Navigator.of(context).push<void>(
                            MaterialPageRoute<void>(
                              builder: (BuildContext context) =>
                                  BookDetailScreen(
                                ref: BookRef.fromSearch(
                                  book,
                                  book.sources.first,
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    );
                  },
                ),
    );
  }
}
