import 'package:flutter/material.dart';

import '../models/models.dart';

/// 阅读主题配色（对齐 funread-android 内置日间 / 羊皮纸 / 护眼绿 / 夜间 / 纯黑 / 墨水屏）。
@immutable
class ReaderPalette {
  const ReaderPalette({
    required this.background,
    required this.text,
    required this.muted,
  });

  final Color background;
  final Color text;
  final Color muted;

  static const ReaderPalette day = ReaderPalette(
    background: Color(0xFFFFFFFF),
    text: Color(0xFF1B1B1B),
    muted: Color(0xFF6B6B6B),
  );

  /// 羊皮纸护眼底。
  static const ReaderPalette eye = ReaderPalette(
    background: Color(0xFFF4EBD9),
    text: Color(0xFF3B3326),
    muted: Color(0xFF7A6E57),
  );

  /// 护眼绿。
  static const ReaderPalette green = ReaderPalette(
    background: Color(0xFFCCE8CF),
    text: Color(0xFF1E3323),
    muted: Color(0xFF4F6B55),
  );

  static const ReaderPalette night = ReaderPalette(
    background: Color(0xFF121212),
    text: Color(0xFFB7B7B7),
    muted: Color(0xFF6E6E6E),
  );

  static const ReaderPalette oled = ReaderPalette(
    background: Color(0xFF000000),
    text: Color(0xFFA8A8A8),
    muted: Color(0xFF626262),
  );

  static const ReaderPalette eInk = ReaderPalette(
    background: Color(0xFFFFFFFF),
    text: Color(0xFF000000),
    muted: Color(0xFF404040),
  );

  static ReaderPalette of(ReaderThemeId theme) {
    switch (theme) {
      case ReaderThemeId.day:
        return day;
      case ReaderThemeId.eye:
        return eye;
      case ReaderThemeId.green:
        return green;
      case ReaderThemeId.night:
        return night;
      case ReaderThemeId.oled:
        return oled;
      case ReaderThemeId.eInk:
        return eInk;
    }
  }

  Brightness get brightness =>
      ThemeData.estimateBrightnessForColor(background);
}
