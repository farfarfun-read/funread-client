import 'json.dart';

/// 阅读配色主题（对齐 funread-android 常用阅读底色方案）。
enum ReaderThemeId {
  day('日间'),
  eye('护眼'),
  green('护眼绿'),
  night('夜间'),
  oled('纯黑'),
  eInk('墨水屏');

  const ReaderThemeId(this.label);

  /// 界面上显示的名字。
  final String label;

  /// 存下来的是枚举名。认不出来就回日间 —— 配置坏掉不该让人没法读书。
  static ReaderThemeId parse(Object? value) {
    final String name = asString(value);
    for (final ReaderThemeId id in ReaderThemeId.values) {
      if (id.name == name) return id;
    }
    return ReaderThemeId.day;
  }
}

/// 翻页模式（1:1 对齐 funread-android：上下滚动 + 滑动/覆盖/无动画分页）。
enum ReaderPageMode {
  scroll('滚动'),
  pagedSlide('滑动'),
  pagedCover('覆盖'),
  pagedNone('无动画');

  const ReaderPageMode(this.label);

  final String label;

  static ReaderPageMode parse(Object? value) {
    final String name = asString(value);
    for (final ReaderPageMode mode in ReaderPageMode.values) {
      if (mode.name == name) return mode;
    }
    return ReaderPageMode.scroll;
  }
}

/// 排版设置。本地优先持久化，支持用户主动在主题/设置页云同步。
class ReaderSettings {
  const ReaderSettings({
    this.fontSize = defaultFontSize,
    this.lineHeight = defaultLineHeight,
    this.pageMargin = defaultPageMargin,
    this.theme = ReaderThemeId.day,
    this.pageMode = ReaderPageMode.scroll,
    this.letterSpacing = defaultLetterSpacing,
    this.paragraphIndent = false,
    this.showHeaderFooter = true,
    this.autoScrollSpeed = defaultAutoScrollSpeed,
  });

  factory ReaderSettings.fromJson(JsonMap json) {
    return ReaderSettings(
      fontSize: _number(
        json['font_size'],
        minFontSize,
        maxFontSize,
        defaultFontSize,
      ),
      lineHeight: _number(
        json['line_height'],
        minLineHeight,
        maxLineHeight,
        defaultLineHeight,
      ),
      pageMargin: _number(
        json['page_margin'],
        minPageMargin,
        maxPageMargin,
        defaultPageMargin,
      ),
      theme: ReaderThemeId.parse(json['theme']),
      pageMode: ReaderPageMode.parse(json['page_mode']),
      letterSpacing: _number(
        json['letter_spacing'],
        minLetterSpacing,
        maxLetterSpacing,
        defaultLetterSpacing,
      ),
      paragraphIndent: json['paragraph_indent'] == null
          ? false
          : asBool(json['paragraph_indent']),
      showHeaderFooter: json['show_header_footer'] == null
          ? true
          : asBool(json['show_header_footer']),
      autoScrollSpeed: _number(
        json['auto_scroll_speed'],
        minAutoScrollSpeed,
        maxAutoScrollSpeed,
        defaultAutoScrollSpeed,
      ),
    );
  }

  static const double defaultFontSize = 18;
  static const double minFontSize = 12;
  static const double maxFontSize = 30;

  static const double defaultLineHeight = 1.7;
  static const double minLineHeight = 1.2;
  static const double maxLineHeight = 2.4;

  static const double defaultPageMargin = 20;
  static const double minPageMargin = 8;
  static const double maxPageMargin = 48;

  static const double defaultLetterSpacing = 0;
  static const double minLetterSpacing = -1;
  static const double maxLetterSpacing = 4;

  static const double defaultAutoScrollSpeed = 45;
  static const double minAutoScrollSpeed = 15;
  static const double maxAutoScrollSpeed = 140;

  final double fontSize;
  final double lineHeight;
  final double pageMargin;
  final ReaderThemeId theme;
  final ReaderPageMode pageMode;
  final double letterSpacing;
  final bool paragraphIndent;
  final bool showHeaderFooter;
  final double autoScrollSpeed;

  double get paragraphSpacing => fontSize * 0.9;

  ReaderSettings copyWith({
    double? fontSize,
    double? lineHeight,
    double? pageMargin,
    ReaderThemeId? theme,
    ReaderPageMode? pageMode,
    double? letterSpacing,
    bool? paragraphIndent,
    bool? showHeaderFooter,
    double? autoScrollSpeed,
  }) {
    return ReaderSettings(
      fontSize: fontSize ?? this.fontSize,
      lineHeight: lineHeight ?? this.lineHeight,
      pageMargin: pageMargin ?? this.pageMargin,
      theme: theme ?? this.theme,
      pageMode: pageMode ?? this.pageMode,
      letterSpacing: letterSpacing ?? this.letterSpacing,
      paragraphIndent: paragraphIndent ?? this.paragraphIndent,
      showHeaderFooter: showHeaderFooter ?? this.showHeaderFooter,
      autoScrollSpeed: autoScrollSpeed ?? this.autoScrollSpeed,
    );
  }

  JsonMap toJson() {
    return <String, dynamic>{
      'font_size': fontSize,
      'line_height': lineHeight,
      'page_margin': pageMargin,
      'theme': theme.name,
      'page_mode': pageMode.name,
      'letter_spacing': letterSpacing,
      'paragraph_indent': paragraphIndent,
      'show_header_footer': showHeaderFooter,
      'auto_scroll_speed': autoScrollSpeed,
    };
  }

  @override
  bool operator ==(Object other) {
    return other is ReaderSettings &&
        other.fontSize == fontSize &&
        other.lineHeight == lineHeight &&
        other.pageMargin == pageMargin &&
        other.theme == theme &&
        other.pageMode == pageMode &&
        other.letterSpacing == letterSpacing &&
        other.paragraphIndent == paragraphIndent &&
        other.showHeaderFooter == showHeaderFooter &&
        other.autoScrollSpeed == autoScrollSpeed;
  }

  @override
  int get hashCode => Object.hash(
        fontSize,
        lineHeight,
        pageMargin,
        theme,
        pageMode,
        letterSpacing,
        paragraphIndent,
        showHeaderFooter,
        autoScrollSpeed,
      );

  static double _number(Object? value, double min, double max, double fallback) {
    final double parsed = value is num
        ? value.toDouble()
        : double.tryParse(asString(value)) ?? fallback;
    if (parsed.isNaN || parsed.isInfinite) return fallback;
    return parsed.clamp(min, max);
  }
}
