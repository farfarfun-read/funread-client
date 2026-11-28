import 'dart:async';

import 'package:flutter/material.dart';

import '../../api/funread_api.dart';
import '../../app_scope.dart';
import '../../config/app_config.dart';
import '../../models/models.dart';
import '../../state/auth_controller.dart';
import '../../state/theme_controller.dart';
import '../../theme/app_colors.dart';
import '../../theme/design_tokens.dart';
import '../book_cover.dart';
import '../book_detail_screen.dart';
import '../search_screen.dart';
import '../widgets/funread_icon.dart';
import 'main_nav.dart';

/// 1:1 复刻 funread-app `MainScreen`：
/// 4 Tab（主页 / 书架[默认] / 发现 / 我的）+ PageView + 窄屏底栏 / 宽屏左侧 72dp NavRail。
class MainScreen extends StatefulWidget {
  const MainScreen({
    this.initialTab = MainNavTab.bookshelf,
    super.key,
  });

  final MainNavTab initialTab;

  @override
  State<MainScreen> createState() => _MainScreenState();
}

class _MainScreenState extends State<MainScreen> {
  late int _currentIndex = widget.initialTab.index;
  late final PageController _pageController =
      PageController(initialPage: widget.initialTab.index);

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  void _selectTab(int index, {required bool isEInk}) {
    if (index == _currentIndex) return;
    setState(() => _currentIndex = index);
    if (isEInk) {
      _pageController.jumpToPage(index);
    } else {
      unawaited(
        _pageController.animateToPage(
          index,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
        ),
      );
    }
  }

  void _openSearch() {
    unawaited(
      Navigator.of(context).push<void>(
        MaterialPageRoute<void>(
          builder: (BuildContext context) => const SearchScreen(),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final AppServices services = AppScope.of(context);
    final AppColors colors = AppColors.of(context);
    final bool isWide = MediaQuery.sizeOf(context).shortestSide >=
        DesignTokens.wideScreenMinWidth;

    final Widget pager = PageView(
      controller: _pageController,
      onPageChanged: (int page) {
        if (page != _currentIndex) {
          setState(() => _currentIndex = page);
        }
      },
      children: <Widget>[
        _HomeTab(onOpenSearch: _openSearch),
        _BookshelfTab(onOpenSearch: _openSearch),
        _ExploreTab(onOpenSearch: _openSearch),
        const _MyTab(),
      ],
    );

    return ListenableBuilder(
      listenable: services.theme,
      builder: (BuildContext context, Widget? child) {
        final AppThemeConfig themeConfig = services.theme.config;
        if (isWide) {
          return Scaffold(
            body: Row(
              children: <Widget>[
                MainNavRail(
                  currentIndex: _currentIndex,
                  config: themeConfig,
                  onSelect: (int i) => _selectTab(i, isEInk: colors.isEInk),
                ),
                Expanded(child: pager),
              ],
            ),
          );
        }
        return Scaffold(
          body: pager,
          bottomNavigationBar: MainBottomBar(
            currentIndex: _currentIndex,
            config: themeConfig,
            onSelect: (int i) => _selectTab(i, isEInk: colors.isEInk),
          ),
        );
      },
    );
  }
}

class _HomeTab extends StatelessWidget {
  const _HomeTab({required this.onOpenSearch});

  final VoidCallback onOpenSearch;

  @override
  Widget build(BuildContext context) {
    final AppColors colors = AppColors.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('主页'),
        actions: <Widget>[
          IconButton(
            tooltip: '搜索',
            onPressed: onOpenSearch,
            icon: const FunReadIcon('ic_search', size: 22),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(DesignTokens.spacingLg),
        children: <Widget>[
          InkWell(
            onTap: onOpenSearch,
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
          const SizedBox(height: DesignTokens.spacingLg),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(DesignTokens.spacingLg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    '欢迎使用 FunRead',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: DesignTokens.spacingDefault),
                  Text(
                    '所有书源解析、搜索聚合与进度同步由后端服务统一驱动，客户端专注阅读体验与本地单本离线缓存。',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _BookshelfTab extends StatefulWidget {
  const _BookshelfTab({required this.onOpenSearch});

  final VoidCallback onOpenSearch;

  @override
  State<_BookshelfTab> createState() => _BookshelfTabState();
}

class _BookshelfTabState extends State<_BookshelfTab>
    with AutomaticKeepAliveClientMixin<_BookshelfTab> {
  List<ShelfBook> _books = const <ShelfBook>[];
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
    unawaited(_loadShelf());
  }

  Future<void> _loadShelf() async {
    final FunreadApi api = AppScope.of(context).api;
    if (!_loading || _error != null) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final List<ShelfBook> items = await api.shelf.list();
      if (!mounted) return;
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

  void _openBook(ShelfBook book) {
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
      Navigator.of(context).push<void>(
        MaterialPageRoute<void>(
          builder: (BuildContext context) => BookDetailScreen(ref: ref),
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
        title: const Text('书架'),
        actions: <Widget>[
          IconButton(
            tooltip: '搜索',
            onPressed: widget.onOpenSearch,
            icon: const FunReadIcon('ic_search', size: 22),
          ),
          IconButton(
            tooltip: '刷新书架',
            onPressed: _loading ? null : () => unawaited(_loadShelf()),
            icon: const FunReadIcon('ic_refresh_black_24dp', size: 22),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _loadShelf,
        child: _buildBody(colors),
      ),
    );
  }

  Widget _buildBody(AppColors colors) {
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
    if (_books.isEmpty) {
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

    return ListView.separated(
      itemCount: _books.length,
      separatorBuilder: (BuildContext context, int index) => const Divider(),
      itemBuilder: (BuildContext context, int index) {
        final ShelfBook book = _books[index];
        final String readingHint = book.progress != null &&
                book.progress!.chapterName.isNotEmpty
            ? '读至：${book.progress!.chapterName}'
            : (book.author.isNotEmpty ? book.author : '未开始阅读');
        return ListTile(
          contentPadding: const EdgeInsets.symmetric(
            horizontal: DesignTokens.spacingLg,
            vertical: DesignTokens.spacingXs,
          ),
          leading: ClipRRect(
            borderRadius: DesignTokens.borderRadiusSm,
            child: BookCover(url: book.coverUrl, width: 48, height: 68),
          ),
          title: Text(
            book.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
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
              if (book.lastChapter.isNotEmpty)
                Text(
                  '最新：${book.lastChapter}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: colors.summaryText, fontSize: 12),
                ),
            ],
          ),
          trailing: book.unread > 0
              ? Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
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
        );
      },
    );
  }
}

class _ExploreTab extends StatelessWidget {
  const _ExploreTab({required this.onOpenSearch});

  final VoidCallback onOpenSearch;

  @override
  Widget build(BuildContext context) {
    final AppColors colors = AppColors.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('发现'),
        actions: <Widget>[
          IconButton(
            tooltip: '搜索',
            onPressed: onOpenSearch,
            icon: const FunReadIcon('ic_search', size: 22),
          ),
        ],
      ),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(DesignTokens.spacingXl),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              FunReadIcon(
                'ic_bottom_explore_e',
                size: 48,
                color: colors.textDisabled,
              ),
              const SizedBox(height: DesignTokens.spacingMd),
              Text(
                '书源发现与分类榜单',
                style: TextStyle(
                  color: colors.primaryText,
                  fontSize: 15,
                  fontWeight: FontWeight.w500,
                ),
              ),
              const SizedBox(height: DesignTokens.spacingXs),
              Text(
                '正在接入服务端书源发现频道，当前可先使用全源聚合搜索。',
                textAlign: TextAlign.center,
                style: TextStyle(color: colors.secondaryText, fontSize: 13),
              ),
              const SizedBox(height: DesignTokens.spacingLg),
              OutlinedButton(
                onPressed: onOpenSearch,
                child: const Text('打开搜索'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 1:1 对齐 funread-app `MyConfigScreen` 分组布局。
class _MyTab extends StatelessWidget {
  const _MyTab();

  void _showThemeDialog(BuildContext context, ThemeController controller) {
    unawaited(
      showDialog<void>(
        context: context,
        builder: (BuildContext dialogContext) {
          return SimpleDialog(
            title: const Text('主题模式'),
            children: <Widget>[
              for (final AppThemeMode mode in AppThemeMode.values)
                SimpleDialogOption(
                  onPressed: () {
                    unawaited(controller.setMode(mode));
                    Navigator.of(dialogContext).pop();
                  },
                  child: Row(
                    children: <Widget>[
                      Expanded(child: Text(mode.label)),
                      if (controller.mode == mode)
                        FunReadIcon(
                          'ic_check',
                          size: 18,
                          color: AppColors.of(dialogContext).accent,
                        ),
                    ],
                  ),
                ),
            ],
          );
        },
      ),
    );
  }

  void _showComingSoon(BuildContext context, String feature) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('$feature 将在后续里程碑接入')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final AppServices services = AppScope.of(context);
    final AuthController auth = services.auth;
    final ThemeController theme = services.theme;
    final AppColors colors = AppColors.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('我的'),
        actions: <Widget>[
          IconButton(
            tooltip: '退出登录',
            onPressed: () => unawaited(auth.logout()),
            icon: const Icon(Icons.logout, size: 22),
          ),
        ],
      ),
      body: ListenableBuilder(
        listenable: Listenable.merge(<Listenable>[auth, theme]),
        builder: (BuildContext context, Widget? child) {
          return ListView(
            children: <Widget>[
              Container(
                margin: const EdgeInsets.all(DesignTokens.spacingLg),
                padding: const EdgeInsets.all(DesignTokens.spacingLg),
                decoration: BoxDecoration(
                  color: colors.bottomBackground,
                  borderRadius: DesignTokens.borderRadiusDefault,
                ),
                child: Row(
                  children: <Widget>[
                    CircleAvatar(
                      radius: 22,
                      backgroundColor: colors.accent.withValues(alpha: 0.14),
                      child: FunReadIcon(
                        'ic_bottom_person_s',
                        size: 24,
                        color: colors.accent,
                      ),
                    ),
                    const SizedBox(width: DesignTokens.spacingMd),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            auth.session.displayName,
                            style: TextStyle(
                              color: colors.primaryText,
                              fontSize: 16,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            auth.baseUrl.isEmpty ? '当前站点' : auth.baseUrl,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: colors.secondaryText,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                    TextButton(
                      onPressed: () => unawaited(auth.logout()),
                      child: const Text('退出'),
                    ),
                  ],
                ),
              ),
              const _SectionHeader(title: '设置'),
              _ConfigTile(
                icon: 'ic_cfg_theme',
                title: '主题模式',
                subtitle: theme.mode.label,
                onTap: () => _showThemeDialog(context, theme),
              ),
              _ConfigTile(
                icon: 'ic_cfg_backup',
                title: '备份与恢复',
                subtitle: '服务端同步与配置导出',
                onTap: () => _showComingSoon(context, '备份与恢复'),
              ),
              _ConfigTile(
                icon: 'ic_cfg_web',
                title: 'Web 服务',
                subtitle: '局域网访问与接口地址',
                onTap: () => _showComingSoon(context, 'Web 服务'),
              ),
              _ConfigTile(
                icon: 'ic_other_setting',
                title: '其他设置',
                onTap: () => _showComingSoon(context, '其他设置'),
              ),
              const Divider(),
              const _SectionHeader(title: '管理与记录'),
              _ConfigTile(
                icon: 'ic_cfg_source',
                title: '书源管理',
                onTap: () => _showComingSoon(context, '书源管理'),
              ),
              _ConfigTile(
                icon: 'ic_cfg_replace',
                title: '替换净化',
                onTap: () => _showComingSoon(context, '替换净化'),
              ),
              _ConfigTile(
                icon: 'ic_bookmark',
                title: '书签',
                onTap: () => _showComingSoon(context, '书签'),
              ),
              _ConfigTile(
                icon: 'ic_history',
                title: '阅读记录',
                onTap: () => _showComingSoon(context, '阅读记录'),
              ),
              const Divider(),
              const _SectionHeader(title: '关于'),
              _ConfigTile(
                icon: 'ic_cfg_about',
                title: '关于 ${AppConfig.appName}',
                subtitle: '跨平台 Flutter 客户端（全后端驱动 + 本地单本缓存）',
                onTap: () => _showComingSoon(context, '关于页面'),
              ),
              const SizedBox(height: DesignTokens.spacingXl),
            ],
          );
        },
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    final AppColors colors = AppColors.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        DesignTokens.spacingLg,
        DesignTokens.spacingMd,
        DesignTokens.spacingLg,
        DesignTokens.spacingXs,
      ),
      child: Text(
        title,
        style: TextStyle(
          color: colors.accent,
          fontSize: 12,
          fontWeight: FontWeight.w500,
        ),
      ),
    );
  }
}

class _ConfigTile extends StatelessWidget {
  const _ConfigTile({
    required this.icon,
    required this.title,
    required this.onTap,
    this.subtitle,
  });

  final String icon;
  final String title;
  final String? subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final AppColors colors = AppColors.of(context);
    return ListTile(
      leading: FunReadIcon(icon, size: 22, color: colors.controlNormal),
      title: Text(title, style: TextStyle(color: colors.primaryText)),
      subtitle: subtitle == null
          ? null
          : Text(
              subtitle!,
              style: TextStyle(color: colors.secondaryText, fontSize: 12),
            ),
      trailing: FunReadIcon(
        'ic_arrow_right',
        size: 18,
        color: colors.summaryText,
      ),
      onTap: onTap,
    );
  }
}
