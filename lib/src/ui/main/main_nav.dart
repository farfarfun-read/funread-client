import 'package:flutter/material.dart';

import '../../theme/app_colors.dart';
import '../../theme/design_tokens.dart';
import '../widgets/funread_icon.dart';

/// 1:1 对齐 funread-android 4 Tab 导航（主页 / 书架 / 发现 / 我的）。
enum MainNavTab {
  home(
    label: '主页',
    selectedIcon: 'ic_bottom_home_s',
    unselectedIcon: 'ic_bottom_home_e',
  ),
  bookshelf(
    label: '书架',
    selectedIcon: 'ic_bottom_books_s',
    unselectedIcon: 'ic_bottom_books_e',
  ),
  discovery(
    label: '发现',
    selectedIcon: 'ic_bottom_explore_s',
    unselectedIcon: 'ic_bottom_explore_e',
  ),
  my(
    label: '我的',
    selectedIcon: 'ic_bottom_person_s',
    unselectedIcon: 'ic_bottom_person_e',
  );

  const MainNavTab({
    required this.label,
    required this.selectedIcon,
    required this.unselectedIcon,
  });

  final String label;
  final String selectedIcon;
  final String unselectedIcon;
}

/// 对齐 funread-android `shouldShowNavLabel`。
bool showNavLabel(
  NavLabelMode mode, {
  required bool selected,
  required int itemCount,
}) {
  switch (mode) {
    case NavLabelMode.none:
      return false;
    case NavLabelMode.always:
      return true;
    case NavLabelMode.selectedOnly:
      return selected;
    case NavLabelMode.auto:
      return itemCount <= 3 || selected;
  }
}

/// 单个导航项（用于底栏与左侧导航栏）。
class MainNavItem extends StatelessWidget {
  const MainNavItem({
    required this.tab,
    required this.selected,
    required this.showLabel,
    required this.iconSize,
    required this.onTap,
    super.key,
  });

  final MainNavTab tab;
  final bool selected;
  final bool showLabel;
  final double iconSize;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final AppColors colors = AppColors.of(context);
    final Color tint = selected ? colors.accent : colors.navUnselected;
    return InkWell(
      onTap: onTap,
      borderRadius: DesignTokens.borderRadiusDefault,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            FunReadIcon(
              selected ? tab.selectedIcon : tab.unselectedIcon,
              size: iconSize,
              color: tint,
            ),
            if (showLabel) ...<Widget>[
              const SizedBox(height: 2),
              Text(
                tab.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11,
                  height: 1.15,
                  color: tint,
                  fontWeight: selected ? FontWeight.w500 : FontWeight.w400,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// 窄屏（shortestSide < 600dp）底部导航栏，1:1 对齐 funread-android `MainBottomBar`。
class MainBottomBar extends StatelessWidget {
  const MainBottomBar({
    required this.currentIndex,
    required this.onSelect,
    required this.config,
    this.tabs = MainNavTab.values,
    super.key,
  });

  final int currentIndex;
  final ValueChanged<int> onSelect;
  final AppThemeConfig config;
  final List<MainNavTab> tabs;

  @override
  Widget build(BuildContext context) {
    final AppColors colors = AppColors.of(context);
    final double barHeight = config.bottomBarHeight.toDouble();
    final double iconSize = config.bottomBarIconSize.toDouble();
    return Material(
      color: colors.bottomBackground,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Divider(
            height: colors.isEInk ? 1 : DesignTokens.strokeHairline,
            thickness: colors.isEInk ? 1 : DesignTokens.strokeHairline,
            color: colors.isEInk ? DesignTokens.eInkDivider : colors.divider,
          ),
          SafeArea(
            top: false,
            child: SizedBox(
              height: barHeight,
              child: Row(
                children: <Widget>[
                  for (int i = 0; i < tabs.length; i++)
                    Expanded(
                      child: MainNavItem(
                        tab: tabs[i],
                        selected: i == currentIndex,
                        showLabel: showNavLabel(
                          config.bottomBarLabelMode,
                          selected: i == currentIndex,
                          itemCount: tabs.length,
                        ),
                        iconSize: iconSize,
                        onTap: () => onSelect(i),
                      ),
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

/// 宽屏 / 桌面 / 平板（shortestSide >= 600dp）左侧 72dp 导航栏，
/// 1:1 对齐 funread-android `MainNavRail`。
class MainNavRail extends StatelessWidget {
  const MainNavRail({
    required this.currentIndex,
    required this.onSelect,
    required this.config,
    this.tabs = MainNavTab.values,
    super.key,
  });

  final int currentIndex;
  final ValueChanged<int> onSelect;
  final AppThemeConfig config;
  final List<MainNavTab> tabs;

  @override
  Widget build(BuildContext context) {
    final AppColors colors = AppColors.of(context);
    final double iconSize = config.bottomBarIconSize.toDouble();
    return Material(
      color: colors.bottomBackground,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          SafeArea(
            right: false,
            child: SizedBox(
              width: DesignTokens.navRailWidth,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: <Widget>[
                  for (int i = 0; i < tabs.length; i++)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: SizedBox(
                        width: 60,
                        child: MainNavItem(
                          tab: tabs[i],
                          selected: i == currentIndex,
                          showLabel: showNavLabel(
                            config.bottomBarLabelMode,
                            selected: i == currentIndex,
                            itemCount: tabs.length,
                          ),
                          iconSize: iconSize,
                          onTap: () => onSelect(i),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          VerticalDivider(
            width: colors.isEInk ? 1 : DesignTokens.strokeHairline,
            thickness: colors.isEInk ? 1 : DesignTokens.strokeHairline,
            color: colors.isEInk ? DesignTokens.eInkDivider : colors.divider,
          ),
        ],
      ),
    );
  }
}
