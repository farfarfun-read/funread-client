import 'package:flutter/material.dart';

import '../models/json.dart';

/// 对齐 funread-android `theme_mode` 四档（0 跟随系统 / 1 浅色 / 2 深色 / 3 E-Ink）。
enum AppThemeMode {
  system(0, '跟随系统'),
  light(1, '浅色模式'),
  dark(2, '深色模式'),
  eInk(3, '墨水屏模式');

  const AppThemeMode(this.code, this.label);

  final int code;
  final String label;

  static AppThemeMode fromCode(int code) {
    for (final AppThemeMode mode in AppThemeMode.values) {
      if (mode.code == code) return mode;
    }
    return AppThemeMode.system;
  }
}

/// 底栏标签显示模式（对齐 funread-android `bottomBarLabelMode`：0 无/1 恒显/2 仅选中/3 自动）。
enum NavLabelMode {
  none(0, '不显示'),
  always(1, '始终显示'),
  selectedOnly(2, '仅选中'),
  auto(3, '自动');

  const NavLabelMode(this.code, this.label);

  final int code;
  final String label;

  static NavLabelMode fromCode(int code) {
    for (final NavLabelMode mode in NavLabelMode.values) {
      if (mode.code == code) return mode;
    }
    return NavLabelMode.always;
  }
}

/// 用户主题与导航栏偏好配置（可持久化至本地与未来云同步）。
@immutable
class AppThemeConfig {
  const AppThemeConfig({
    this.mode = AppThemeMode.system,
    this.dayAccent = dayDefaultAccent,
    this.dayBackground = dayDefaultBackground,
    this.dayBottomBackground = dayDefaultBottomBackground,
    this.nightAccent = nightDefaultAccent,
    this.nightBackground = nightDefaultBackground,
    this.nightBottomBackground = nightDefaultBottomBackground,
    this.bottomBarLabelMode = NavLabelMode.always,
    this.bottomBarHeight = 56,
    this.bottomBarIconSize = 24,
  });

  // 1:1 对齐 funread-android values/colors.xml 与 values-night/colors.xml
  static const Color dayDefaultAccent = Color(0xFF165DFF);
  static const Color dayDefaultBackground = Color(0xFFF8F8F8);
  static const Color dayDefaultBottomBackground = Color(0xFFF3F3F3);

  static const Color nightDefaultAccent = Color(0xFF3C7EFF);
  static const Color nightDefaultBackground = Color(0xFF171717);
  static const Color nightDefaultBottomBackground = Color(0xFF232323);

  final AppThemeMode mode;
  final Color dayAccent;
  final Color dayBackground;
  final Color dayBottomBackground;
  final Color nightAccent;
  final Color nightBackground;
  final Color nightBottomBackground;
  final NavLabelMode bottomBarLabelMode;
  final int bottomBarHeight;
  final int bottomBarIconSize;

  AppThemeConfig copyWith({
    AppThemeMode? mode,
    Color? dayAccent,
    Color? dayBackground,
    Color? dayBottomBackground,
    Color? nightAccent,
    Color? nightBackground,
    Color? nightBottomBackground,
    NavLabelMode? bottomBarLabelMode,
    int? bottomBarHeight,
    int? bottomBarIconSize,
  }) {
    return AppThemeConfig(
      mode: mode ?? this.mode,
      dayAccent: dayAccent ?? this.dayAccent,
      dayBackground: dayBackground ?? this.dayBackground,
      dayBottomBackground: dayBottomBackground ?? this.dayBottomBackground,
      nightAccent: nightAccent ?? this.nightAccent,
      nightBackground: nightBackground ?? this.nightBackground,
      nightBottomBackground:
          nightBottomBackground ?? this.nightBottomBackground,
      bottomBarLabelMode: bottomBarLabelMode ?? this.bottomBarLabelMode,
      bottomBarHeight: bottomBarHeight ?? this.bottomBarHeight,
      bottomBarIconSize: bottomBarIconSize ?? this.bottomBarIconSize,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'mode': mode.code,
        'day_accent': dayAccent.toARGB32(),
        'day_bg': dayBackground.toARGB32(),
        'day_bbg': dayBottomBackground.toARGB32(),
        'night_accent': nightAccent.toARGB32(),
        'night_bg': nightBackground.toARGB32(),
        'night_bbg': nightBottomBackground.toARGB32(),
        'label_mode': bottomBarLabelMode.code,
        'bar_height': bottomBarHeight,
        'icon_size': bottomBarIconSize,
      };

  factory AppThemeConfig.fromJson(Map<String, dynamic> json) {
    Color colorOf(String key, Color fallback) {
      final Object? raw = json[key];
      if (raw is int) return Color(raw);
      return fallback;
    }

    return AppThemeConfig(
      mode: AppThemeMode.fromCode(asInt(json['mode'])),
      dayAccent: colorOf('day_accent', dayDefaultAccent),
      dayBackground: colorOf('day_bg', dayDefaultBackground),
      dayBottomBackground: colorOf('day_bbg', dayDefaultBottomBackground),
      nightAccent: colorOf('night_accent', nightDefaultAccent),
      nightBackground: colorOf('night_bg', nightDefaultBackground),
      nightBottomBackground:
          colorOf('night_bbg', nightDefaultBottomBackground),
      bottomBarLabelMode: NavLabelMode.fromCode(
        json['label_mode'] is int ? json['label_mode'] as int : 1,
      ),
      bottomBarHeight:
          (asIntOrNull(json['bar_height']) ?? 56).clamp(44, 72),
      bottomBarIconSize:
          (asIntOrNull(json['icon_size']) ?? 24).clamp(18, 32),
    );
  }
}

/// 1:1 复刻 funread-android `AppColors`：所有文字色均由背景亮度反推，E-Ink 强制白底黑字。
@immutable
class AppColors extends ThemeExtension<AppColors> {
  const AppColors({
    required this.accent,
    required this.background,
    required this.bottomBackground,
    required this.primaryText,
    required this.secondaryText,
    required this.menuText,
    required this.summaryText,
    required this.controlNormal,
    required this.textDisabled,
    required this.navUnselected,
    required this.divider,
    required this.fillet,
    required this.isDark,
    required this.isEInk,
  });

  final Color accent;
  final Color background;
  final Color bottomBackground;
  final Color primaryText;
  final Color secondaryText;
  final Color menuText;
  final Color summaryText;
  final Color controlNormal;
  final Color textDisabled;
  final Color navUnselected;
  final Color divider;
  final Color fillet;
  final bool isDark;
  final bool isEInk;

  static AppColors of(BuildContext context) {
    final AppColors? ext = Theme.of(context).extension<AppColors>();
    if (ext != null) return ext;
    final bool dark = Theme.of(context).brightness == Brightness.dark;
    return resolve(const AppThemeConfig(), isNight: dark);
  }

  /// 对齐 funread-android `readAppColors` 亮度反推逻辑。
  static AppColors resolve(AppThemeConfig config, {required bool isNight}) {
    if (config.mode == AppThemeMode.eInk) {
      return const AppColors(
        accent: Colors.black,
        background: Colors.white,
        bottomBackground: Colors.white,
        primaryText: Color(0xFF212121),
        secondaryText: Color(0xFF595959),
        menuText: Color(0xFF212121),
        summaryText: Color(0xFF909090),
        controlNormal: Color(0x8A000000),
        textDisabled: Color(0x61000000),
        navUnselected: Color(0x8A000000),
        divider: Color(0xFFCCCCCC),
        fillet: Colors.white,
        isDark: false,
        isEInk: true,
      );
    }

    final Color bg = isNight ? config.nightBackground : config.dayBackground;
    final Color bbg =
        isNight ? config.nightBottomBackground : config.dayBottomBackground;
    final Color accent = isNight ? config.nightAccent : config.dayAccent;
    final bool bgIsLight = bg.computeLuminance() >= 0.5;
    final bool barIsLight = bbg.computeLuminance() >= 0.5;

    return AppColors(
      accent: accent,
      background: bg,
      bottomBackground: bbg,
      primaryText:
          bgIsLight ? const Color(0xFF212121) : const Color(0xFFF8F8F8),
      secondaryText:
          bgIsLight ? const Color(0xFF595959) : const Color(0xFFCDCDCD),
      menuText:
          bgIsLight ? const Color(0xFF212121) : const Color(0xFFF8F8F8),
      summaryText: const Color(0xFF909090),
      controlNormal:
          bgIsLight ? const Color(0x8A000000) : const Color(0xB3FFFFFF),
      textDisabled:
          bgIsLight ? const Color(0x61000000) : const Color(0x4DFFFFFF),
      // 对齐 MainNavItem: md_light_secondary(#8A000000) / md_dark_primary_text(#FFFFFFFF)
      navUnselected:
          barIsLight ? const Color(0x8A000000) : const Color(0xFFFFFFFF),
      divider: bgIsLight ? const Color(0xFFE6E6E6) : const Color(0xFF2A2A2A),
      fillet: bbg,
      isDark: !bgIsLight,
      isEInk: false,
    );
  }

  @override
  AppColors copyWith({
    Color? accent,
    Color? background,
    Color? bottomBackground,
    Color? primaryText,
    Color? secondaryText,
    Color? menuText,
    Color? summaryText,
    Color? controlNormal,
    Color? textDisabled,
    Color? navUnselected,
    Color? divider,
    Color? fillet,
    bool? isDark,
    bool? isEInk,
  }) {
    return AppColors(
      accent: accent ?? this.accent,
      background: background ?? this.background,
      bottomBackground: bottomBackground ?? this.bottomBackground,
      primaryText: primaryText ?? this.primaryText,
      secondaryText: secondaryText ?? this.secondaryText,
      menuText: menuText ?? this.menuText,
      summaryText: summaryText ?? this.summaryText,
      controlNormal: controlNormal ?? this.controlNormal,
      textDisabled: textDisabled ?? this.textDisabled,
      navUnselected: navUnselected ?? this.navUnselected,
      divider: divider ?? this.divider,
      fillet: fillet ?? this.fillet,
      isDark: isDark ?? this.isDark,
      isEInk: isEInk ?? this.isEInk,
    );
  }

  @override
  AppColors lerp(ThemeExtension<AppColors>? other, double t) {
    if (other is! AppColors) return this;
    return AppColors(
      accent: Color.lerp(accent, other.accent, t) ?? accent,
      background: Color.lerp(background, other.background, t) ?? background,
      bottomBackground: Color.lerp(bottomBackground, other.bottomBackground, t) ??
          bottomBackground,
      primaryText: Color.lerp(primaryText, other.primaryText, t) ?? primaryText,
      secondaryText:
          Color.lerp(secondaryText, other.secondaryText, t) ?? secondaryText,
      menuText: Color.lerp(menuText, other.menuText, t) ?? menuText,
      summaryText: Color.lerp(summaryText, other.summaryText, t) ?? summaryText,
      controlNormal:
          Color.lerp(controlNormal, other.controlNormal, t) ?? controlNormal,
      textDisabled:
          Color.lerp(textDisabled, other.textDisabled, t) ?? textDisabled,
      navUnselected:
          Color.lerp(navUnselected, other.navUnselected, t) ?? navUnselected,
      divider: Color.lerp(divider, other.divider, t) ?? divider,
      fillet: Color.lerp(fillet, other.fillet, t) ?? fillet,
      isDark: t < 0.5 ? isDark : other.isDark,
      isEInk: t < 0.5 ? isEInk : other.isEInk,
    );
  }
}
