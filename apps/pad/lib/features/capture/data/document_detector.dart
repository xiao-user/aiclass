import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' show Offset;

import 'package:image/image.dart' as img;

import '../domain/capture_models.dart';
import 'paper_edge_finder.dart';

/// 在照片里找出纸张的四个角，作为整页模式的默认框选（capture.md「框题页」）。
///
/// 纯 Dart 实现，各平台（含鸿蒙）行为一致。两种方法：
/// 1. 找边（[PaperEdgeFinder]）：纸的四条边是四条长直线。白纸放在白桌面上、
///    周围有其他东西、几张纸叠在一起时也能找到
/// 2. 找亮区（找边失败时）：纸张比桌面亮时，取最大的亮色区域——
///    灰度 → 模糊 → Otsu 自动阈值 → 最大的亮色连通区域 → 每行最左、最右点的凸包 →
///    四个方向上的极值点作为四个角 → 检查形状像不像一张纸
///
/// 都找不到（纸张占满整张照片、照片里没有纸）时返回 null，由调用方用默认框。
class DocumentDetector {
  const DocumentDetector({
    this.workingSize = 512,
    this.brightRegionFallback = true,
  });

  /// 在这个尺寸（长边）上检测：角点误差 1 像素左右，也就是 0.2% 左右，速度足够快。
  final int workingSize;

  /// 找边失败时改用找亮区。相机预览里实时找边不用：找亮区没有打分，
  /// 没把握时也会给出一个结果，预览里会乱框。
  final bool brightRegionFallback;

  Quad? detect(img.Image image) {
    final scale = workingSize / math.max(image.width, image.height);
    final small = scale < 1
        ? img.copyResize(
            image,
            width: math.max(1, (image.width * scale).round()),
            height: math.max(1, (image.height * scale).round()),
            interpolation: img.Interpolation.average,
          )
        : image;
    final corners =
        const PaperEdgeFinder().find(small) ??
        (brightRegionFallback ? _brightRegionCorners(small) : null);
    if (corners == null) return null;

    final w = small.width;
    final h = small.height;
    Offset normalized(Offset p) => Offset(
      ((p.dx + 0.5) / w).clamp(0.0, 1.0),
      ((p.dy + 0.5) / h).clamp(0.0, 1.0),
    );
    return Quad(
      normalized(corners[0]),
      normalized(corners[1]),
      normalized(corners[2]),
      normalized(corners[3]),
    );
  }

  /// 找亮区：纸张比桌面亮时，最大的亮色区域就是纸。返回左上、右上、右下、左下（像素坐标）。
  static List<Offset>? _brightRegionCorners(img.Image small) {
    final w = small.width;
    final h = small.height;
    final gray = _blur(_luminance(small), w, h);
    final threshold = _otsu(gray);
    if (threshold == null) return null;

    final paper = _largestBrightRegion(gray, threshold, w, h);
    if (paper == null) return null;
    final coverage = paper.area / (w * h);
    if (coverage < 0.1 || coverage > 0.97) return null;

    final hull = _convexHull(paper.edgePoints);
    if (hull.length < 4) return null;
    final corners = [
      _extreme(hull, (p) => -(p.dx + p.dy)), // 左上
      _extreme(hull, (p) => p.dx - p.dy), // 右上
      _extreme(hull, (p) => p.dx + p.dy), // 右下
      _extreme(hull, (p) => p.dy - p.dx), // 左下
    ];
    return _looksLikePaper(corners, paper.area) ? corners : null;
  }

  static Uint8List _luminance(img.Image image) {
    final out = Uint8List(image.width * image.height);
    for (final pixel in image) {
      out[pixel.y * image.width + pixel.x] = pixel.luminance.toInt().clamp(
        0,
        255,
      );
    }
    return out;
  }

  /// 两次 3×3 均值模糊（近似高斯），去掉纸上文字和噪点对区域的影响。
  static Uint8List _blur(Uint8List source, int w, int h) {
    var current = source;
    for (var pass = 0; pass < 2; pass++) {
      final next = Uint8List(w * h);
      for (var y = 0; y < h; y++) {
        for (var x = 0; x < w; x++) {
          var sum = 0;
          var count = 0;
          for (var dy = -1; dy <= 1; dy++) {
            final yy = y + dy;
            if (yy < 0 || yy >= h) continue;
            for (var dx = -1; dx <= 1; dx++) {
              final xx = x + dx;
              if (xx < 0 || xx >= w) continue;
              sum += current[yy * w + xx];
              count++;
            }
          }
          next[y * w + x] = sum ~/ count;
        }
      }
      current = next;
    }
    return current;
  }

  /// Otsu 阈值：让"亮""暗"两类之间的方差最大。整张图几乎一个颜色时返回 null。
  static int? _otsu(Uint8List gray) {
    final histogram = List<int>.filled(256, 0);
    for (final v in gray) {
      histogram[v]++;
    }
    final total = gray.length;
    var sumAll = 0.0;
    for (var i = 0; i < 256; i++) {
      sumAll += i * histogram[i];
    }
    var sumBackground = 0.0;
    var weightBackground = 0;
    var bestVariance = 0.0;
    int? best;
    for (var t = 0; t < 256; t++) {
      weightBackground += histogram[t];
      if (weightBackground == 0) continue;
      final weightForeground = total - weightBackground;
      if (weightForeground == 0) break;
      sumBackground += t * histogram[t];
      final meanBackground = sumBackground / weightBackground;
      final meanForeground = (sumAll - sumBackground) / weightForeground;
      final variance =
          weightBackground *
          weightForeground *
          math.pow(meanBackground - meanForeground, 2).toDouble();
      if (variance > bestVariance) {
        bestVariance = variance;
        best = t;
      }
    }
    // 两类亮度差太小（例如白纸放在白桌上）就不算找到
    if (best == null || bestVariance / (total * total) < 100) return null;
    return best;
  }

  /// 四连通的最大亮色区域；同时记下每一行的最左、最右点，用来求凸包。
  static _Region? _largestBrightRegion(
    Uint8List gray,
    int threshold,
    int w,
    int h,
  ) {
    final visited = Uint8List(w * h);
    final queue = Int32List(w * h);
    _Region? best;
    for (var start = 0; start < w * h; start++) {
      if (visited[start] == 1 || gray[start] <= threshold) continue;
      final minX = Int32List(h)..fillRange(0, h, w);
      final maxX = Int32List(h)..fillRange(0, h, -1);
      var head = 0;
      var tail = 0;
      var area = 0;
      queue[tail++] = start;
      visited[start] = 1;
      while (head < tail) {
        final index = queue[head++];
        final x = index % w;
        final y = index ~/ w;
        area++;
        if (x < minX[y]) minX[y] = x;
        if (x > maxX[y]) maxX[y] = x;
        for (final next in [
          if (x > 0) index - 1,
          if (x < w - 1) index + 1,
          if (y > 0) index - w,
          if (y < h - 1) index + w,
        ]) {
          if (visited[next] == 0 && gray[next] > threshold) {
            visited[next] = 1;
            queue[tail++] = next;
          }
        }
      }
      if (best == null || area > best.area) {
        best = _Region(area, [
          for (var y = 0; y < h; y++)
            if (maxX[y] >= 0) ...[
              Offset(minX[y].toDouble(), y.toDouble()),
              Offset(maxX[y].toDouble(), y.toDouble()),
            ],
        ]);
      }
    }
    return best;
  }

  /// Andrew 单调链凸包。
  static List<Offset> _convexHull(List<Offset> points) {
    final sorted = [...points]
      ..sort(
        (a, b) => a.dx != b.dx ? a.dx.compareTo(b.dx) : a.dy.compareTo(b.dy),
      );
    if (sorted.length < 3) return sorted;
    double cross(Offset o, Offset a, Offset b) =>
        (a.dx - o.dx) * (b.dy - o.dy) - (a.dy - o.dy) * (b.dx - o.dx);
    final lower = <Offset>[];
    for (final p in sorted) {
      while (lower.length >= 2 &&
          cross(lower[lower.length - 2], lower.last, p) <= 0) {
        lower.removeLast();
      }
      lower.add(p);
    }
    final upper = <Offset>[];
    for (final p in sorted.reversed) {
      while (upper.length >= 2 &&
          cross(upper[upper.length - 2], upper.last, p) <= 0) {
        upper.removeLast();
      }
      upper.add(p);
    }
    return [...lower..removeLast(), ...upper..removeLast()];
  }

  static Offset _extreme(List<Offset> points, double Function(Offset) score) =>
      points.reduce((a, b) => score(a) >= score(b) ? a : b);

  /// 四个角各不相同、围成凸四边形、面积接近整块区域、每个角在 40°～140° 之间。
  static bool _looksLikePaper(List<Offset> corners, int regionArea) {
    for (var i = 0; i < 4; i++) {
      for (var j = i + 1; j < 4; j++) {
        if ((corners[i] - corners[j]).distance < 4) return false;
      }
    }
    var sign = 0;
    var area = 0.0;
    for (var i = 0; i < 4; i++) {
      final a = corners[i];
      final b = corners[(i + 1) % 4];
      final c = corners[(i + 2) % 4];
      final turn =
          (b.dx - a.dx) * (c.dy - b.dy) - (b.dy - a.dy) * (c.dx - b.dx);
      final s = turn.sign.toInt();
      if (s == 0 || (sign != 0 && s != sign)) return false;
      sign = s;
      area += a.dx * b.dy - b.dx * a.dy;

      final u = a - b;
      final v = c - b;
      final cos = (u.dx * v.dx + u.dy * v.dy) / (u.distance * v.distance);
      final angle = math.acos(cos.clamp(-1.0, 1.0)) * 180 / math.pi;
      if (angle < 40 || angle > 140) return false;
    }
    return area.abs() / 2 >= regionArea * 0.85;
  }
}

class _Region {
  _Region(this.area, this.edgePoints);

  final int area;
  final List<Offset> edgePoints;
}
