import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../api/funread_api.dart';
import '../../app_scope.dart';
import '../../models/models.dart';
import '../../offline/offline_download_controller.dart';
import '../../theme/app_colors.dart';
import '../../theme/design_tokens.dart';
import '../book_cover.dart';
import '../book_detail_screen.dart';
import '../widgets/funread_icon.dart';

enum BookshelfLayoutMode { list, grid }

enum BookshelfSortMode { pinnedAndRecent, title, unread }

/// 1:1 复刻 funread-app `BookshelfScreen`：
/// 分组 Tab 筛选、列表/多列自适应网格切换、置顶/编辑/移动分组/清理本地缓存长按菜单、
/// 下拉检查更新与批量书架管理模式。
class BookshelfScreen extends StatefulWidget {
  const BookshelfScreen({
    required this.onOpenSearch,
    this.onOpenStorageManage,
    super.key,
  });

  final VoidCallback onOpenSearch;
  final VoidCallback? onOpenStorageManage;

  @override
  State<BookshelfScreen> createState() => _BookshelfScreenState();
}

class _BookshelfScreenState extends State<BookshelfScreen>
    with AutomaticKeepAliveClientMixin<BookshelfScreen> {
  List<ShelfBook> _books = const <ShelfBook>[];
  bool _loading = true;
  String? _error;
  bool _initialized = false;

  BookshelfLayoutMode _layout = BookshelfLayoutMode.list;
  BookshelfSortMode _sort = BookshelfSortMode.pinnedAndRecent;
  String? _selectedGroup; // null = 全部, '' = 未分组, 其他 = 分组名

  bool _manageMode = false;
  final Set<String> _selectedKeys = <String>{};

  @override
  bool get wantKeepAlive => true;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialized) return;
    _initialized = true;
    unawaited(_loadShelf());
  }

  Future<void> _loadShelf({bool checkUpdates = false}) async {
    final AppServices services = AppScope.of(context);
    if (!_loading || _error != null) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      if (checkUpdates && _books.isNotEmpty) {
        try {
          await services.api.shelf.checkUpdates();
        } on ApiException {
          // 检查更新任务可能已有进行中的 409，忽略并继续刷新列表。
        }
      }
      final List<ShelfBook> items = await services.api.shelf.list();
      if (!mounted) return;
      for (final ShelfBook book in items) {
        unawaited(services.offline.refreshCachedIndexes(book.bookKey));
      }
      setState(() {
        _books = items;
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

  List<String?> get _groupTabs {
    final Set<String> named = <String>{};
    bool hasUngrouped = false;
    for (final ShelfBook book in _books) {
      if (book.group.isEmpty) {
        hasUngrouped = true;
      } else {
        named.add(book.group);
      }
    }
    final List<String> sortedNamed = named.toList()..sort();
    return <String?>[
      null,
      ...sortedNamed,
      if (hasUngrouped && sortedNamed.isNotEmpty) '',
    ];
  }

  List<ShelfBook> get _visibleBooks {
    final List<ShelfBook> filtered = <ShelfBook>[
      for (final ShelfBook book in _books)
        if (_selectedGroup == null || book.group == _selectedGroup) book,
    ];
    filtered.sort((ShelfBook a, ShelfBook b) {
      if (a.pinned != b.pinned) return a.pinned ? -1 : 1;
      if (a.sortOrder != b.sortOrder) return b.sortOrder.compareTo(a.sortOrder);
      switch (_sort) {
        case BookshelfSortMode.pinnedAndRecent:
          return b.updatedAt.compareTo(a.updatedAt);
        case BookshelfSortMode.title:
          return a.name.compareTo(b.name);
        case BookshelfSortMode.unread:
          return b.unread.compareTo(a.unread);
      }
    });
    return filtered;
  }

  void _openBook(ShelfBook book) {
    if (_manageMode) {
      setState(() {
        if (!_selectedKeys.add(book.bookKey)) {
          _selectedKeys.remove(book.bookKey);
        }
      });
      return;
    }
    if (book.urlId == null || book.bookUrl.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('该书籍缺少书源信息，请通过搜索重新关联')),
      );
      return;
    }
    final BookRef ref = BookRef(
      bookKey: book.bookKey,
      urlId: book.urlId!,
      bookUrl: book.bookUrl,
      name: book.name,
      author: book.author,
    );
    unawaited(
      Navigator.of(context)
          .push<void>(
            MaterialPageRoute<void>(
              builder: (BuildContext context) => BookDetailScreen(ref: ref),
            ),
          )
          .then((_) {
        if (mounted) unawaited(_loadShelf());
      }),
    );
  }

  Future<void> _togglePin(ShelfBook book) async {
    final FunreadApi api = AppScope.of(context).api;
    try {
      await api.shelf.patch(book.bookKey, pinned: !book.pinned);
      if (!mounted) return;
      await _loadShelf();
    } on ApiException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error.message)));
    }
  }

  Future<void> _editBookDialog(ShelfBook book) async {
    final TextEditingController nameCtrl = TextEditingController(text: book.name);
    final TextEditingController authorCtrl =
        TextEditingController(text: book.author);
    final TextEditingController groupCtrl =
        TextEditingController(text: book.group);
    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: const Text('编辑书籍信息'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            TextField(
              controller: nameCtrl,
              decoration: const InputDecoration(labelText: '书名'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: authorCtrl,
              decoration: const InputDecoration(labelText: '作者'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: groupCtrl,
              decoration: const InputDecoration(
                labelText: '分组',
                hintText: '留空为未分组',
              ),
            ),
          ],
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('保存'),
          ),
        ],
      ),
    );
    final String nextName = nameCtrl.text.trim();
    final String nextAuthor = authorCtrl.text.trim();
    final String nextGroup = groupCtrl.text.trim();
    nameCtrl.dispose();
    authorCtrl.dispose();
    groupCtrl.dispose();
    if (ok != true || !mounted) return;
    try {
      await AppScope.of(context).api.shelf.patch(
            book.bookKey,
            name: nextName.isEmpty ? null : nextName,
            author: nextAuthor.isEmpty ? null : nextAuthor,
            group: nextGroup,
          );
      if (!mounted) return;
      await _loadShelf();
    } on ApiException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error.message)));
    }
  }

  Future<void> _batchMoveGroup() async {
    if (_selectedKeys.isEmpty) return;
    final TextEditingController ctrl = TextEditingController();
    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: const Text('移动到分组'),
        content: TextField(
          controller: ctrl,
          decoration: const InputDecoration(
            labelText: '目标分组名',
            hintText: '留空则移入未分组',
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('确定'),
          ),
        ],
      ),
    );
    final String group = ctrl.text.trim();
    ctrl.dispose();
    if (ok != true || !mounted) return;
    try {
      await AppScope.of(context)
          .api
          .shelf
          .assignGroup(_selectedKeys.toList(), group);
      if (!mounted) return;
      setState(() {
        _manageMode = false;
        _selectedKeys.clear();
      });
      await _loadShelf();
    } on ApiException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error.message)));
    }
  }

  Future<void> _batchDelete() async {
    if (_selectedKeys.isEmpty) return;
    final List<String> keys = _selectedKeys.toList();
    final AppServices services = AppScope.of(context);
    try {
      await services.api.shelf.batchDelete(keys);
      for (final String key in keys) {
        await services.offline.clearBook(key);
      }
      if (!mounted) return;
      setState(() {
        _manageMode = false;
        _selectedKeys.clear();
      });
      await _loadShelf();
    } on ApiException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error.message)));
    }
  }

  void _showBookActions(ShelfBook book) {
    final AppServices services = AppScope.of(context);
    unawaited(
      showModalBottomSheet<void>(
        context: context,
        builder: (BuildContext sheetContext) {
          return SafeArea(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                ListTile(
                  title: Text(
                    book.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  subtitle: Text(book.author.isEmpty ? '未知作者' : book.author),
                ),
                const Divider(),
                ListTile(
                  leading: const Icon(Icons.push_pin_outlined),
                  title: Text(book.pinned ? '取消置顶' : '置顶书籍'),
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    unawaited(_togglePin(book));
                  },
                ),
                ListTile(
                  leading: const FunReadIcon('ic_edit', size: 22),
                  title: const Text('编辑信息 / 分组'),
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    unawaited(_editBookDialog(book));
                  },
                ),
                ListTile(
                  leading: const FunReadIcon('ic_clear_all', size: 22),
                  title: const Text('清理本书本地缓存'),
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    unawaited(services.offline.clearBook(book.bookKey));
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('已清理《${book.name}》本地离线缓存')),
                    );
                  },
                ),
                ListTile(
                  leading: const Icon(
                    Icons.delete_outline,
                    color: DesignTokens.arcoDanger,
                  ),
                  title: const Text(
                    '移出书架',
                    style: TextStyle(color: DesignTokens.arcoDanger),
                  ),
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    unawaited(_removeSingleBook(book));
                  },
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Future<void> _removeSingleBook(ShelfBook book) async {
    final AppServices services = AppScope.of(context);
    try {
      await services.api.shelf.remove(book.bookKey);
      await services.offline.clearBook(book.bookKey);
      if (!mounted) return;
      await _loadShelf();
    } on ApiException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error.message)));
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final AppColors colors = AppColors.of(context);
    final OfflineDownloadController offline = AppScope.of(context).offline;
    final List<String?> groups = _groupTabs;

    return Scaffold(
      appBar: AppBar(
        title: Text(_manageMode ? '已选 ${_selectedKeys.length} 本' : '书架'),
        leading: _manageMode
            ? IconButton(
                onPressed: () => setState(() {
                  _manageMode = false;
                  _selectedKeys.clear();
                }),
                icon: const Icon(Icons.close),
              )
            : null,
        actions: _manageMode
            ? <Widget>[
                TextButton(
                  onPressed: () {
                    final List<ShelfBook> visible = _visibleBooks;
                    setState(() {
                      if (_selectedKeys.length == visible.length) {
                        _selectedKeys.clear();
                      } else {
                        _selectedKeys
                          ..clear()
                          ..addAll(visible.map((ShelfBook b) => b.bookKey));
                      }
                    });
                  },
                  child: const Text('全选'),
                ),
              ]
            : <Widget>[
                IconButton(
                  tooltip: '搜索',
                  onPressed: widget.onOpenSearch,
                  icon: const FunReadIcon('ic_search', size: 22),
                ),
                IconButton(
                  tooltip:
                      _layout == BookshelfLayoutMode.list ? '切换网格视图' : '切换列表视图',
                  onPressed: () => setState(() {
                    _layout = _layout == BookshelfLayoutMode.list
                        ? BookshelfLayoutMode.grid
                        : BookshelfLayoutMode.list;
                  }),
                  icon: FunReadIcon(
                    _layout == BookshelfLayoutMode.list
                        ? 'ic_layout_video'
                        : 'ic_layout_list',
                    size: 22,
                  ),
                ),
                PopupMenuButton<String>(
                  tooltip: '书架菜单',
                  onSelected: (String value) {
                    switch (value) {
                      case 'update':
                        unawaited(_loadShelf(checkUpdates: true));
                      case 'manage':
                        setState(() {
                          _manageMode = true;
                          _selectedKeys.clear();
                        });
                      case 'sort_recent':
                        setState(() => _sort = BookshelfSortMode.pinnedAndRecent);
                      case 'sort_title':
                        setState(() => _sort = BookshelfSortMode.title);
                      case 'sort_unread':
                        setState(() => _sort = BookshelfSortMode.unread);
                      case 'storage':
                        widget.onOpenStorageManage?.call();
                    }
                  },
                  itemBuilder: (BuildContext context) =>
                      const <PopupMenuEntry<String>>[
                    PopupMenuItem<String>(value: 'update', child: Text('检查更新')),
                    PopupMenuItem<String>(value: 'manage', child: Text('书架管理')),
                    PopupMenuDivider(),
                    PopupMenuItem<String>(
                      value: 'sort_recent',
                      child: Text('按最近阅读排序'),
                    ),
                    PopupMenuItem<String>(
                      value: 'sort_title',
                      child: Text('按书名排序'),
                    ),
                    PopupMenuItem<String>(
                      value: 'sort_unread',
                      child: Text('按未读数排序'),
                    ),
                    PopupMenuDivider(),
                    PopupMenuItem<String>(
                      value: 'storage',
                      child: Text('本地离线缓存管理'),
                    ),
                  ],
                ),
              ],
      ),
      body: Column(
        children: <Widget>[
          if (groups.length > 1)
            SizedBox(
              height: 40,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(
                  horizontal: DesignTokens.spacingLg,
                  vertical: 4,
                ),
                itemCount: groups.length,
                separatorBuilder: (BuildContext context, int index) =>
                    const SizedBox(width: 8),
                itemBuilder: (BuildContext context, int index) {
                  final String? group = groups[index];
                  final String label = group == null
                      ? '全部'
                      : (group.isEmpty ? '未分组' : group);
                  final bool active = _selectedGroup == group;
                  return ChoiceChip(
                    label: Text(label),
                    selected: active,
                    visualDensity: VisualDensity.compact,
                    onSelected: (_) => setState(() => _selectedGroup = group),
                  );
                },
              ),
            ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: () => _loadShelf(checkUpdates: true),
              child: ListenableBuilder(
                listenable: offline,
                builder: (BuildContext context, Widget? child) =>
                    _buildBody(colors, offline),
              ),
            ),
          ),
        ],
      ),
      bottomNavigationBar: _manageMode
          ? Material(
              color: colors.bottomBackground,
              child: SafeArea(
                top: false,
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  child: Row(
                    children: <Widget>[
                      Expanded(
                        child: OutlinedButton(
                          onPressed: _selectedKeys.isEmpty
                              ? null
                              : () => unawaited(_batchMoveGroup()),
                          child: const Text('移动分组'),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: FilledButton(
                          style: FilledButton.styleFrom(
                            backgroundColor: DesignTokens.arcoDanger,
                          ),
                          onPressed: _selectedKeys.isEmpty
                              ? null
                              : () => unawaited(_batchDelete()),
                          child: const Text('批量移出'),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            )
          : null,
    );
  }

  Widget _buildBody(AppColors colors, OfflineDownloadController offline) {
    if (_loading && _books.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null && _books.isEmpty) {
      return ListView(
        children: <Widget>[
          const SizedBox(height: 120),
          Center(
            child: Padding(
              padding: const EdgeInsets.all(DesignTokens.spacingXl),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text(
                    _error!,
                    textAlign: TextAlign.center,
                    style: TextStyle(color: colors.secondaryText),
                  ),
                  const SizedBox(height: DesignTokens.spacingMd),
                  OutlinedButton(
                    onPressed: () => unawaited(_loadShelf()),
                    child: const Text('重试'),
                  ),
                ],
              ),
            ),
          ),
        ],
      );
    }

    final List<ShelfBook> visible = _visibleBooks;
    if (visible.isEmpty) {
      return ListView(
        children: <Widget>[
          const SizedBox(height: 120),
          Center(
            child: Padding(
              padding: const EdgeInsets.all(DesignTokens.spacingXl),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  FunReadIcon(
                    'ic_bottom_books_e',
                    size: 48,
                    color: colors.textDisabled,
                  ),
                  const SizedBox(height: DesignTokens.spacingMd),
                  Text(
                    '书架还是空的',
                    style: TextStyle(
                      color: colors.primaryText,
                      fontSize: 15,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: DesignTokens.spacingXs),
                  Text(
                    '去搜索添加你想读的小说吧',
                    style: TextStyle(color: colors.secondaryText, fontSize: 13),
                  ),
                  const SizedBox(height: DesignTokens.spacingLg),
                  FilledButton(
                    onPressed: widget.onOpenSearch,
                    child: const Text('去搜索'),
                  ),
                ],
              ),
            ),
          ),
        ],
      );
    }

    if (_layout == BookshelfLayoutMode.grid) {
      return LayoutBuilder(
        builder: (BuildContext context, BoxConstraints constraints) {
          final int columns = math.max(
            3,
            math.min(6, (constraints.maxWidth / 128).floor()),
          );
          return GridView.builder(
            padding: const EdgeInsets.all(DesignTokens.spacingMd),
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: columns,
              crossAxisSpacing: 12,
              mainAxisSpacing: 14,
              childAspectRatio: 0.62,
            ),
            itemCount: visible.length,
            itemBuilder: (BuildContext context, int index) {
              final ShelfBook book = visible[index];
              final int cachedCount =
                  offline.cachedIndexesSync(book.bookKey).length;
              return _GridBookCard(
                book: book,
                colors: colors,
                cachedCount: cachedCount,
                manageMode: _manageMode,
                selected: _selectedKeys.contains(book.bookKey),
                onTap: () => _openBook(book),
                onLongPress: () => _showBookActions(book),
              );
            },
          );
        },
      );
    }

    return ListView.separated(
      itemCount: visible.length,
      separatorBuilder: (BuildContext context, int index) => const Divider(),
      itemBuilder: (BuildContext context, int index) {
        final ShelfBook book = visible[index];
        final int cachedCount = offline.cachedIndexesSync(book.bookKey).length;
        final String readingHint = book.progress != null &&
                book.progress!.chapterName.isNotEmpty
            ? '读至：${book.progress!.chapterName}'
            : (book.author.isNotEmpty ? book.author : '未开始阅读');
        return ListTile(
          contentPadding: const EdgeInsets.symmetric(
            horizontal: DesignTokens.spacingLg,
            vertical: DesignTokens.spacingXs,
          ),
          leading: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              if (_manageMode)
                Checkbox(
                  value: _selectedKeys.contains(book.bookKey),
                  onChanged: (_) => _openBook(book),
                ),
              ClipRRect(
                borderRadius: DesignTokens.borderRadiusSm,
                child: BookCover(url: book.coverUrl, width: 48, height: 68),
              ),
            ],
          ),
          title: Row(
            children: <Widget>[
              if (book.pinned) ...<Widget>[
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                  margin: const EdgeInsets.only(right: 6),
                  decoration: BoxDecoration(
                    color: colors.accent.withValues(alpha: 0.14),
                    borderRadius: DesignTokens.borderRadiusSm,
                  ),
                  child: Text(
                    '置顶',
                    style: TextStyle(color: colors.accent, fontSize: 10),
                  ),
                ),
              ],
              Expanded(
                child: Text(
                  book.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          subtitle: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              const SizedBox(height: 2),
              Text(
                readingHint,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: colors.secondaryText, fontSize: 12),
              ),
              Row(
                children: <Widget>[
                  if (book.lastChapter.isNotEmpty)
                    Expanded(
                      child: Text(
                        '最新：${book.lastChapter}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style:
                            TextStyle(color: colors.summaryText, fontSize: 12),
                      ),
                    ),
                  if (cachedCount > 0)
                    Padding(
                      padding: const EdgeInsets.only(left: 6),
                      child: Text(
                        '离线 $cachedCount 章',
                        style: TextStyle(color: colors.accent, fontSize: 11),
                      ),
                    ),
                ],
              ),
            ],
          ),
          trailing: book.unread > 0
              ? Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: colors.accent,
                    borderRadius: DesignTokens.borderRadiusSm,
                  ),
                  child: Text(
                    '${book.unread}',
                    style: const TextStyle(color: Colors.white, fontSize: 11),
                  ),
                )
              : null,
          onTap: () => _openBook(book),
          onLongPress: _manageMode ? null : () => _showBookActions(book),
        );
      },
    );
  }
}

class _GridBookCard extends StatelessWidget {
  const _GridBookCard({
    required this.book,
    required this.colors,
    required this.cachedCount,
    required this.manageMode,
    required this.selected,
    required this.onTap,
    required this.onLongPress,
  });

  final ShelfBook book;
  final AppColors colors;
  final int cachedCount;
  final bool manageMode;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      onLongPress: manageMode ? null : onLongPress,
      borderRadius: DesignTokens.borderRadiusDefault,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Expanded(
            child: Stack(
              fit: StackFit.expand,
              children: <Widget>[
                ClipRRect(
                  borderRadius: DesignTokens.borderRadiusDefault,
                  child: BookCover(
                    url: book.coverUrl,
                    width: double.infinity,
                    height: double.infinity,
                  ),
                ),
                if (book.unread > 0)
                  Positioned(
                    top: 4,
                    right: 4,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 5,
                        vertical: 1,
                      ),
                      decoration: BoxDecoration(
                        color: colors.accent,
                        borderRadius: DesignTokens.borderRadiusSm,
                      ),
                      child: Text(
                        '${book.unread}',
                        style:
                            const TextStyle(color: Colors.white, fontSize: 10),
                      ),
                    ),
                  ),
                if (book.pinned)
                  Positioned(
                    top: 4,
                    left: 4,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 1,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.65),
                        borderRadius: DesignTokens.borderRadiusSm,
                      ),
                      child: const Text(
                        '置顶',
                        style: TextStyle(color: Colors.white, fontSize: 9),
                      ),
                    ),
                  ),
                if (cachedCount > 0)
                  Positioned(
                    bottom: 4,
                    right: 4,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 1,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.6),
                        borderRadius: DesignTokens.borderRadiusSm,
                      ),
                      child: Text(
                        '$cachedCount章',
                        style:
                            const TextStyle(color: Colors.white, fontSize: 9),
                      ),
                    ),
                  ),
                if (manageMode)
                  Positioned(
                    bottom: 4,
                    left: 4,
                    child: Icon(
                      selected
                          ? Icons.check_circle
                          : Icons.radio_button_unchecked,
                      color: selected ? colors.accent : Colors.white,
                      size: 20,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          Text(
            book.name,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: colors.primaryText,
              fontSize: 12,
              fontWeight: FontWeight.w500,
              height: 1.25,
            ),
          ),
        ],
      ),
    );
  }
}
