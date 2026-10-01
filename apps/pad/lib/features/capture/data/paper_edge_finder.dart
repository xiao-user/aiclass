import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' show Offset;

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:image/image.dart' as img;

/// 找边：纸张的四条边在照片里是四条长直线（capture.md「自动找边」）。
///
/// 白纸放在浅色桌面上时，纸和桌面亮度几乎一样，按亮度分不开；但纸边上总有一道
/// 淡淡的影子，纸和桌面的颜色也略有不同（纸偏蓝、桌面偏暖）。所以按"边"来找：
/// 1. 模糊掉文字和噪点后求梯度，亮度和两个颜色通道合在一起算，细化成一像素宽的边缘
/// 2. 霍夫变换找出候选直线，按"最长的一段连续边缘"排序：纸边又长又连续，
///    文字行、键盘的边缘断断续续
/// 3. 两两配对成四边形打分：四条边上都要有边缘、四个角上要真的有边（叠放的纸
///    错开时，一张纸的边和另一张纸的边的延长线会交出不存在的"角"）、四条边内侧
///    颜色一致（都是纸，不是一边纸一边桌面）、里面亮、面积大
/// 4. 用每条边附近的边缘点重新拟合直线，求出四个角
///
/// 输入是缩小后的照片：拍照后找边用长边 512 像素，相机预览里实时找边用长边 256 像素。
/// 角点用这张图的像素坐标。
class PaperEdgeFinder {
  const PaperEdgeFinder();

  /// 纸张的四个角（左上、右上、右下、左下）；找不到时返回 null。
  List<Offset>? find(img.Image image) => analyze(image).corners;

  @visibleForTesting
  PaperEdgeResult analyze(img.Image image) {
    final edges = _EdgeMap.of(image, _blurSigmaFor(image.width, image.height));
    final lines = _findLines(edges);
    final best = _bestQuad(edges, lines);
    final found = [for (final l in lines) (theta: l.theta, rho: l.rho)];
    if (best == null || best.score < _minScore) {
      return PaperEdgeResult(lines: found, score: best?.score ?? 0);
    }
    return PaperEdgeResult(
      lines: found,
      corners: _clockwiseFromTopLeft(_refine(edges, best)),
      score: best.score,
    );
  }

  // ------------------------------------------------------------------ 参数

  /// 模糊程度（像素）：把文字笔画抹平，纸边这种长边缘留下来。长边 512 时取 1.5；
  /// 图越小，同样的模糊抹掉的范围越大，淡淡的纸边（白纸白桌）会被抹没，所以跟着图缩小。
  static double _blurSigmaFor(int width, int height) =>
      (1.5 * math.max(width, height) / 512).clamp(0.7, 1.5);

  /// 最好的四边形打分低于这个值就当没找到：宁可不框，也不乱框。
  /// 真机照片（test/fixtures/paper）和它们调暗、加噪点、弄糊、拉近后，框对了的得分都在
  /// 0.09 以上；没有纸的画面里，电脑和风扇之间的一块白桌面能拼出 0.05 的四边形。
  static const double _minScore = 0.06;

  /// 梯度超过噪声水平的几倍才算边缘。取 4 时，照片稍有噪点（晚上台灯下）白纸白桌的
  /// 淡纸边就断成一截一截的，找不到；取 3 没有多出错框（见 document_detector_test）。
  static const double _noiseMultiple = 3;

  /// 边缘强度达到这个值（每像素变化的灰度级）时投满一票；更淡的边按比例投票。
  /// 取得低一些：白纸白桌的纸边只有 2～4，不能输给对比强烈的文字。
  static const double _fullVoteStrength = 3;

  /// 每个边缘点给法线方向前后几度内的直线投票（梯度方向有误差）。
  static const int _voteSpread = 3;

  /// 霍夫变换的峰值至少有这么多票（按短边的比例），最多取多少个峰值再细看。
  static const double _minLineVotes = 0.05;
  static const int _maxPeaks = 200;

  /// 候选直线上最长的一段连续边缘至少这么长（按短边的比例）。
  static const double _minRun = 0.1;

  /// 连续边缘允许中间断开几个像素（纸边上偶尔有反光、阴影）。
  static const int _runGap = 3;

  /// 按方向分组（每组 15°），每组最多留几条、总共最多留几条。
  /// 文字行、键盘、桌沿这类横线很多，分组保留才不会把纸的竖边挤掉。
  static const int _sectors = 12;
  static const int _maxLinesPerSector = 8;
  static const int _maxLines = 48;

  /// 一组对边允许的夹角：斜着拍时透视很强，纸的左右两边在照片里能差 30° 以上。
  static const double _maxParallel = 40 * math.pi / 180;

  /// 一组对边至少隔开多远（按短边的比例）。
  static const double _minGap = 0.12;

  /// 两组对边的方向至少相差多少。
  static const double _minCross = 50 * math.pi / 180;

  /// 四个角允许超出照片多少（按长边的比例），超出部分之后会截到照片边上。
  static const double _cornerMargin = 0.03;

  /// 每个角的角度范围（透视下直角会变形）。
  static const double _minCornerAngle = 45;
  static const double _maxCornerAngle = 135;

  /// 纸张面积占照片的比例范围。
  static const double _minArea = 0.08;
  static const double _maxArea = 0.98;

  /// 长宽比上限（两组对边的平均长度之比）。A4 是 1.41，斜着拍时透视会把它拉长或压扁，
  /// 真机照片里在 1.0～1.3 之间；电脑掌托、桌沿围出来的长条有 4:1。
  static const double _maxAspect = 3;

  /// 每条边至少这么大比例的长度上有边缘。
  static const double _minSideSupport = 0.35;

  /// 判断直线上某点"有边缘"：垂直方向几个像素内有方向一致的边缘点。
  static const int _supportReach = 2;
  static const double _supportAngle = 12 * math.pi / 180;

  // ------------------------------------------------------------------ 直线

  /// 霍夫变换：θ 每 1° 一格，ρ 每 1 像素一格。
  static List<_Line> _findLines(_EdgeMap edges) {
    final w = edges.width;
    final h = edges.height;
    final offset = math.sqrt(w * w + h * h).ceil();
    final rhoBins = 2 * offset + 1;
    const thetaBins = 180;
    final cosT = Float64List(thetaBins);
    final sinT = Float64List(thetaBins);
    for (var t = 0; t < thetaBins; t++) {
      cosT[t] = math.cos(t * math.pi / thetaBins);
      sinT[t] = math.sin(t * math.pi / thetaBins);
    }

    final votes = Float32List(thetaBins * rhoBins);
    for (var y = 0; y < h; y++) {
      for (var x = 0; x < w; x++) {
        final i = y * w + x;
        final strength = edges.strength[i];
        if (strength == 0) continue;
        final weight = math.min(strength / _fullVoteStrength, 1.0);
        final center = (edges.normal[i] * thetaBins / math.pi).round();
        for (var d = -_voteSpread; d <= _voteSpread; d++) {
          final t = (center + d) % thetaBins;
          final r = (x * cosT[t] + y * sinT[t] + offset).round();
          votes[t * rhoBins + r] += weight * (1 - d.abs() / (_voteSpread + 1));
        }
      }
    }

    // 局部最大值（θ 方向首尾相接：θ 转过 180° 等于 ρ 取反）
    final minVotes = _minLineVotes * math.min(w, h);
    final peaks = <(double, int, int)>[];
    for (var t = 0; t < thetaBins; t++) {
      for (var r = 0; r < rhoBins; r++) {
        final value = votes[t * rhoBins + r];
        if (value < minVotes) continue;
        var isPeak = true;
        for (var dt = -2; dt <= 2 && isPeak; dt++) {
          var tt = t + dt;
          var flip = false;
          if (tt < 0) {
            tt += thetaBins;
            flip = true;
          } else if (tt >= thetaBins) {
            tt -= thetaBins;
            flip = true;
          }
          for (var dr = -2; dr <= 2; dr++) {
            if (dt == 0 && dr == 0) continue;
            var rr = r + dr;
            if (flip) rr = rhoBins - 1 - rr;
            if (rr < 0 || rr >= rhoBins) continue;
            final other = votes[tt * rhoBins + rr];
            if (other > value ||
                (other == value && tt * rhoBins + rr < t * rhoBins + r)) {
              isPeak = false;
              break;
            }
          }
        }
        if (isPeak) peaks.add((value, t, r));
      }
    }
    peaks.sort((a, b) => b.$1.compareTo(a.$1));

    // 票数高的不一定是纸边（一行行文字、键盘也能攒很多票）：
    // 按"最长的一段连续边缘"重新排序，纸边是又长又连续的直线
    final minRun = _minRun * math.min(w, h);
    final candidates = <_Line>[];
    for (final (_, t, r) in peaks) {
      final line = _Line(t * math.pi / thetaBins, (r - offset).toDouble());
      if (candidates.any((l) => l.isNear(line))) continue;
      line.measureSupport(edges);
      if (line.longestRun >= minRun) candidates.add(line);
      if (candidates.length == _maxPeaks) break;
    }
    candidates.sort((a, b) => b.longestRun.compareTo(a.longestRun));

    // 去重：又粗又模糊的边（桌沿）会在霍夫空间里冒出好几个相邻的峰值。选中一条线后
    // 把它经过的边缘点标记为"已认领"，后面的线只用没认领的点重新量长度，
    // 同一条边的其他峰值就量不出多长了；离得很近的两条真边（纸边和第一行字）互不影响
    final claimed = Uint8List(w * h);
    final perSector = List<int>.filled(_sectors, 0);
    final lines = <_Line>[];
    for (final line in candidates) {
      final sector = (line.theta / math.pi * _sectors).floor() % _sectors;
      if (perSector[sector] == _maxLinesPerSector) continue;
      final unclaimed = line.unclaimedRun(claimed);
      if (unclaimed < math.max(minRun, 0.6 * line.longestRun)) continue;
      line.claim(edges, claimed);
      perSector[sector]++;
      lines.add(line);
      if (lines.length == _maxLines) break;
    }
    return lines;
  }

  // ------------------------------------------------------------------ 四边形

  static _Candidate? _bestQuad(_EdgeMap edges, List<_Line> lines) {
    final minSide = math.min(edges.width, edges.height);
    final pairs = <_Pair>[];
    for (var i = 0; i < lines.length; i++) {
      for (var j = i + 1; j < lines.length; j++) {
        final a = lines[i];
        final b = lines[j];
        var diff = (a.theta - b.theta).abs();
        final wrapped = diff > math.pi / 2;
        if (wrapped) diff = math.pi - diff;
        if (diff > _maxParallel) continue;
        final gap = wrapped ? (a.rho + b.rho).abs() : (a.rho - b.rho).abs();
        if (gap < _minGap * minSide) continue;
        var angle = (a.theta + b.theta + (wrapped ? math.pi : 0)) / 2;
        if (angle >= math.pi) angle -= math.pi;
        pairs.add(_Pair(a, b, angle));
      }
    }

    final luminance = edges.luminanceRange;
    _Candidate? best;
    for (var p = 0; p < pairs.length; p++) {
      for (var q = p + 1; q < pairs.length; q++) {
        final first = pairs[p];
        final second = pairs[q];
        var cross = (first.angle - second.angle).abs();
        if (cross > math.pi / 2) cross = math.pi - cross;
        if (cross < _minCross) continue;
        if (first.shares(second)) continue;
        final candidate = _evaluate(edges, luminance, [
          first.a,
          second.b,
          first.b,
          second.a,
        ]);
        if (candidate != null &&
            (best == null || candidate.score > best.score)) {
          best = candidate;
        }
      }
    }
    return best;
  }

  /// [sides] 按顺序首尾相接：第 i 个角是 sides[i-1] 与 sides[i] 的交点。
  static _Candidate? _evaluate(
    _EdgeMap edges,
    ({double low, double high}) luminance,
    List<_Line> sides,
  ) {
    final corners = _corners(sides);
    if (corners == null) return null;
    final w = edges.width;
    final h = edges.height;
    final margin = _cornerMargin * math.max(w, h);
    for (final c in corners) {
      if (c.dx < -margin ||
          c.dy < -margin ||
          c.dx > w - 1 + margin ||
          c.dy > h - 1 + margin) {
        return null;
      }
    }
    final area = _convexArea(corners);
    if (area == null) return null;
    final fraction = area / (w * h);
    if (fraction < _minArea || fraction > _maxArea) return null;
    final across =
        ((corners[1] - corners[0]).distance +
            (corners[2] - corners[3]).distance) /
        2;
    final down =
        ((corners[3] - corners[0]).distance +
            (corners[2] - corners[1]).distance) /
        2;
    if (math.max(across, down) > _maxAspect * math.min(across, down)) {
      return null;
    }

    var product = 1.0;
    for (var i = 0; i < 4; i++) {
      final support = sides[i].supportBetween(corners[i], corners[(i + 1) % 4]);
      if (support < _minSideSupport) return null;
      product *= support;
    }
    final edgeScore = math.sqrt(math.sqrt(product));

    // 纸一般比周围亮：里面偏暗的四边形（键盘、屏幕）降权
    final inside = edges.meanLuminance(corners);
    final span = math.max(1.0, luminance.high - luminance.low);
    final brightness = ((inside - luminance.low) / span).clamp(0.2, 1.0);

    return _Candidate(
      sides,
      corners,
      edgeScore *
          edgeScore *
          _cornerEvidence(sides, corners) *
          edges.innerBandConsistency(corners) *
          brightness *
          math.sqrt(fraction),
    );
  }

  /// 角上要真的有边：两条边的边缘都要一直延伸到角上。几张纸错开叠放时，一张纸的边
  /// 和另一张纸的边的延长线会交出一个"虚拟"的角，那里其实有一条边是空的。
  /// 每个角取两条边靠近角的一小段里较弱的那个，四个角取几何平均。
  static double _cornerEvidence(List<_Line> sides, List<Offset> corners) {
    var product = 1.0;
    for (var i = 0; i < 4; i++) {
      final corner = corners[i];
      Offset near(Offset toward) {
        final length = (toward - corner).distance;
        final reach = math.max(6.0, 0.15 * length);
        return Offset.lerp(corner, toward, math.min(1.0, reach / length))!;
      }

      final outgoing = sides[i].supportBetween(
        corner,
        near(corners[(i + 1) % 4]),
      );
      final incoming = sides[(i + 3) % 4].supportBetween(
        near(corners[(i + 3) % 4]),
        corner,
      );
      product *= math.max(0.05, math.min(outgoing, incoming));
    }
    return math.sqrt(math.sqrt(product));
  }

  /// 第 i 个角 = sides[i-1] ∩ sides[i]。
  static List<Offset>? _corners(List<_Line> sides) {
    final corners = <Offset>[];
    for (var i = 0; i < 4; i++) {
      final c = sides[(i + 3) % 4].intersect(sides[i]);
      if (c == null) return null;
      corners.add(c);
    }
    return corners;
  }

  /// 凸四边形、每个角在允许范围内时返回面积，否则返回 null。
  static double? _convexArea(List<Offset> corners) {
    var sign = 0;
    var twiceArea = 0.0;
    for (var i = 0; i < 4; i++) {
      final a = corners[i];
      final b = corners[(i + 1) % 4];
      final c = corners[(i + 2) % 4];
      final u = a - b;
      final v = c - b;
      final turn = u.dx * v.dy - u.dy * v.dx;
      final s = turn.sign.toInt();
      if (s == 0 || (sign != 0 && s != sign)) return null;
      sign = s;
      twiceArea += a.dx * b.dy - b.dx * a.dy;
      final cos = (u.dx * v.dx + u.dy * v.dy) / (u.distance * v.distance);
      final angle = math.acos(cos.clamp(-1.0, 1.0)) * 180 / math.pi;
      if (angle < _minCornerAngle || angle > _maxCornerAngle) return null;
    }
    return twiceArea.abs() / 2;
  }

  // ------------------------------------------------------------------ 精修

  /// 霍夫变换的直线只精确到 1° 和 1 像素：用每条边附近、方向一致的边缘点重新拟合。
  static List<Offset> _refine(_EdgeMap edges, _Candidate candidate) {
    final corners = candidate.corners;
    final refitted = [
      for (var i = 0; i < 4; i++)
        _refit(edges, candidate.sides[i], corners[i], corners[(i + 1) % 4]) ??
            candidate.sides[i],
    ];
    final refined = _corners(refitted);
    if (refined == null) return corners;
    // 拟合被别的边缘带偏时（角点移动太多）不采用
    for (var i = 0; i < 4; i++) {
      if ((refined[i] - corners[i]).distance > 4) return corners;
    }
    return refined;
  }

  static _Line? _refit(_EdgeMap edges, _Line line, Offset from, Offset to) {
    final w = edges.width;
    final h = edges.height;
    final t0 = math.min(line.paramOf(from), line.paramOf(to));
    final t1 = math.max(line.paramOf(from), line.paramOf(to));
    // 两端各让出一点，避开角上另一条边的边缘点
    final inset = (t1 - t0) * 0.08;
    final used = <int>{};
    var sw = 0.0, sx = 0.0, sy = 0.0, sxx = 0.0, syy = 0.0, sxy = 0.0;
    for (var t = t0 + inset; t <= t1 - inset; t += 1) {
      final p = line.at(t);
      for (var s = -3; s <= 3; s++) {
        final x = (p.dx + s * line.nx).round();
        final y = (p.dy + s * line.ny).round();
        if (x < 0 || y < 0 || x >= w || y >= h) continue;
        final i = y * w + x;
        final strength = edges.strength[i];
        if (strength == 0 || !line.alignedWith(edges.normal[i])) continue;
        if (!used.add(i)) continue;
        final weight = math.min(strength / _fullVoteStrength, 1.0);
        sw += weight;
        sx += weight * x;
        sy += weight * y;
        sxx += weight * x * x;
        syy += weight * y * y;
        sxy += weight * x * y;
      }
    }
    if (used.length < 8) return null;
    final mx = sx / sw;
    final my = sy / sw;
    final cxx = sxx / sw - mx * mx;
    final cyy = syy / sw - my * my;
    final cxy = sxy / sw - mx * my;
    // 主方向是直线方向，法线与它垂直
    var theta = 0.5 * math.atan2(2 * cxy, cxx - cyy) + math.pi / 2;
    while (theta >= math.pi) {
      theta -= math.pi;
    }
    while (theta < 0) {
      theta += math.pi;
    }
    return _Line(theta, mx * math.cos(theta) + my * math.sin(theta));
  }

  /// 按围绕中心的角度排序，从左上角开始顺时针（屏幕坐标 y 向下）。
  static List<Offset> _clockwiseFromTopLeft(List<Offset> corners) {
    final cx = corners.fold(0.0, (s, c) => s + c.dx) / 4;
    final cy = corners.fold(0.0, (s, c) => s + c.dy) / 4;
    double angleOf(Offset c) => math.atan2(c.dy - cy, c.dx - cx);
    final sorted = [...corners]
      ..sort((a, b) => angleOf(a).compareTo(angleOf(b)));
    const upLeft = -3 * math.pi / 4;
    var start = 0;
    var closest = double.infinity;
    for (var i = 0; i < 4; i++) {
      var diff = (angleOf(sorted[i]) - upLeft).abs();
      if (diff > math.pi) diff = 2 * math.pi - diff;
      if (diff < closest) {
        closest = diff;
        start = i;
      }
    }
    return [for (var k = 0; k < 4; k++) sorted[(start + k) % 4]];
  }
}

/// [PaperEdgeFinder.analyze] 的结果，测试和调参时查看中间结果用。
@visibleForTesting
class PaperEdgeResult {
  const PaperEdgeResult({required this.lines, this.corners, this.score = 0});

  /// 候选直线：法线角 θ（0～π）和到原点的距离 ρ（像素）。
  final List<({double theta, double rho})> lines;

  /// 纸张的四个角（左上、右上、右下、左下）；没找到时为 null。
  final List<Offset>? corners;
  final double score;
}

/// 边缘图：模糊 → 梯度（亮度和颜色合在一起）→ 非极大值抑制。
class _EdgeMap {
  _EdgeMap._(
    this.width,
    this.height,
    this.channels,
    this.strength,
    this.normal,
  );

  factory _EdgeMap.of(img.Image image, double blurSigma) {
    final source = image.format == img.Format.uint8 && !image.hasPalette
        ? image
        : image.convert(format: img.Format.uint8, numChannels: 3);
    final w = source.width;
    final h = source.height;
    final n = w * h;
    final rgb = source.getBytes(order: img.ChannelOrder.rgb);
    final lum = Float32List(n);
    // 两个颜色通道：红-绿、黄-蓝。白纸和白桌面亮度差不多时，颜色往往不同
    final redGreen = Float32List(n);
    final yellowBlue = Float32List(n);
    for (var i = 0, j = 0; i < n; i++, j += 3) {
      final r = rgb[j].toDouble();
      final g = rgb[j + 1].toDouble();
      final b = rgb[j + 2].toDouble();
      lum[i] = 0.299 * r + 0.587 * g + 0.114 * b;
      redGreen[i] = r - g;
      yellowBlue[i] = (r + g) / 2 - b;
    }
    // 光线暗、对比度低的照片，亮度范围窄，纸边的梯度跟着变小，会低于下面按正常照片
    // 定的阈值。先把亮度范围拉开到正常照片的水平（颜色通道同样放大）
    final gain = _contrastGain(lum);
    if (gain > 1) {
      for (var i = 0; i < n; i++) {
        lum[i] *= gain;
        redGreen[i] *= gain;
        yellowBlue[i] *= gain;
      }
    }
    final channels = [
      for (final c in [lum, redGreen, yellowBlue]) _blur(c, w, h, blurSigma),
    ];

    // Sobel + 颜色结构张量：三个通道的变化合在一起算。纸边上亮度的一道淡影子
    // 和颜色的变化叠加起来，比只看任何一个通道都明显
    final dirX = Float32List(n);
    final dirY = Float32List(n);
    final magnitude = Float32List(n);
    for (var y = 1; y < h - 1; y++) {
      for (var x = 1; x < w - 1; x++) {
        final i = y * w + x;
        var jxx = 0.0;
        var jyy = 0.0;
        var jxy = 0.0;
        for (final p in channels) {
          final sx =
              (p[i - w + 1] +
                  2 * p[i + 1] +
                  p[i + w + 1] -
                  p[i - w - 1] -
                  2 * p[i - 1] -
                  p[i + w - 1]) /
              8;
          final sy =
              (p[i + w - 1] +
                  2 * p[i + w] +
                  p[i + w + 1] -
                  p[i - w - 1] -
                  2 * p[i - w] -
                  p[i - w + 1]) /
              8;
          jxx += sx * sx;
          jyy += sy * sy;
          jxy += sx * sy;
        }
        final half = (jxx - jyy) / 2;
        final largest = (jxx + jyy) / 2 + math.sqrt(half * half + jxy * jxy);
        final angle = 0.5 * math.atan2(2 * jxy, jxx - jyy);
        dirX[i] = math.cos(angle);
        dirY[i] = math.sin(angle);
        magnitude[i] = math.sqrt(largest);
      }
    }

    // 噪声水平：纸面、桌面这些平坦区域的梯度。用 25% 分位估计——中位数会被
    // 键盘、衣服这类纹理抬高，阈值跟着变高，白纸白桌的淡边就丢了
    final sample = <double>[for (var i = 0; i < n; i += 7) magnitude[i]]
      ..sort();
    final threshold = math.max(
      0.6,
      PaperEdgeFinder._noiseMultiple * sample[sample.length ~/ 4],
    );

    // 非极大值抑制：只保留梯度方向上最强的那个像素，边缘细到一像素宽
    const tan22 = 0.4142;
    final strength = Float32List(n);
    final normal = Float32List(n);
    for (var y = 1; y < h - 1; y++) {
      for (var x = 1; x < w - 1; x++) {
        final i = y * w + x;
        final m = magnitude[i];
        if (m < threshold) continue;
        final ax = dirX[i].abs();
        final ay = dirY[i].abs();
        final int before;
        final int after;
        if (ay <= ax * tan22) {
          before = i - 1;
          after = i + 1;
        } else if (ax <= ay * tan22) {
          before = i - w;
          after = i + w;
        } else if ((dirX[i] > 0) == (dirY[i] > 0)) {
          before = i - w - 1;
          after = i + w + 1;
        } else {
          before = i - w + 1;
          after = i + w - 1;
        }
        if (m < magnitude[before] || m <= magnitude[after]) continue;
        var angle = math.atan2(dirY[i], dirX[i]);
        if (angle < 0) angle += math.pi;
        if (angle >= math.pi) angle -= math.pi;
        strength[i] = m;
        normal[i] = angle;
      }
    }
    return _EdgeMap._(w, h, channels, strength, normal);
  }

  final int width;
  final int height;

  /// 模糊后的三个通道：亮度、红-绿、黄-蓝。
  final List<Float32List> channels;

  Float32List get luminance => channels[0];

  /// 细化后的边缘强度（每像素变化多少灰度级）；不是边缘的位置为 0。
  final Float32List strength;

  /// 边缘的法线方向，0～π。
  final Float32List normal;

  /// 照片里偏暗、偏亮的亮度（10% 和 90% 分位），用来衡量四边形里面亮不亮。
  late final ({double low, double high}) luminanceRange = () {
    final sample = <double>[
      for (var i = 0; i < luminance.length; i += 5) luminance[i],
    ]..sort();
    return (
      low: sample[sample.length ~/ 10],
      high: sample[sample.length * 9 ~/ 10],
    );
  }();

  /// 四边形里面的平均亮度：在四边形内取 7×7 个点（双线性插值四个角）。
  double meanLuminance(List<Offset> corners) {
    var sum = 0.0;
    var count = 0;
    for (var a = 1; a <= 7; a++) {
      final u = a / 8;
      final top = Offset.lerp(corners[0], corners[1], u)!;
      final bottom = Offset.lerp(corners[3], corners[2], u)!;
      for (var b = 1; b <= 7; b++) {
        final p = Offset.lerp(top, bottom, b / 8)!;
        final x = p.dx.round();
        final y = p.dy.round();
        if (x < 0 || y < 0 || x >= width || y >= height) continue;
        sum += luminance[y * width + x];
        count++;
      }
    }
    return count == 0 ? 0 : sum / count;
  }

  /// 四条边内侧是不是同一种东西（都是纸）：沿每条边在内侧几个像素处取颜色的中位数，
  /// 看四条边之间差多少。0～1，越大越一致。
  ///
  /// 纸边旁边另一条平行的直线（桌沿）也能和纸的另外三条边围成四边形，这时有一条边
  /// 的内侧是桌面，颜色和其他三条边内侧的纸不一样。只比颜色不比亮度：同一张纸
  /// 一边在阴影里，亮度能差 40 多，颜色基本不变。
  double innerBandConsistency(List<Offset> corners) {
    const inset = 4.0;
    const samples = 15;
    final cx = corners.fold(0.0, (s, c) => s + c.dx) / 4;
    final cy = corners.fold(0.0, (s, c) => s + c.dy) / 4;
    final bands = <(double, double)>[];
    for (var i = 0; i < 4; i++) {
      final a = corners[i];
      final b = corners[(i + 1) % 4];
      final length = (b - a).distance;
      if (length == 0) return 0;
      var nx = -(b.dy - a.dy) / length;
      var ny = (b.dx - a.dx) / length;
      final mid = Offset.lerp(a, b, 0.5)!;
      if ((cx - mid.dx) * nx + (cy - mid.dy) * ny < 0) {
        nx = -nx;
        ny = -ny;
      }
      final redGreen = <double>[];
      final yellowBlue = <double>[];
      for (var k = 1; k <= samples; k++) {
        final p = Offset.lerp(a, b, k / (samples + 1))!;
        final x = (p.dx + nx * inset).round();
        final y = (p.dy + ny * inset).round();
        if (x < 0 || y < 0 || x >= width || y >= height) continue;
        redGreen.add(channels[1][y * width + x]);
        yellowBlue.add(channels[2][y * width + x]);
      }
      if (redGreen.isEmpty) return 0;
      bands.add((_median(redGreen), _median(yellowBlue)));
    }
    var worst = 0.0;
    for (var i = 0; i < 4; i++) {
      for (var j = i + 1; j < 4; j++) {
        final d1 = bands[i].$1 - bands[j].$1;
        final d2 = bands[i].$2 - bands[j].$2;
        worst = math.max(worst, math.sqrt(d1 * d1 + d2 * d2));
      }
    }
    // 同一张纸四条边内侧的颜色也会差 5 左右（光线、旁边东西的反光），纸和桌面差 15 左右：
    // 差 5 基本不扣分，差 15 只剩两成
    final ratio = worst / 10;
    return 1 / (1 + ratio * ratio * ratio * ratio);
  }

  /// 亮度范围（2% 到 98% 分位）拉到 [_normalSpan] 要放大几倍；正常照片不放大，最多放大 4 倍。
  /// 真机照片（test/fixtures/paper）的亮度范围都在 200 以上。
  static double _contrastGain(Float32List lum) {
    final sample = <double>[for (var i = 0; i < lum.length; i += 7) lum[i]]
      ..sort();
    final span =
        sample[sample.length * 98 ~/ 100] - sample[sample.length * 2 ~/ 100];
    return (_normalSpan / math.max(span, 1)).clamp(1.0, 4.0);
  }

  static const double _normalSpan = 180;

  static double _median(List<double> values) {
    values.sort();
    return values[values.length ~/ 2];
  }

  /// 可分离的高斯模糊，边界取最近的像素。
  static Float32List _blur(Float32List source, int w, int h, double sigma) {
    final radius = (sigma * 3).ceil();
    final kernel = Float64List(2 * radius + 1);
    var total = 0.0;
    for (var k = -radius; k <= radius; k++) {
      final value = math.exp(-(k * k) / (2 * sigma * sigma));
      kernel[k + radius] = value;
      total += value;
    }
    for (var k = 0; k < kernel.length; k++) {
      kernel[k] /= total;
    }
    final horizontal = Float32List(w * h);
    for (var y = 0; y < h; y++) {
      final row = y * w;
      for (var x = 0; x < w; x++) {
        var sum = 0.0;
        for (var k = -radius; k <= radius; k++) {
          final xx = (x + k).clamp(0, w - 1);
          sum += source[row + xx] * kernel[k + radius];
        }
        horizontal[row + x] = sum;
      }
    }
    final out = Float32List(w * h);
    for (var y = 0; y < h; y++) {
      for (var x = 0; x < w; x++) {
        var sum = 0.0;
        for (var k = -radius; k <= radius; k++) {
          final yy = (y + k).clamp(0, h - 1);
          sum += horizontal[yy * w + x] * kernel[k + radius];
        }
        out[y * w + x] = sum;
      }
    }
    return out;
  }
}

/// 直线 x·cosθ + y·sinθ = ρ。直线上的点用参数 t 表示：沿法线走 ρ，再沿直线方向走 t。
class _Line {
  _Line(this.theta, this.rho) : nx = math.cos(theta), ny = math.sin(theta);

  final double theta;
  final double rho;
  final double nx;
  final double ny;

  Offset at(double t) => Offset(rho * nx - t * ny, rho * ny + t * nx);

  double paramOf(Offset p) => -p.dx * ny + p.dy * nx;

  Offset? intersect(_Line other) {
    final det = nx * other.ny - ny * other.nx;
    if (det.abs() < 1e-6) return null;
    return Offset(
      (rho * other.ny - ny * other.rho) / det,
      (nx * other.rho - rho * other.nx) / det,
    );
  }

  /// 边缘点的法线方向与这条直线一致。
  bool alignedWith(double angle) {
    var diff = (angle - theta).abs();
    if (diff > math.pi / 2) diff = math.pi - diff;
    return diff <= PaperEdgeFinder._supportAngle;
  }

  /// 与另一条直线几乎重合（角度差 ≤ 1°，距离 ≤ 2 像素）。只去掉霍夫空间里紧挨着的峰值，
  /// 真正的去重靠认领边缘点：纸边离第一行字往往只有几个像素，叠放的两张纸的边在角上
  /// 交汇，按角度、距离合并会把它们"吞掉"。
  bool isNear(_Line other) {
    var diff = (theta - other.theta).abs();
    final wrapped = diff > math.pi / 2;
    if (wrapped) diff = math.pi - diff;
    final distance = wrapped
        ? (rho + other.rho).abs()
        : (rho - other.rho).abs();
    return diff <= math.pi / 180 && distance <= 2;
  }

  // 沿直线每 1 像素一个采样点，记下垂直方向几个像素内方向一致的边缘点（没有为 -1），
  // 再存成前缀和：任意一段上有边缘的比例都能 O(1) 算出
  late final double _t0;
  late final Int32List _pixels;
  late final Float32List _support;

  /// 最长的一段连续边缘（像素，允许中间断开几个像素）。
  late final int longestRun;

  void measureSupport(_EdgeMap edges) {
    final w = edges.width;
    final h = edges.height;
    final half = math.sqrt(w * w + h * h);
    _t0 = -half;
    final count = (2 * half).ceil() + 1;
    final pixels = Int32List(count);
    final prefix = Float32List(count + 1);
    for (var k = 0; k < count; k++) {
      final p = at(_t0 + k);
      var found = -1;
      // 由近及远：0, -1, +1, -2, +2。认领时只占用离这条线最近的边缘点，
      // 不会占掉旁边另一条边的点
      for (
        var j = 0;
        j <= 2 * PaperEdgeFinder._supportReach && found < 0;
        j++
      ) {
        final s = j.isOdd ? -(j + 1) ~/ 2 : j ~/ 2;
        final x = (p.dx + s * nx).round();
        final y = (p.dy + s * ny).round();
        if (x < 0 || y < 0 || x >= w || y >= h) continue;
        final i = y * w + x;
        if (edges.strength[i] > 0 && alignedWith(edges.normal[i])) found = i;
      }
      pixels[k] = found;
      prefix[k + 1] = prefix[k] + (found >= 0 ? 1 : 0);
    }
    _pixels = pixels;
    _support = prefix;
    longestRun = _longestRun(null);
  }

  /// 只用没被认领的边缘点量出的最长连续边缘。
  int unclaimedRun(Uint8List claimed) => _longestRun(claimed);

  /// 把这条线经过的边缘点（连同垂直方向两侧各一个像素）标记为已认领。
  void claim(_EdgeMap edges, Uint8List claimed) {
    final w = edges.width;
    final h = edges.height;
    for (final i in _pixels) {
      if (i < 0) continue;
      final x = i % w;
      final y = i ~/ w;
      for (var s = -1; s <= 1; s++) {
        final xx = (x + s * nx).round();
        final yy = (y + s * ny).round();
        if (xx < 0 || yy < 0 || xx >= w || yy >= h) continue;
        claimed[yy * w + xx] = 1;
      }
    }
  }

  int _longestRun(Uint8List? claimed) {
    var longest = 0;
    var runStart = -1;
    var lastHit = -1;
    for (var k = 0; k < _pixels.length; k++) {
      final i = _pixels[k];
      if (i < 0 || (claimed != null && claimed[i] != 0)) continue;
      if (runStart < 0 || k - lastHit - 1 > PaperEdgeFinder._runGap) {
        runStart = k;
      }
      lastHit = k;
      longest = math.max(longest, k - runStart + 1);
    }
    return longest;
  }

  /// 两点之间的线段上，有边缘的长度占多少。
  double supportBetween(Offset a, Offset b) {
    final last = _support.length - 1;
    final ka = (paramOf(a) - _t0).round().clamp(0, last);
    final kb = (paramOf(b) - _t0).round().clamp(0, last);
    final lo = math.min(ka, kb);
    final hi = math.max(ka, kb);
    if (hi == lo) return 0;
    return (_support[hi] - _support[lo]) / (hi - lo);
  }
}

/// 一组对边。
class _Pair {
  _Pair(this.a, this.b, this.angle);

  final _Line a;
  final _Line b;

  /// 两条线法线方向的平均值，0～π。
  final double angle;

  bool shares(_Pair other) =>
      identical(a, other.a) ||
      identical(a, other.b) ||
      identical(b, other.a) ||
      identical(b, other.b);
}

class _Candidate {
  _Candidate(this.sides, this.corners, this.score);

  /// 四条边，首尾相接：第 i 个角是 sides[i-1] 与 sides[i] 的交点。
  final List<_Line> sides;
  final List<Offset> corners;
  final double score;
}
