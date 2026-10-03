/// 题干里的块结构：普通文字（含行内公式）和表格。
///
/// 题库里的统计题、函数题常带数据表，写成 Markdown 表格（表头行、`| :--- | :---: |` 分隔行、数据行）。
/// 这里把题干拆成"文字段"和"表格"，界面分别排版；别的 Markdown 不支持，也不需要。
sealed class ProblemTextBlock {
  const ProblemTextBlock();
}

/// 一段文字（含 `$...$` 公式），原样交给 `MathText`。
final class ProblemParagraphBlock extends ProblemTextBlock {
  const ProblemParagraphBlock(this.text);

  final String text;
}

/// 一张表：第一行是表头，每行补齐到同样的列数。单元格里的 `<br>` 已换成换行。
final class ProblemTableBlock extends ProblemTextBlock {
  const ProblemTableBlock(this.rows, this.aligns);

  final List<List<String>> rows;

  /// 每一列的对齐方式（来自分隔行的冒号：`:---` 左、`:---:` 中、`---:` 右），没写的按左对齐。
  final List<ProblemColumnAlign> aligns;

  int get columns => rows.isEmpty ? 0 : rows.first.length;
}

enum ProblemColumnAlign { left, center, right }

/// 把题干拆成文字段和表格。没有表格时只有一段（就是原文）。
///
/// 只有"表头行后面紧跟分隔行"才算表格：正文里碰巧以 `|` 开头的一行（`|a-3|<|b-3|`）不会被误认。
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
      // 表头行有时紧接在上一句话后面（`……是 $(\quad)$| 图书种类 | 频数 |`）：前面的字留在文字段里
      if (header.before.trim().isNotEmpty) paragraph.add(header.before);
      flush();
      final aligns = _aligns(lines[i + 1]);
      final rows = [_cells(header.row)];
      i += 2;
      while (i < lines.length && _isRow(lines[i])) {
        rows.add(_cells(lines[i]));
        i++;
      }
      // 表头和数据行的列数偶尔对不上（分隔行的列数更靠不住）：补齐到最多的那一行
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

/// 列表预览（一两行）用的纯文字：表格换成 [tablePlaceholder]。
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

/// 表头行：整行就是一行表格（以 `|` 开头结尾），或者前面带着文字、从第一个公式外的 `|` 起是一行表格，
/// 并且列数和分隔行一致（不一致就不认，免得把正文里的竖线当成表格）。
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

/// 按竖线拆成单元格。公式里的竖线（`$|x|$`）不是分隔符。
List<String> _cells(String line) {
  var t = line.trim();
  t = t.substring(1, t.length - 1); // 去掉行首行尾的竖线
  final cells = <String>[];
  final cell = StringBuffer();
  var inMath = false;
  for (var i = 0; i < t.length; i++) {
    final c = t[i];
    if (c == r'\' && i + 1 < t.length) {
      cell
        ..write(c)
        ..write(t[++i]); // 转义：\$、\| 原样带走，不改变公式状态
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

/// 单元格里的 `<br>` 换成换行；`\|` 是 Markdown 表格里"这个竖线不是列分隔符"的写法
/// （绝对值 `$\|-5\|$` 在公式里就是一条竖线，不是双竖线 ‖），还原成 `|`。
String _clean(String cell) => cell
    .replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n')
    .replaceAll(r'\|', '|')
    .trim();

/// 估算一段文字（含 `$...$` 公式源码）显示出来有多宽，以一个汉字的宽度为 1：汉字 1，字母数字符号 0.55，
/// LaTeX 命令（`\angle`、`\frac`）算一个字符，花括号、`$`、上下标记号不占宽度。
/// 只是粗估，用来选排版（选项排成一排还是一行一个、表格各列分多宽），不求精确。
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
