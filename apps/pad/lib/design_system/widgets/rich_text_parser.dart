/// AI 讲解文字使用的轻量标记：`**加粗**`、行内公式 `$...$`、独立公式 `$$...$$`、`\$` 转义。
///
/// 只支持这几种，是有意为之：结构化内容块协议（见 docs/tech/ai-protocol.md）把列表、
/// 大公式、图形都拆成了独立的块，文字块里不需要完整的 Markdown。
sealed class RichSegment {
  const RichSegment();
}

final class TextSegment extends RichSegment {
  const TextSegment(this.text, {this.bold = false});

  final String text;
  final bool bold;
}

final class MathSegment extends RichSegment {
  const MathSegment(this.latex, {this.display = false});

  final String latex;
  final bool display;
}

/// 流式输出时公式还没收到结束的 `$`。
final class PendingMathSegment extends RichSegment {
  const PendingMathSegment();
}

List<RichSegment> parseRichText(String source, {bool streaming = false}) {
  final segments = <RichSegment>[];
  final buffer = StringBuffer();
  var bold = false;
  var i = 0;

  void flush() {
    if (buffer.isEmpty) return;
    segments.add(TextSegment(buffer.toString(), bold: bold));
    buffer.clear();
  }

  while (i < source.length) {
    final ch = source[i];
    final next = i + 1 < source.length ? source[i + 1] : null;

    if (ch == r'\' && next == r'$') {
      buffer.write(r'$');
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
        }
        break;
      }
      flush();
      segments.add(MathSegment(source.substring(start, end), display: display));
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
    i++;
  }
  flush();
  return segments;
}
