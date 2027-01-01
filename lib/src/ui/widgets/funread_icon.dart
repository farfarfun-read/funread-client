import 'package:flutter/widgets.dart';
import 'package:flutter_svg/flutter_svg.dart';

/// 统一渲染来自 funread-android 的同源 SVG 图标（`assets/icons/<name>.svg`）。
///
/// 通过 `BlendMode.srcIn` 着色，与 Compose `Icon(painterResource(...), tint = ...)`
/// 视觉行为一致。
class FunReadIcon extends StatelessWidget {
  const FunReadIcon(
    this.name, {
    super.key,
    this.size = 24,
    this.color,
    this.semanticLabel,
  });

  final String name;
  final double size;
  final Color? color;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final Color? effectiveColor = color ?? IconTheme.of(context).color;
    return SvgPicture.asset(
      'assets/icons/$name.svg',
      width: size,
      height: size,
      semanticsLabel: semanticLabel,
      colorFilter: effectiveColor == null
          ? null
          : ColorFilter.mode(effectiveColor, BlendMode.srcIn),
    );
  }
}
