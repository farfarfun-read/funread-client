import 'dart:async';

import 'package:flutter/material.dart';

import '../../api/funread_api.dart';
import '../../app_scope.dart';
import '../../models/models.dart';
import '../../theme/app_colors.dart';
import '../../theme/design_tokens.dart';
import '../book_cover.dart';
import '../book_detail_screen.dart';
import '../explore/explore_screen.dart';
import '../offline/offline_storage_screen.dart';
import '../rss/rss_screens.dart';
import '../widgets/funread_icon.dart';

/// 1:1 对齐 funread-android `HomeScreen`：
/// 顶部搜索栏 + 可自定义开关/排序的首页板块（最近阅读 / 置顶发现 / 订阅动态），
/// 板块配置通过 `GET/PUT /api/v1/home/layout` 持久化到服务端。
class HomeScreen extends StatefulWidget {
  const HomeScreen({
    required this.onOpenSearch,
    required this.onSwitchTab,
    super.key,
  });

  final VoidCallback onOpenSearch;
  final ValueChanged<int> onSwitchTab;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen>
    with AutomaticKeepAliveClientMixin<HomeScreen> {
  static const List<String> _defaultSections = <String>[
    'recent',
    'pins',
    'shortcuts',
  ];

  List<String> _sections = _defaultSections;
  List<ShelfBook> _recentBooks = const <ShelfBook>[];
  List<ExplorePin> _pins = const <ExplorePin>[];
  bool _loading = true;
  bool _initialized = false;

  @override
  bool get wantKeepAlive => true;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialized) return;
    _initialized = true;
    unawaited(_loadAll());
  }

  Future<void> _loadAll() async {
    final FunreadApi api = AppScope.of(context).api;
    try {
      final List<Object?> results = await Future.wait<Object?>(<Future<Object?>>[
        api.shelf.list().catchError((_) => const <ShelfBook>[]),
        api.features.listExplorePins().catchError((_) => const <ExplorePin>[]),
        api.features.getHomeLayout().catchError((_) => <String, dynamic>{}),
      ]);
      if (!mounted) return;
      final List<ShelfBook> shelf = results[0] as List<ShelfBook>;
      final List<ExplorePin> pins = results[1] as List<ExplorePin>;
      final JsonMap layout = results[2] as JsonMap;
      final Object? rawSections = layout['sections'];
      final List<String> parsedSections = rawSections is List &&
              rawSections.isNotEmpty
          ? <String>[for (final Object? item in rawSections) '$item']
          : _defaultSections;
      setState(() {
        _recentBooks = shelf.take(8).toList();
        _pins = pins;
        _sections = parsedSections;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loading = false);
    }
  }

  Future<void> _editLayoutDialog() async {
    final Set<String> enabled = Set<String>.of(_sections);
    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) {
        return StatefulBuilder(
          builder: (BuildContext ctx, StateSetter setLocal) {
            return AlertDialog(
              title: const Text('自定义首页板块'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  CheckboxListTile(
                    value: enabled.contains('recent'),
                    title: const Text('继续阅读'),
                    onChanged: (bool? v) => setLocal(() {
                      if (v ?? false) {
                        enabled.add('recent');
                      } else {
                        enabled.remove('recent');
                      }
                    }),
                  ),
                  CheckboxListTile(
                    value: enabled.contains('pins'),
                    title: const Text('置顶发现'),
                    onChanged: (bool? v) => setLocal(() {
                      if (v ?? false) {
                        enabled.add('pins');
                      } else {
                        enabled.remove('pins');
                      }
                    }),
                  ),
                  CheckboxListTile(
                    value: enabled.contains('shortcuts'),
                    title: const Text('快捷入口'),
                    onChanged: (bool? v) => setLocal(() {
                      if (v ?? false) {
                        enabled.add('shortcuts');
                      } else {
                        enabled.remove('shortcuts');
                      }
                    }),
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
            );
          },
        );
      },
    );
    if (ok != true || !mounted) return;
    final List<String> next = <String>[
      for (final String id in _defaultSections)
        if (enabled.contains(id)) id,
    ];
    setState(() => _sections = next);
    try {
      await AppScope.of(context)
          .api
          .features
          .saveHomeLayout(<String, dynamic>{'sections': next});
    } on ApiException {
      // 离线时不阻断本地展示。
    }
  }

  void _openBook(ShelfBook book) {
    if (book.urlId == null || book.bookUrl.isEmpty) return;
    unawaited(
      Navigator.of(context).push<void>(
        MaterialPageRoute<void>(
          builder: (BuildContext context) => BookDetailScreen(
            ref: BookRef(
              bookKey: book.bookKey,
              urlId: book.urlId!,
              bookUrl: book.bookUrl,
              name: book.name,
              author: book.author,
            ),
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
        title: const Text('主页'),
        actions: <Widget>[
          IconButton(
            tooltip: '自定义板块',
            onPressed: () => unawaited(_editLayoutDialog()),
            icon: const FunReadIcon('ic_edit', size: 20),
          ),
          IconButton(
            tooltip: '搜索',
            onPressed: widget.onOpenSearch,
            icon: const FunReadIcon('ic_search', size: 22),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _loadAll,
        child: ListView(
          padding: const EdgeInsets.all(DesignTokens.spacingLg),
          children: <Widget>[
            InkWell(
              onTap: widget.onOpenSearch,
              borderRadius: DesignTokens.borderRadiusDefault,
              child: Container(
                height: DesignTokens.viewHeightLarge,
                padding: const EdgeInsets.symmetric(
                  horizontal: DesignTokens.spacingMd,
                ),
                decoration: BoxDecoration(
                  color: colors.bottomBackground,
                  borderRadius: DesignTokens.borderRadiusDefault,
                  border: Border.all(
                    color: colors.divider,
                    width: DesignTokens.strokeHairline,
                  ),
                ),
                child: Row(
                  children: <Widget>[
                    FunReadIcon(
                      'ic_search',
                      size: 18,
                      color: colors.secondaryText,
                    ),
                    const SizedBox(width: DesignTokens.spacingDefault),
                    Text(
                      '搜索书名、作者或书源',
                      style: TextStyle(
                        color: colors.secondaryText,
                        fontSize: 14,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (_loading) ...<Widget>[
              const SizedBox(height: 48),
              const Center(child: CircularProgressIndicator()),
            ] else ...<Widget>[
              for (final String section in _sections) ...<Widget>[
                const SizedBox(height: DesignTokens.spacingLg),
                if (section == 'recent') _buildRecentSection(colors),
                if (section == 'pins') _buildPinsSection(colors),
                if (section == 'shortcuts') _buildShortcutsSection(colors),
              ],
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildRecentSection(AppColors colors) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Row(
          children: <Widget>[
            Expanded(
              child: Text(
                '继续阅读',
                style: TextStyle(
                  color: colors.primaryText,
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            TextButton(
              onPressed: () => widget.onSwitchTab(1),
              child: const Text('查看书架'),
            ),
          ],
        ),
        if (_recentBooks.isEmpty)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(DesignTokens.spacingLg),
              child: Text(
                '书架暂无书籍，点击上方搜索框开始阅读。',
                style: TextStyle(color: colors.secondaryText, fontSize: 13),
              ),
            ),
          )
        else
          SizedBox(
            height: 152,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: _recentBooks.length,
              separatorBuilder: (BuildContext context, int index) =>
                  const SizedBox(width: 12),
              itemBuilder: (BuildContext context, int index) {
                final ShelfBook book = _recentBooks[index];
                return InkWell(
                  onTap: () => _openBook(book),
                  borderRadius: DesignTokens.borderRadiusDefault,
                  child: SizedBox(
                    width: 86,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        ClipRRect(
                          borderRadius: DesignTokens.borderRadiusDefault,
                          child: BookCover(
                            url: book.coverUrl,
                            width: 86,
                            height: 112,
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
                            height: 1.2,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
      ],
    );
  }

  Widget _buildPinsSection(AppColors colors) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Row(
          children: <Widget>[
            Expanded(
              child: Text(
                '置顶发现',
                style: TextStyle(
                  color: colors.primaryText,
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            TextButton(
              onPressed: () => widget.onSwitchTab(2),
              child: const Text('全部发现'),
            ),
          ],
        ),
        if (_pins.isEmpty)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(DesignTokens.spacingLg),
              child: Text(
                '在「发现」页长按任意书源分类即可置顶到主页。',
                style: TextStyle(color: colors.secondaryText, fontSize: 13),
              ),
            ),
          )
        else
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: <Widget>[
              for (final ExplorePin pin in _pins)
                ActionChip(
                  label: Text('${pin.sourceName} · ${pin.kindName}'),
                  onPressed: () {
                    unawaited(
                      Navigator.of(context).push<void>(
                        MaterialPageRoute<void>(
                          builder: (BuildContext context) => ExploreShowScreen(
                            urlId: pin.urlId,
                            sourceName: pin.sourceName,
                            kindName: pin.kindName,
                            kindUrl: pin.kindUrl,
                          ),
                        ),
                      ),
                    );
                  },
                ),
            ],
          ),
      ],
    );
  }

  Widget _buildShortcutsSection(AppColors colors) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          '快捷入口',
          style: TextStyle(
            color: colors.primaryText,
            fontSize: 15,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: DesignTokens.spacingDefault),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: <Widget>[
            _ShortcutTile(
              icon: 'ic_web_outline',
              label: 'RSS 订阅',
              colors: colors,
              onTap: () => unawaited(
                Navigator.of(context).push<void>(
                  MaterialPageRoute<void>(
                    builder: (BuildContext context) => const RssListScreen(),
                  ),
                ),
              ),
            ),
            _ShortcutTile(
              icon: 'ic_download_line',
              label: '本地缓存',
              colors: colors,
              onTap: () => unawaited(
                Navigator.of(context).push<void>(
                  MaterialPageRoute<void>(
                    builder: (BuildContext context) =>
                        const OfflineStorageScreen(),
                  ),
                ),
              ),
            ),
            _ShortcutTile(
              icon: 'ic_bottom_explore_s',
              label: '发现榜单',
              colors: colors,
              onTap: () => widget.onSwitchTab(2),
            ),
          ],
        ),
      ],
    );
  }
}

class _ShortcutTile extends StatelessWidget {
  const _ShortcutTile({
    required this.icon,
    required this.label,
    required this.colors,
    required this.onTap,
  });

  final String icon;
  final String label;
  final AppColors colors;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: DesignTokens.borderRadiusDefault,
      child: Container(
        width: 108,
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 10),
        decoration: BoxDecoration(
          color: colors.bottomBackground,
          borderRadius: DesignTokens.borderRadiusDefault,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            FunReadIcon(icon, size: 22, color: colors.accent),
            const SizedBox(height: 6),
            Text(
              label,
              style: TextStyle(color: colors.primaryText, fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }
}
