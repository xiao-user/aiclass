sealed class RichSegment {
  const RichSegment();
}

final class TextSegment extends RichSegment {
  const TextSegment(this.text, {this.bold = false, this.sourceIndex});

  final String text;
  final bool bold;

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

  final int sourceStart;
  final int sourceEnd;
}

final class PendingMathSegment extends RichSegment {
  const PendingMathSegment();
}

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
