import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

import '../models/models.dart';

/// 单页中的一段或半段文本切片（支持超长段落跨页逐行精确切分）。
class PageSegment {
  const PageSegment({
    required this.text,
    required this.startCharOffset,
    required this.endsParagraph,
  });

  final String text;
  final int startCharOffset;
  final bool endsParagraph;
}

/// 逐行精确分页后的单页模型。
class ReaderPageSlice {
  const ReaderPageSlice({
    required this.segments,
    required this.startCharOffset,
  });

  final List<PageSegment> segments;
  final int startCharOffset;
}

/// 1:1 逐行精确分页引擎：
/// 利用 [TextPainter.computeLineMetrics] 与 [TextPainter.getPositionForOffset]
/// 按视口高度精确切分每一行，彻底消除“整段换页”带来的底部大块留白。
abstract final class ExactChapterPaginator {
  static List<ReaderPageSlice> paginate({
    required List<ChapterParagraph> paragraphs,
    required double maxWidth,
    required double maxHeight,
    required TextStyle style,
    required TextScaler textScaler,
    required double paragraphSpacing,
    required bool paragraphIndent,
  }) {
    if (paragraphs.isEmpty || maxWidth <= 1 || maxHeight <= 1) {
      return const <ReaderPageSlice>[
        ReaderPageSlice(segments: <PageSegment>[], startCharOffset: 0),
      ];
    }

    final List<ReaderPageSlice> pages = <ReaderPageSlice>[];
    List<PageSegment> current = <PageSegment>[];
    double usedHeight = 0;

    void flushPage() {
      if (current.isEmpty) return;
      pages.add(
        ReaderPageSlice(
          segments: current,
          startCharOffset: current.first.startCharOffset,
        ),
      );
      current = <PageSegment>[];
      usedHeight = 0;
    }

    for (final ChapterParagraph paragraph in paragraphs) {
      final String fullText =
          paragraphIndent ? '　　${paragraph.text}' : paragraph.text;
      int cursor = 0;
      int charShift = 0;

      while (cursor < fullText.length) {
        final String remaining = fullText.substring(cursor);
        final TextPainter painter = TextPainter(
          text: TextSpan(text: remaining, style: style),
          textAlign: TextAlign.justify,
          textDirection: TextDirection.ltr,
          textScaler: textScaler,
          textHeightBehavior: const TextHeightBehavior(),
        )..layout(maxWidth: maxWidth);

        final double remainingSpace = maxHeight - usedHeight;
        if (painter.height <= remainingSpace) {
          current.add(
            PageSegment(
              text: remaining,
              startCharOffset: paragraph.start + charShift,
              endsParagraph: true,
            ),
          );
          usedHeight += painter.height + paragraphSpacing;
          painter.dispose();
          break;
        }

        final List<ui.LineMetrics> lines = painter.computeLineMetrics();
        int fitLines = 0;
        double accHeight = 0;
        for (final ui.LineMetrics line in lines) {
          if (accHeight + line.height > remainingSpace) break;
          accHeight += line.height;
          fitLines++;
        }

        if (fitLines == 0) {
          painter.dispose();
          if (current.isNotEmpty) {
            flushPage();
            continue;
          }
          // 即使整页放不下第一行，也强制放这一段，防止死循环。
          current.add(
            PageSegment(
              text: remaining,
              startCharOffset: paragraph.start + charShift,
              endsParagraph: true,
            ),
          );
          flushPage();
          break;
        }

        final ui.LineMetrics lastLine = lines[fitLines - 1];
        final double probeY = lastLine.baseline - lastLine.ascent * 0.5;
        int cut = painter
            .getPositionForOffset(Offset(maxWidth, probeY))
            .offset
            .clamp(1, remaining.length);
        // 防止 getPositionForOffset 返回 0 造成死循环。
        if (cut <= 0) cut = 1;

        final String slice = remaining.substring(0, cut);
        final bool finished = cut >= remaining.length;
        current.add(
          PageSegment(
            text: slice,
            startCharOffset: paragraph.start + charShift,
            endsParagraph: finished,
          ),
        );
        painter.dispose();

        final int indentOffset =
            paragraphIndent && cursor == 0 ? 2 : 0;
        charShift += (cut - indentOffset).clamp(0, paragraph.text.length);
        cursor += cut;

        if (finished) {
          usedHeight += accHeight + paragraphSpacing;
        } else {
          flushPage();
        }
      }
    }

    flushPage();
    return pages.isEmpty
        ? const <ReaderPageSlice>[
            ReaderPageSlice(segments: <PageSegment>[], startCharOffset: 0),
          ]
        : pages;
  }
}
