sealed class ProblemTextBlock {
  const ProblemTextBlock();
}

final class ProblemParagraphBlock extends ProblemTextBlock {
  const ProblemParagraphBlock(this.text);

  final String text;
}

final class ProblemTableBlock extends ProblemTextBlock {
  const ProblemTableBlock(this.rows, this.aligns);

  final List<List<String>> rows;

  final List<ProblemColumnAlign> aligns;

  int get columns => rows.isEmpty ? 0 : rows.first.length;
}

enum ProblemColumnAlign { left, center, right }

List<ProblemTextBlock> splitProblemText(String text) {
  final lines = text.split('\n');
  final blocks = <ProblemTextBlock>[];
  final paragraph = <String>[];

  void flush() {
    final joined = paragraph.join('\n').trim();
    if (joined.isNotEmpty) blocks.add(ProblemParagraphBlock(joined));
    paragraph.clear();
  }

  var i = 0;
  while (i < lines.length) {
    final header = i + 1 < lines.length && _isSeparator(lines[i + 1])
        ? _headerOf(lines[i], lines[i + 1])
        : null;
    if (header != null) {
      if (header.before.trim().isNotEmpty) paragraph.add(header.before);
      flush();
      final aligns = _aligns(lines[i + 1]);
      final rows = [_cells(header.row)];
      i += 2;
      while (i < lines.length && _isRow(lines[i])) {
        rows.add(_cells(lines[i]));
        i++;
      }
      final columns = rows.fold<int>(0, (m, r) => r.length > m ? r.length : m);
      blocks.add(
        ProblemTableBlock(
          [
            for (final row in rows)
              [...row, for (var c = row.length; c < columns; c++) ''],
          ],
          [
            for (var c = 0; c < columns; c++)
              c < aligns.length ? aligns[c] : ProblemColumnAlign.left,
          ],
        ),
      );
    } else {
      paragraph.add(lines[i]);
      i++;
    }
  }
  flush();
  return blocks.isEmpty ? [const ProblemParagraphBlock('')] : blocks;
}

String problemPreviewText(String text, {required String tablePlaceholder}) {
  final blocks = splitProblemText(text);
  if (blocks.every((b) => b is ProblemParagraphBlock)) return text;
  return blocks
      .map(
        (b) => switch (b) {
          ProblemParagraphBlock(:final text) => text,
          ProblemTableBlock() => tablePlaceholder,
        },
      )
      .join('\n');
}

({String before, String row})? _headerOf(String line, String separator) {
  if (_isRow(line)) return (before: '', row: line);
  final t = line.trimRight();
  if (!t.endsWith('|')) return null;
  final at = _firstPipeOutsideMath(t);
  if (at <= 0) return null;
  final row = t.substring(at);
  if (!_isRow(row) || _cells(row).length != _cells(separator).length) {
    return null;
  }
  return (before: t.substring(0, at), row: row);
}

int _firstPipeOutsideMath(String text) {
  var inMath = false;
  for (var i = 0; i < text.length; i++) {
    final c = text[i];
    if (c == r'\' && i + 1 < text.length) {
      i++;
    } else if (c == r'$') {
      inMath = !inMath;
    } else if (c == '|' && !inMath) {
      return i;
    }
  }
  return -1;
}

bool _isRow(String line) {
  final t = line.trim();
  return t.length >= 3 && t.startsWith('|') && t.endsWith('|');
}

final _separatorCell = RegExp(r'^:?-{3,}:?$');

bool _isSeparator(String line) {
  if (!_isRow(line)) return false;
  final cells = _cells(line);
  return cells.isNotEmpty && cells.every(_separatorCell.hasMatch);
}

List<ProblemColumnAlign> _aligns(String separator) => [
  for (final cell in _cells(separator))
    switch ((cell.startsWith(':'), cell.endsWith(':'))) {
      (true, true) => ProblemColumnAlign.center,
      (false, true) => ProblemColumnAlign.right,
      _ => ProblemColumnAlign.left,
    },
];

List<String> _cells(String line) {
  var t = line.trim();
  t = t.substring(1, t.length - 1);
  final cells = <String>[];
  final cell = StringBuffer();
  var inMath = false;
  for (var i = 0; i < t.length; i++) {
    final c = t[i];
    if (c == r'\' && i + 1 < t.length) {
      cell
        ..write(c)
        ..write(t[++i]);
      continue;
    }
    if (c == r'$') inMath = !inMath;
    if (c == '|' && !inMath) {
      cells.add(_clean(cell.toString()));
      cell.clear();
    } else {
      cell.write(c);
    }
  }
  cells.add(_clean(cell.toString()));
  return cells;
}

String _clean(String cell) => cell
    .replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n')
    .replaceAll(r'\|', '|')
    .trim();

double estimateTextWidth(String text) {
  final plain = text
      .replaceAll(RegExp(r'\\(?:left|right|quad|qquad)\b|\\[,;!]'), '')
      .replaceAll(RegExp(r'\\[a-zA-Z]+'), 'x')
      .replaceAll(RegExp(r'[{}$^_]'), '');
  var width = 0.0;
  for (final rune in plain.runes) {
    width += rune > 0x2E80 ? 1 : 0.55;
  }
  return width;
}
