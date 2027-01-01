import 'dart:async';

import 'package:flutter/material.dart';

import '../../app_scope.dart';
import '../../config/app_config.dart';
import '../../state/auth_controller.dart';
import '../../state/theme_controller.dart';
import '../../theme/app_colors.dart';
import '../../theme/design_tokens.dart';
import '../bookshelf/bookshelf_screen.dart';
import '../config/all_bookmark_screen.dart';
import '../config/read_record_screen.dart';
import '../config/replace_rule_screen.dart';
import '../config/theme_config_screen.dart';
import '../explore/explore_screen.dart';
import '../home/home_screen.dart';
import '../offline/offline_storage_screen.dart';
import '../rss/rss_screens.dart';
import '../search_screen.dart';
import '../source/book_source_screens.dart';
import '../widgets/funread_icon.dart';
import 'main_nav.dart';

/// 1:1 复刻 funread-android `MainScreen`：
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

  void _push(Widget page) {
    unawaited(
      Navigator.of(context).push<void>(
        MaterialPageRoute<void>(builder: (BuildContext context) => page),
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
        HomeScreen(
          onOpenSearch: () => _push(const SearchScreen()),
          onSwitchTab: (int i) => _selectTab(i, isEInk: colors.isEInk),
        ),
        BookshelfScreen(
          onOpenSearch: () => _push(const SearchScreen()),
          onOpenStorageManage: () => _push(const OfflineStorageScreen()),
        ),
        ExploreScreen(onOpenSearch: () => _push(const SearchScreen())),
        _MyTab(onPush: _push),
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

/// 1:1 对齐 funread-android `MyConfigScreen` 分组布局与全功能入口。
class _MyTab extends StatelessWidget {
  const _MyTab({required this.onPush});

  final ValueChanged<Widget> onPush;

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

  void _showAbout(BuildContext context) {
    showAboutDialog(
      context: context,
      applicationName: AppConfig.appName,
      applicationVersion: '0.2.0',
      children: const <Widget>[
        Text(
          'FunRead 全端 Flutter 客户端：1:1 复刻 funread-android 界面，'
          '所有规则解析与书源管理由 funread-server 承接，支持单本小说本地离线缓存。',
        ),
      ],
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
                icon: 'ic_interface_setting',
                title: '主题与外观设置',
                subtitle: '强调色预设、底栏样式与云端偏好同步',
                onTap: () => onPush(const ThemeConfigScreen()),
              ),
              _ConfigTile(
                icon: 'ic_download_line',
                title: '本地离线缓存',
                subtitle: '查看单本缓存章数、占用空间与清理',
                onTap: () => onPush(const OfflineStorageScreen()),
              ),
              _ConfigTile(
                icon: 'ic_web_outline',
                title: 'RSS 订阅',
                subtitle: '管理 Feed 与 Legado RSS 订阅源',
                onTap: () => onPush(const RssListScreen()),
              ),
              const Divider(),
              const _SectionHeader(title: '管理与记录'),
              _ConfigTile(
                icon: 'ic_cfg_source',
                title: '书源管理与调试',
                subtitle: '搜索、启停、JSON 导入与单源全链路追踪',
                onTap: () => onPush(const BookSourceManageScreen()),
              ),
              _ConfigTile(
                icon: 'ic_cfg_replace',
                title: '替换净化',
                subtitle: '管理服务端正文净化规则与即时正则测试',
                onTap: () => onPush(const ReplaceRuleScreen()),
              ),
              _ConfigTile(
                icon: 'ic_bookmark',
                title: '所有书签',
                subtitle: '跨书搜索、笔记编辑与 Markdown 导出',
                onTap: () => onPush(const AllBookmarkScreen()),
              ),
              _ConfigTile(
                icon: 'ic_history',
                title: '阅读记录',
                subtitle: '月度阅读热力图与书籍阅读时长统计',
                onTap: () => onPush(const ReadRecordScreen()),
              ),
              const Divider(),
              const _SectionHeader(title: '关于'),
              _ConfigTile(
                icon: 'ic_cfg_about',
                title: '关于 ${AppConfig.appName}',
                subtitle: '跨平台 Flutter 客户端（全后端驱动 + 本地单本缓存）',
                onTap: () => _showAbout(context),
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
