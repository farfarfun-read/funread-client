import 'dart:async';

import 'package:flutter/material.dart';

import '../../api/funread_api.dart';
import '../../app_scope.dart';
import '../../models/models.dart';
import '../../offline/offline_download_controller.dart';
import '../../theme/app_colors.dart';
import '../../theme/design_tokens.dart';
import '../widgets/funread_icon.dart';

/// 1:1 复刻 funread-android `TocScreen`：
/// 目录 + 书签双 Tab、搜索章节、倒序切换、定位当前章、绿色「已缓存」标记。
class TocScreen extends StatefulWidget {
  const TocScreen({
    required this.bookKey,
    required this.bookName,
    required this.chapters,
    required this.currentPosition,
    super.key,
  });

  final String bookKey;
  final String bookName;
  final List<Chapter> chapters;
  final int currentPosition;

  @override
  State<TocScreen> createState() => _TocScreenState();
}

class _TocScreenState extends State<TocScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 2, vsync: this);
  final TextEditingController _query = TextEditingController();
  bool _reversed = false;
  String _filter = '';

  List<BookmarkItem> _bookmarks = const <BookmarkItem>[];
  bool _bookmarksLoading = false;
  String? _bookmarksError;
  bool _loaded = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_loaded) return;
    _loaded = true;
    final AppServices services = AppScope.of(context);
    if (widget.bookKey.isNotEmpty) {
      unawaited(services.offline.refreshCachedIndexes(widget.bookKey));
      unawaited(_loadBookmarks());
    }
  }

  @override
  void dispose() {
    _tabs.dispose();
    _query.dispose();
    super.dispose();
  }

  Future<void> _loadBookmarks() async {
    if (widget.bookKey.isEmpty) return;
    final FunreadApi api = AppScope.of(context).api;
    setState(() {
      _bookmarksLoading = true;
      _bookmarksError = null;
    });
    try {
      final List<BookmarkItem> items =
          await api.features.listBookmarks(bookKey: widget.bookKey);
      if (!mounted) return;
      setState(() {
        _bookmarks = items;
        _bookmarksLoading = false;
      });
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _bookmarksError = error.message;
        _bookmarksLoading = false;
      });
    }
  }

  Future<void> _deleteBookmark(BookmarkItem item) async {
    final FunreadApi api = AppScope.of(context).api;
    try {
      await api.features.deleteBookmark(item.id);
      if (!mounted) return;
      setState(() {
        _bookmarks = _bookmarks.where((BookmarkItem b) => b.id != item.id).toList();
      });
    } on ApiException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error.message)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final AppColors colors = AppColors.of(context);
    final OfflineDownloadController offline = AppScope.of(context).offline;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.bookName.isEmpty ? '目录' : widget.bookName),
        actions: <Widget>[
          IconButton(
            tooltip: _reversed ? '切回正序' : '倒序查看',
            onPressed: () => setState(() => _reversed = !_reversed),
            icon: const FunReadIcon('ic_sort', size: 22),
          ),
        ],
        bottom: TabBar(
          controller: _tabs,
          labelColor: colors.accent,
          unselectedLabelColor: colors.secondaryText,
          indicatorColor: colors.accent,
          tabs: <Widget>[
            Tab(text: '目录 (${widget.chapters.length})'),
            Tab(text: '书签 (${_bookmarks.length})'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabs,
        children: <Widget>[
          _buildChaptersTab(colors, offline),
          _buildBookmarksTab(colors),
        ],
      ),
    );
  }

  Widget _buildChaptersTab(AppColors colors, OfflineDownloadController offline) {
    final String needle = _filter.trim().toLowerCase();
    final List<int> positions = <int>[
      for (int i = 0; i < widget.chapters.length; i++)
        if (needle.isEmpty ||
            widget.chapters[i].name.toLowerCase().contains(needle))
          i,
    ];
    final List<int> ordered =
        _reversed ? positions.reversed.toList() : positions;

    return Column(
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
          child: TextField(
            controller: _query,
            onChanged: (String value) => setState(() => _filter = value),
            decoration: InputDecoration(
              hintText: '搜索章节名称',
              prefixIcon: const Icon(Icons.search, size: 20),
              suffixIcon: _filter.isEmpty
                  ? null
                  : IconButton(
                      onPressed: () {
                        _query.clear();
                        setState(() => _filter = '');
                      },
                      icon: const Icon(Icons.close, size: 18),
                    ),
            ),
          ),
        ),
        Expanded(
          child: ListenableBuilder(
            listenable: offline,
            builder: (BuildContext context, Widget? child) {
              final Set<int> cached = offline.cachedIndexesSync(widget.bookKey);
              return ListView.separated(
                itemCount: ordered.length,
                separatorBuilder: (BuildContext context, int index) =>
                    const Divider(),
                itemBuilder: (BuildContext context, int index) {
                  final int pos = ordered[index];
                  final Chapter chapter = widget.chapters[pos];
                  final bool isCurrent = pos == widget.currentPosition;
                  final bool isCached = cached.contains(chapter.index);
                  return ListTile(
                    dense: true,
                    leading: Text(
                      '${pos + 1}',
                      style: TextStyle(color: colors.summaryText, fontSize: 12),
                    ),
                    title: Text(
                      chapter.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: isCurrent ? colors.accent : colors.primaryText,
                        fontWeight:
                            isCurrent ? FontWeight.w600 : FontWeight.w400,
                      ),
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        if (isCached)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: colors.accent.withValues(alpha: 0.12),
                              borderRadius: DesignTokens.borderRadiusSm,
                            ),
                            child: Text(
                              '已缓存',
                              style: TextStyle(
                                color: colors.accent,
                                fontSize: 10,
                              ),
                            ),
                          ),
                        if (isCurrent) ...<Widget>[
                          const SizedBox(width: 6),
                          Icon(Icons.play_arrow, size: 16, color: colors.accent),
                        ],
                      ],
                    ),
                    onTap: () => Navigator.of(context).pop<int>(pos),
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildBookmarksTab(AppColors colors) {
    if (_bookmarksLoading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_bookmarksError != null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Text(_bookmarksError!, style: TextStyle(color: colors.secondaryText)),
            const SizedBox(height: 8),
            OutlinedButton(
              onPressed: () => unawaited(_loadBookmarks()),
              child: const Text('重试'),
            ),
          ],
        ),
      );
    }
    if (_bookmarks.isEmpty) {
      return Center(
        child: Text(
          '暂无书签，可在阅读页点击右上角添加书签',
          style: TextStyle(color: colors.secondaryText),
        ),
      );
    }
    return ListView.separated(
      itemCount: _bookmarks.length,
      separatorBuilder: (BuildContext context, int index) => const Divider(),
      itemBuilder: (BuildContext context, int index) {
        final BookmarkItem item = _bookmarks[index];
        return ListTile(
          title: Text(
            item.chapterName.isEmpty
                ? '第 ${item.chapterIndex + 1} 章'
                : item.chapterName,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          subtitle: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              if (item.bookText.isNotEmpty)
                Text(
                  item.bookText,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: colors.secondaryText, fontSize: 12),
                ),
              if (item.content.isNotEmpty)
                Text(
                  '笔记：${item.content}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: colors.accent, fontSize: 12),
                ),
            ],
          ),
          trailing: IconButton(
            tooltip: '删除书签',
            onPressed: () => unawaited(_deleteBookmark(item)),
            icon: const Icon(Icons.delete_outline, size: 18),
          ),
          onTap: () {
            final int pos = positionOfChapter(widget.chapters, item.chapterIndex);
            Navigator.of(context).pop<int>(pos >= 0 ? pos : 0);
          },
        );
      },
    );
  }
}
