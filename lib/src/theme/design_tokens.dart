import 'package:flutter/material.dart';

/// 1:1 复刻 funread-android `AppTheme.DesignTokens`（Arco Design + MD2 小圆角规范）。
abstract final class DesignTokens {
  // Arco 圆角四档
  static const double radiusSm = 4;
  static const double radiusDefault = 8;
  static const double radiusMd = 12;
  static const double radiusLg = 16;

  static const BorderRadius borderRadiusSm =
      BorderRadius.all(Radius.circular(radiusSm));
  static const BorderRadius borderRadiusDefault =
      BorderRadius.all(Radius.circular(radiusDefault));
  static const BorderRadius borderRadiusMd =
      BorderRadius.all(Radius.circular(radiusMd));
  static const BorderRadius borderRadiusLg =
      BorderRadius.all(Radius.circular(radiusLg));

  // Arco 描边
  static const double strokeHairline = 0.5;
  static const double strokeThin = 1;
  static const double strokeMedium = 2;

  // Arco 视图高度六档
  static const double viewHeightMini = 24;
  static const double viewHeightSmall = 28;
  static const double viewHeightDefault = 32;
  static const double viewHeightLarge = 40;
  static const double viewHeightXl = 48;
  static const double viewHeightMax = 56;

  // Arco 间距六档
  static const double spacingXs = 4;
  static const double spacingDefault = 8;
  static const double spacingMd = 12;
  static const double spacingLg = 16;
  static const double spacingMax = 20;
  static const double spacingXl = 24;

  // 响应式布局断点（对齐 funread-android MainScreen / WindowSizeClass）
  static const double wideScreenMinWidth = 600;
  static const double expandedScreenMinWidth = 840;
  static const double responsiveColumnsReferenceWidth = 400;
  static const double dialogMaxWidth = 800;
  static const double navRailWidth = 72;

  // 默认底栏尺寸（对照 AppConfig 默认值）
  static const double defaultBottomBarHeight = 56;
  static const double defaultBottomBarIconSize = 24;

  // 静态兜底色
  static const Color arcoBlue6 = Color(0xFF165DFF);
  static const Color arcoBlue6Dark = Color(0xFF3C7EFF);
  static const Color arcoDanger = Color(0xFFF53F3F);
  static const Color eInkDivider = Color(0xFFCCCCCC);
}
