import 'dart:math' as math;
import 'dart:typed_data';

/// 矫正后的整页摆正了没有；没摆正，要顺时针转几个 90°（capture.md「整页方向」）。
class PageTurn {
  const PageTurn(
    this.turns, {
    this.axisSure = false,
    this.directionSure = false,
    this.cue = 0,
  }) : assert(turns >= 0 && turns < 4);

  /// 顺时针转几个 90° 才是正的：0 已经是正的，1 要顺时针转 90°，2 倒着，3 要逆时针转 90°。
  final int turns;

  /// 文字行是横的还是竖的，有没有把握。没有把握时 [turns] 一定是 0，不动这一页。
  final bool axisSure;

  /// 行首在哪一头（左还是右、上还是下）有没有把握。
  final bool directionSure;

  /// 每一行两头的缩进之差（占整页的比例）：行首在左 / 上为正。只用来记日志、调阈值。
  final double cue;

  /// 判断不了（空白页、没有文字、图片太小）：不动这一页。
  static const unknown = PageTurn(0);

  @override
  String toString() =>
      'PageTurn($turns, axis ${axisSure ? 'sure' : 'unsure'}, '
      'direction ${directionSure ? 'sure' : 'unsure'}, cue ${cue.toStringAsFixed(3)})';
}

/// 从矫正后的整页自己的文字行，判断它的方向（capture.md「整页方向」）。纯 Dart，各平台一样。
///
/// 输入是文稿滤镜之后的灰度图（纸白字黑，[plane] 每个像素一个字节）；耗时和像素数成正比
/// （长边 1100 px 约几毫秒）。做法分两步：
///
/// 1. **文字行是横的还是竖的**：一行行排下来的字，沿着"行的法线"方向，墨迹一段有、一段没有，
///    能切出很多条一行字那么宽的带（一条一行）；沿着行的方向，每一列都穿过很多行，几乎切不出带。
///    比较两个方向上切出的带有多少条，多得多的那个方向就是行的法线。
///    不用墨迹起伏的大小来比：图、表里的长线、页边的阴影会把起伏拉得很大，稀疏的页面上
///    两个方向的起伏也差不多，而数一数有多少条带不受这些影响。差得不够多就不动
/// 2. **行首在哪一头**：从左往右读的文字，每行都从版心左边开始（题号、选项排得整齐），
///    右边参差不齐（句子长短不一，段末行很短）。量每一行的两端离版心边界缩进了多少，
///    缩进少的那一头就是行首。两端对齐的整段文字两头都齐，就看缩进的幅度：段首缩进两个字，
///    段末行少的是半行。居中排版（诗）两头对称，没有线索，这时不动
///
/// 把握不够时宁可不动：这一步只是让动画里的纸一步转正，网关读题前还会判断一次方向，
/// 转错了会被它转回来。页面四周留出一圈不看（矫正的边角、纸边的阴影、桌面）。
abstract final class PageOrientation {
  /// 阈值都是按长边 700 px 的图调的；图更大，按比例放大。
  static const double _referenceSide = 700;

  /// 灰度低于它算墨迹。滤镜之后纸是白的（接近 255），印刷字在 100 以下；
  /// 铅笔字、淡字会更浅，所以取到一半偏上。
  static const int _inkLevel = 160;

  /// 墨迹太少（空白页、只有一两个字）不判断：占整页像素的比例。
  static const double _minInk = 0.003;

  /// 四周各留出多少不看（占宽、高的比例）。
  static const double _border = 0.025;

  /// 一行里这一排有墨迹的比例超过它，算"有字"。
  static const double _present = 0.004;

  /// 沿一个方向至少切出几条等高的带，才算有文字行。
  static const int _minLines = 3;

  /// 一个方向的带数至少是另一个方向的几倍，才认定它是行的法线。
  static const double _axisRatio = 1.5;

  /// 一行字最高（按长边 700 px 的图算）：正文一行十来个像素，标题几十个；更高的是图、表。
  static const double _maxLine = 80;

  /// 横排文字，行首在右边（页面倒着）的把握：缩进差至少这么多才翻过来。
  /// 页面本来就是正的比倒着的多得多，没有把握就不翻。
  static const double _flipMargin = 0.03;

  /// 竖着的页面（转了 90°）：缩进差达到这么多，算对"哪头是行首"有把握。
  static const double _sureMargin = 0.01;

  /// 做"行首在哪一头"至少要有几行。
  static const int _minCue = 4;

  /// 最长的几行字（取 90% 分位）从头到尾至少占版面的这么多。一页一行一行排下来的字，
  /// 总有几行是长长的一条（题干）；只有一两行字时，沿另一个方向切出的"带"其实是一个个词，
  /// 每条带只有一个词那么长，会被误认成竖着的行。短行（选项、算式）再多也不影响，所以不取中位数。
  static const double _minLongSpan = 0.3;

  static PageTurn analyze(Uint8List plane, int width, int height) {
    if (width < 64 || height < 64 || plane.length < width * height) {
      return PageTurn.unknown;
    }
    final scale = math.max(width, height) / _referenceSide;
    final left = (width * _border).floor();
    final top = (height * _border).floor();
    final right = width - left;
    final bottom = height - top;
    final innerWidth = right - left;
    final innerHeight = bottom - top;

    // 每一行、每一列有多少墨迹（只看里面这一圈）
    final rowInk = Float64List(innerHeight);
    final colInk = Float64List(innerWidth);
    var total = 0;
    for (var y = top; y < bottom; y++) {
      final base = y * width;
      var count = 0;
      for (var x = left; x < right; x++) {
        if (plane[base + x] < _inkLevel) {
          count++;
          colInk[x - left]++;
        }
      }
      rowInk[y - top] = count.toDouble();
      total += count;
    }
    if (total < innerWidth * innerHeight * _minInk) return PageTurn.unknown;
    final rows = _scaled(rowInk, 1 / innerWidth);
    final cols = _scaled(colInk, 1 / innerHeight);

    final rowLines = _lineBands(rows, scale);
    final colLines = _lineBands(cols, scale);
    final horizontal =
        rowLines.length >= _minLines &&
        rowLines.length >= _axisRatio * colLines.length;
    final vertical =
        colLines.length >= _minLines &&
        colLines.length >= _axisRatio * rowLines.length;
    if (!horizontal && !vertical) return PageTurn.unknown;

    final along = horizontal ? innerWidth : innerHeight;
    final ends = _lineEnds(
      plane,
      width,
      horizontal: horizontal,
      lines: horizontal ? rowLines : colLines,
      left: left,
      top: top,
      right: right,
      bottom: bottom,
      scale: scale,
    );
    if (ends.isEmpty || _longSpan(ends) < _minLongSpan * along) {
      return PageTurn.unknown;
    }
    final cue = _cue(ends, along);
    if (horizontal) {
      // 行首在左：0；行首在右（倒着）：2
      return PageTurn(
        cue != null && cue < -_flipMargin ? 2 : 0,
        axisSure: true,
        directionSure: cue != null && cue.abs() >= _flipMargin,
        cue: cue ?? 0,
      );
    }
    // 文字行是竖的：行首在上面，页面是顺时针转了 90° 的（要逆时针转回来，也就是 3 次顺时针）；
    // 行首在下面，页面是逆时针转了 90° 的（顺时针转 1 次）。没有线索时转 1 次
    return PageTurn(
      cue != null && cue > 0 ? 3 : 1,
      axisSure: true,
      directionSure: cue != null && cue.abs() >= _sureMargin,
      cue: cue ?? 0,
    );
  }

  static Float64List _scaled(Float64List values, double factor) {
    final out = Float64List(values.length);
    for (var i = 0; i < values.length; i++) {
      out[i] = values[i] * factor;
    }
    return out;
  }

  /// 把 [profile]（每个位置有多少墨迹）切成一条条"有墨迹"的带，只留下一行字那么宽的：
  /// 比一行字宽得多的是整幅的图、表、阴影，窄得多的是零星的点、细线。
  static List<(int, int)> _lineBands(Float64List profile, double scale) {
    final gap = math.max(2, (3 * scale).round());
    final minLength = math.max(3, (6 * scale).round());
    final maxLength = _maxLine * scale;
    final bands = <(int, int)>[];
    int? start;
    var lastOn = -1;
    void close() {
      final from = start;
      if (from == null) return;
      final length = lastOn + 1 - from;
      if (length >= minLength && length <= maxLength) {
        bands.add((from, lastOn + 1));
      }
      start = null;
    }

    for (var i = 0; i < profile.length; i++) {
      if (profile[i] > _present) {
        start ??= i;
        lastOn = i;
      } else if (start != null && i - lastOn > gap) {
        close();
      }
    }
    close();
    return bands;
  }

  // ------------------------------------------------------------ 行首：每一行的两头

  /// 每一行（[lines] 里的每一条带）墨迹从哪里开始、到哪里结束，位置是沿着行的方向、离版面起点的像素数。
  /// [horizontal] 为 true：文字行是横的（[lines] 是一条条横带，起点是左边、终点是右边）；
  /// 否则文字行是竖的（[lines] 是一条条竖带，起点是上边、终点是下边）。
  /// [lines] 里的位置是相对 (left, top) 的；一条里找不到成片的墨迹就跳过。
  static List<(double, double)> _lineEnds(
    Uint8List plane,
    int width, {
    required bool horizontal,
    required List<(int, int)> lines,
    required int left,
    required int top,
    required int right,
    required int bottom,
    required double scale,
  }) {
    final along = horizontal ? right - left : bottom - top;
    final window = math.max(3, (9 * scale).round() | 1);
    final dense = math.max(2, (4 * scale).round());
    final present = Uint8List(along);
    final ends = <(double, double)>[];
    for (final (from, to) in lines) {
      present.fillRange(0, along, 0);
      for (var line = from; line < to; line++) {
        if (horizontal) {
          final base = (top + line) * width + left;
          for (var x = 0; x < along; x++) {
            if (plane[base + x] < _inkLevel) present[x] = 1;
          }
        } else {
          for (var y = 0; y < along; y++) {
            if (plane[(top + y) * width + left + line] < _inkLevel) {
              present[y] = 1;
            }
          }
        }
      }
      final (first, last) = _firstAndLast(present, window, dense);
      if (first < 0) continue;
      ends.add((first.toDouble(), last.toDouble()));
    }
    return ends;
  }

  /// 较长的那几行从头到尾有多长（像素）：各行长度的 90% 分位。
  static double _longSpan(List<(double, double)> ends) =>
      _percentile([for (final (first, last) in ends) last - first], 0.9);

  /// 每一行的两头离版心边界缩进了多少，返回"终点那头的缩进 − 起点那头的缩进"
  /// （占整页 [along] 的比例）；行数不够返回 null。
  static double? _cue(List<(double, double)> ends, int along) {
    if (ends.length < _minCue) return null;
    final starts = [for (final (first, _) in ends) first];
    final lasts = [for (final (_, last) in ends) last];

    // 版心边界取两头各自最外面的一档（10% / 90% 分位），不怕个别行特别长、特别短
    final low = _percentile(starts, 0.1);
    final high = _percentile(lasts, 0.9);
    var inward = 0.0; // 起点那头缩进的总量
    var short = 0.0; // 终点那头缩进的总量
    for (var i = 0; i < starts.length; i++) {
      inward += math.max(0.0, starts[i] - low);
      short += math.max(0.0, high - lasts[i]);
    }
    return (short - inward) / starts.length / along;
  }

  /// 一条里第一个、最后一个"附近墨迹够多"的位置（孤立的噪点不算）。没有返回 (-1, -1)。
  static (int, int) _firstAndLast(Uint8List present, int window, int dense) {
    final n = present.length;
    final half = window ~/ 2;
    if (n < window) return (-1, -1);
    var running = 0;
    for (var i = 0; i < window; i++) {
      running += present[i];
    }
    var first = -1;
    var last = -1;
    for (var center = half; center < n - half; center++) {
      if (center > half) {
        running -= present[center - half - 1];
        running += present[center + half];
      }
      if (running >= dense) {
        if (first < 0) first = center;
        last = center;
      }
    }
    return (first, last);
  }

  /// [fraction]（0～1）分位数，线性插值。
  static double _percentile(List<double> values, double fraction) {
    final sorted = [...values]..sort();
    final position = fraction * (sorted.length - 1);
    final lower = position.floor();
    final upper = position.ceil();
    return sorted[lower] + (sorted[upper] - sorted[lower]) * (position - lower);
  }
}
