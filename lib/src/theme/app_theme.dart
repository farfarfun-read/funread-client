import 'package:flutter/material.dart';

import 'app_colors.dart';
import 'design_tokens.dart';

/// 1:1 对齐 funread-android `AppTheme.kt`（MD2 小圆角 + Arco 令牌 + E-Ink 去动画）。
abstract final class AppThemeBuilder {
  static ThemeData build(AppThemeConfig config, {required bool isNight}) {
    final AppColors colors = AppColors.resolve(config, isNight: isNight);
    final Brightness brightness =
        colors.isDark ? Brightness.dark : Brightness.light;
    final Color onPrimary = colors.accent.computeLuminance() >= 0.5
        ? const Color(0xDE000000)
        : Colors.white;

    final ColorScheme colorScheme = ColorScheme(
      brightness: brightness,
      primary: colors.accent,
      onPrimary: onPrimary,
      secondary: colors.accent,
      onSecondary: onPrimary,
      error: DesignTokens.arcoDanger,
      onError: Colors.white,
      surface: colors.background,
      onSurface: colors.primaryText,
      surfaceContainerHighest: colors.bottomBackground,
      onSurfaceVariant: colors.secondaryText,
      outline: colors.divider,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: colors.background,
      dividerColor: colors.divider,
      disabledColor: colors.textDisabled,
      splashFactory: colors.isEInk ? NoSplash.splashFactory : null,
      highlightColor: colors.isEInk ? Colors.transparent : null,
      appBarTheme: AppBarTheme(
        backgroundColor: colors.background,
        foregroundColor: colors.primaryText,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        titleTextStyle: TextStyle(
          color: colors.primaryText,
          fontSize: 18,
          fontWeight: FontWeight.w500,
        ),
        iconTheme: IconThemeData(color: colors.primaryText),
      ),
      cardTheme: CardThemeData(
        color: colors.bottomBackground,
        elevation: 0,
        shape: const RoundedRectangleBorder(
          borderRadius: DesignTokens.borderRadiusDefault,
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: colors.background,
        shape: const RoundedRectangleBorder(
          borderRadius: DesignTokens.borderRadiusDefault,
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: colors.accent,
          foregroundColor: onPrimary,
          minimumSize: const Size(64, DesignTokens.viewHeightLarge),
          shape: const RoundedRectangleBorder(
            borderRadius: DesignTokens.borderRadiusDefault,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: colors.primaryText,
          side: BorderSide(color: colors.divider),
          shape: const RoundedRectangleBorder(
            borderRadius: DesignTokens.borderRadiusDefault,
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        isDense: true,
        border: OutlineInputBorder(
          borderRadius: DesignTokens.borderRadiusDefault,
          borderSide: BorderSide(color: colors.divider),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: DesignTokens.borderRadiusDefault,
          borderSide: BorderSide(color: colors.divider),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: DesignTokens.borderRadiusDefault,
          borderSide: BorderSide(
            color: colors.accent,
            width: DesignTokens.strokeMedium,
          ),
        ),
      ),
      dividerTheme: DividerThemeData(
        color: colors.divider,
        thickness: DesignTokens.strokeHairline,
        space: 1,
      ),
      textTheme: TextTheme(
        bodyLarge: TextStyle(color: colors.primaryText, fontSize: 15),
        bodyMedium: TextStyle(color: colors.primaryText, fontSize: 14),
        bodySmall: TextStyle(color: colors.secondaryText, fontSize: 12),
        titleMedium: TextStyle(
          color: colors.primaryText,
          fontSize: 16,
          fontWeight: FontWeight.w500,
        ),
        titleSmall: TextStyle(
          color: colors.secondaryText,
          fontSize: 13,
          fontWeight: FontWeight.w500,
        ),
      ),
      extensions: <ThemeExtension<dynamic>>[colors],
    );
  }
}
