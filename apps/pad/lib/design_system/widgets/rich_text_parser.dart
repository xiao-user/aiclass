/// AI 讲解文字使用的轻量标记：`**加粗**`、行内公式 `$...$`、独立公式 `$$...$$`、`\$` 转义。
///
/// 只支持这几种，是有意为之：结构化内容块协议（见 docs/tech/ai-protocol.md）把列表、
/// 大公式、图形都拆成了独立的块，文字块里不需要完整的 Markdown。
sealed class RichSegment {
  const RichSegment();
}

final class TextSegment extends RichSegment {
  const TextSegment(this.text, {this.bold = false, this.sourceIndex});

  final String text;
  final bool bold;

  /// `parseRichText(withOffsets: true)` 时：[text] 的每个 UTF-16 单元来自原文的第几位（`\$` 记在 `$` 上）。
  final List<int>? sourceIndex;
}

final class MathSegment extends RichSegment {
  const MathSegment(
    this.latex, {
    this.display = false,
    this.sourceStart = -1,
    this.sourceEnd = -1,
  });

  final String latex;
  final bool display;

  /// `parseRichText(withOffsets: true)` 时：这个公式在原文里的范围（含两边的 `$`，左闭右开）。
  final int sourceStart;
  final int sourceEnd;
}

/// 流式输出时公式还没收到结束的 `$`。
final class PendingMathSegment extends RichSegment {
  const PendingMathSegment();
}

/// [withOffsets] 为 true 时每一段带上它在原文里的位置（题目上的标注要把原文范围换成排版位置，
/// 见 `AppMarkedText`）；一般的显示不要传，省一份下标。
List<RichSegment> parseRichText(
  String source, {
  bool streaming = false,
  bool withOffsets = false,
}) {
  final segments = <RichSegment>[];
  final buffer = StringBuffer();
  final index = <int>[];
  var bold = false;
  var i = 0;

  void flush() {
    if (buffer.isEmpty) return;
    segments.add(
      TextSegment(
        buffer.toString(),
        bold: bold,
        sourceIndex: withOffsets ? List.unmodifiable(index) : null,
      ),
    );
    buffer.clear();
    index.clear();
  }

  while (i < source.length) {
    final ch = source[i];
    final next = i + 1 < source.length ? source[i + 1] : null;

    if (ch == r'\' && next == r'$') {
      buffer.write(r'$');
      if (withOffsets) index.add(i + 1);
      i += 2;
      continue;
    }
    if (ch == r'$') {
      final display = next == r'$';
      final delimiter = display ? r'$$' : r'$';
      final start = i + delimiter.length;
      final end = source.indexOf(delimiter, start);
      if (end == -1) {
        if (streaming) {
          flush();
          segments.add(const PendingMathSegment());
        } else {
          buffer.write(source.substring(i));
          if (withOffsets) {
            for (var k = i; k < source.length; k++) {
              index.add(k);
            }
          }
        }
        break;
      }
      flush();
      segments.add(
        MathSegment(
          source.substring(start, end),
          display: display,
          sourceStart: withOffsets ? i : -1,
          sourceEnd: withOffsets ? end + delimiter.length : -1,
        ),
      );
      i = end + delimiter.length;
      continue;
    }
    if (ch == '*' && next == '*') {
      flush();
      bold = !bold;
      i += 2;
      continue;
    }
    buffer.write(ch);
    if (withOffsets) index.add(i);
    i++;
  }
  flush();
  return segments;
}
