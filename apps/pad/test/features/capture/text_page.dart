import 'dart:math' as math;
import 'dart:typed_data';

/// 测试用：画出来的"一整页文字"（灰度，白底；字用黑色的小方块代替）。
/// 行的排法（行首对齐、行尾参差、段末短行、段首缩进）和真的一样。
/// 页面方向、整页转正的测试都用它。
const textPageWidth = 540;
const textPageHeight = 760;

enum PageStyle {
  /// 左对齐、右边参差，段末行短，段首缩进（教材、练习册的常见排法）
  ragged,

  /// 两端对齐，只有段末行短
  justified,

  /// 居中排的诗，每行一样居中、长短不一
  centered,
}

/// 一页横排的字，[textPageWidth]×[textPageHeight]，每像素一个字节：白底 255、字 30。
Uint8List textPage(PageStyle style, {int seed = 7}) {
  const width = textPageWidth;
  const height = textPageHeight;
  final random = math.Random(seed);
  final plane = Uint8List(width * height)..fillRange(0, width * height, 255);
  const left = 60.0;
  const right = 480.0;
  const full = right - left;
  var paragraphLine = 0;
  for (var line = 0; line < 22; line++) {
    final y = 70 + line * 28;
    final first = paragraphLine == 0;
    final last = paragraphLine == 5;
    double from, to;
    switch (style) {
      case PageStyle.ragged:
        from = left + (first ? 30 : 0);
        to = last
            ? left + full * (0.25 + 0.35 * random.nextDouble())
            : left + full * (0.86 + 0.14 * random.nextDouble());
      case PageStyle.justified:
        from = left + (first ? 30 : 0);
        to = last ? left + full * (0.25 + 0.35 * random.nextDouble()) : right;
      case PageStyle.centered:
        final length = full * (0.3 + 0.5 * random.nextDouble());
        from = (left + right - length) / 2;
        to = from + length;
    }
    drawWords(plane, width, from, to, y, random);
    paragraphLine = (paragraphLine + 1) % 6;
  }
  return plane;
}

/// 在 [plane]（宽 [width]）的第 [y] 行起画一行"字"：[from] 到 [to] 之间，一个个黑色小方块
/// （一个字 / 一个词），中间留空隙，高 12 个像素。
void drawWords(
  Uint8List plane,
  int width,
  double from,
  double to,
  int y,
  math.Random random,
) {
  var x = from;
  while (x < to) {
    final wordWidth = 14 + random.nextInt(34);
    final end = math.min(x + wordWidth, to);
    for (var yy = y; yy < y + 12; yy++) {
      for (var xx = x.round(); xx < end.round(); xx++) {
        plane[yy * width + xx] = 30;
      }
    }
    x = end + 7;
  }
}
