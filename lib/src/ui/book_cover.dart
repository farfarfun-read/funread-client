import 'package:flutter/material.dart';

/// 书籍封面组件（1:1 对齐 funread-android `CoverNameAuthorOverlay`）。
///
/// 封面地址为空或源站 404 时，展示同源默认封面底图，并在传入 [title] 时
/// 叠加居中书名与作者文字，避免满屏单调灰块。
class BookCover extends StatelessWidget {
  const BookCover({
    required this.url,
    this.title = '',
    this.author = '',
    this.width = 40,
    this.height = 56,
    super.key,
  });

  final String url;
  final String title;
  final String author;
  final double width;
  final double height;

  @override
  Widget build(BuildContext context) {
    if (url.isEmpty) return _placeholder(context);
    return SizedBox(
      width: width,
      height: height,
      child: Image.network(
        url,
        fit: BoxFit.cover,
        errorBuilder: (BuildContext context, Object error, StackTrace? stack) =>
            _placeholder(context),
      ),
    );
  }

  Widget _placeholder(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final double iconSize =
        width.isFinite ? (width * 0.45).clamp(16.0, 40.0) : 28.0;
    final bool showOverlay =
        title.isNotEmpty && (!width.isFinite || width >= 44);
    if (!showOverlay) {
      return Container(
        width: width,
        height: height,
        color: theme.colorScheme.surfaceContainerHighest,
        alignment: Alignment.center,
        child: Icon(
          Icons.book_outlined,
          size: iconSize,
          color: theme.disabledColor,
        ),
      );
    }

    final double titleSize =
        width.isFinite ? (width * 0.16).clamp(9.0, 14.0) : 12.0;
    final double authorSize =
        width.isFinite ? (width * 0.12).clamp(8.0, 11.0) : 10.0;
    return SizedBox(
      width: width,
      height: height,
      child: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          Image.asset(
            'assets/images/image_cover_default.jpg',
            fit: BoxFit.cover,
            errorBuilder: (BuildContext _, Object _, StackTrace? _) =>
                Container(color: theme.colorScheme.surfaceContainerHighest),
          ),
          Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: <Color>[
                  Colors.black.withValues(alpha: 0.25),
                  Colors.black.withValues(alpha: 0.62),
                ],
              ),
            ),
          ),
          ExcludeSemantics(
            child: CustomPaint(
              key: const ValueKey<String>('book_cover_overlay'),
              painter: BookCoverOverlayPainter(
                title: title,
                author: author,
                titleSize: titleSize,
                authorSize: authorSize,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 在默认封面上绘制居中书名与作者（视觉 1:1 复刻 CoverNameAuthorOverlay，
/// 且避免与列表主标题产生重复语义节点）。
class BookCoverOverlayPainter extends CustomPainter {
  const BookCoverOverlayPainter({
    required this.title,
    required this.author,
    required this.titleSize,
    required this.authorSize,
  });

  final String title;
  final String author;
  final double titleSize;
  final double authorSize;

  @override
  void paint(Canvas canvas, Size size) {
    final double maxW = (size.width - 8).clamp(1.0, double.infinity);
    final TextPainter titlePainter = TextPainter(
      text: TextSpan(
        text: title,
        style: TextStyle(
          color: Colors.white,
          fontSize: titleSize,
          fontWeight: FontWeight.w600,
          height: 1.2,
          shadows: const <Shadow>[
            Shadow(
              color: Colors.black54,
              blurRadius: 2,
              offset: Offset(0, 1),
            ),
          ],
        ),
      ),
      textAlign: TextAlign.center,
      textDirection: TextDirection.ltr,
      maxLines: 3,
      ellipsis: '…',
    )..layout(maxWidth: maxW);

    TextPainter? authorPainter;
    if (author.isNotEmpty) {
      authorPainter = TextPainter(
        text: TextSpan(
          text: author,
          style: TextStyle(
            color: Colors.white.withValues(alpha: 0.85),
            fontSize: authorSize,
            height: 1.15,
          ),
        ),
        textAlign: TextAlign.center,
        textDirection: TextDirection.ltr,
        maxLines: 1,
        ellipsis: '…',
      )..layout(maxWidth: maxW);
    }

    final double totalH = titlePainter.height +
        (authorPainter != null ? 4 + authorPainter.height : 0);
    final double startY = ((size.height - totalH) / 2).clamp(4.0, size.height);
    titlePainter.paint(
      canvas,
      Offset((size.width - titlePainter.width) / 2, startY),
    );
    if (authorPainter != null) {
      authorPainter.paint(
        canvas,
        Offset(
          (size.width - authorPainter.width) / 2,
          startY + titlePainter.height + 4,
        ),
      );
      authorPainter.dispose();
    }
    titlePainter.dispose();
  }

  @override
  bool shouldRepaint(covariant BookCoverOverlayPainter oldDelegate) =>
      oldDelegate.title != title ||
      oldDelegate.author != author ||
      oldDelegate.titleSize != titleSize ||
      oldDelegate.authorSize != authorSize;
}
