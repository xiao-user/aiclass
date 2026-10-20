import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' show Offset;

import '../domain/homography.dart';

/// 快速的透视矫正和 90° 旋转（capture.md「设备端处理」）。纯 Dart，只吃字节数组，各平台一样。
///
/// `package:image` 的 `copyRectify` 每个像素都要新建对象、绕好几层函数，100 万像素的图要
/// 400 毫秒；拍完照等不起，所以这里直接在字节上做双线性取样，同样大小约几十毫秒。
abstract final class FastWarp {
  /// 把 [source]（[width]×[height]，每像素 [channels] 个字节，逐行存放）里 [quad]
  /// （像素坐标，左上、右上、右下、左下）围成的四边形拉成 [outWidth]×[outHeight] 的矩形，
  /// 双线性取样；四边形以外的取样点贴着图的边缘取。
  /// 四边形塌了（三个角在一条线上）、自己和自己交叉、算不出变换时返回 null。
  static Uint8List? warp(
    Uint8List source,
    int width,
    int height,
    int channels,
    List<Offset> quad,
    int outWidth,
    int outHeight, {
    bool antialias = false,
  }) {
    assert(quad.length == 4);
    assert(source.length >= width * height * channels);
    final map = Homography.fromQuads([
      Offset.zero,
      Offset(outWidth.toDouble(), 0),
      Offset(outWidth.toDouble(), outHeight.toDouble()),
      Offset(0, outHeight.toDouble()),
    ], quad);
    if (map == null) return null;
    final k = map.coefficients;
    final a = k[0], b = k[1], c = k[2];
    final d = k[3], e = k[4], f = k[5];
    final g = k[6], h = k[7], i = k[8];
    // 分母是 x、y 的一次函数：输出矩形的四个角上都是正的，整个范围里就都是正的。
    // 否则四边形是塌的（三个角在一条线上）、歪得翻到了背面（自己和自己交叉），取样会除以零
    for (final (cx, cy) in [
      (0.0, 0.0),
      (outWidth.toDouble(), 0.0),
      (outWidth.toDouble(), outHeight.toDouble()),
      (0.0, outHeight.toDouble()),
    ]) {
      if (g * cx + h * cy + i <= 1e-9) return null;
    }

    if (antialias && g.abs() < 1e-12 && h.abs() < 1e-12) {
      final aligned = b.abs() < 1e-9 && d.abs() < 1e-9;
      final swapped = a.abs() < 1e-9 && e.abs() < 1e-9;
      if ((aligned && (a.abs() / i > 1.000001 || e.abs() / i > 1.000001)) ||
          (swapped && (b.abs() / i > 1.000001 || d.abs() / i > 1.000001))) {
        return _axisAligned(
          source,
          width,
          height,
          channels,
          k,
          outWidth,
          outHeight,
          swapped,
        );
      }
    }
    final out = Uint8List(outWidth * outHeight * channels);
    final maxX = width - 1;
    final maxY = height - 1;
    final sums = antialias ? Float64List(channels) : null;
    final grids = <(int, int), _SampleGrid>{};
    _SampleGrid? grid;
    var lastSamplesX = 0, lastSamplesY = 0;
    var o = 0;
    for (var y = 0; y < outHeight; y++) {
      final py = y + 0.5;
      // 这一行第一个像素中心映射过去的分子、分母；往右走一个像素，各加一个固定的数
      var nx = a * 0.5 + b * py + c;
      var ny = d * 0.5 + e * py + f;
      var nw = g * 0.5 + h * py + i;
      for (var x = 0; x < outWidth; x++) {
        var sx = nx / nw - 0.5;
        var sy = ny / nw - 0.5;
        if (antialias) {
          // 输出一个像素在源图上覆盖多大：缩小时在这个范围内均匀取样，
          // 取样间距不超过一个源像素。放大和 1:1 仍只取中心，不额外模糊。
          final ux = (a - g * (sx + 0.5)) / nw;
          final uy = (d - g * (sy + 0.5)) / nw;
          final vx = (b - h * (sx + 0.5)) / nw;
          final vy = (e - h * (sy + 0.5)) / nw;
          final across = math.sqrt(ux * ux + uy * uy);
          final down = math.sqrt(vx * vx + vy * vy);
          final samplesX = across <= 1.000001 ? 1 : across.ceil();
          final samplesY = down <= 1.000001 ? 1 : down.ceil();
          if (samplesX > 1 || samplesY > 1) {
            if (samplesX != lastSamplesX || samplesY != lastSamplesY) {
              grid = grids.putIfAbsent((
                samplesX,
                samplesY,
              ), () => _SampleGrid(k, samplesX, samplesY));
              lastSamplesX = samplesX;
              lastSamplesY = samplesY;
            }
            _average(
              source,
              width,
              height,
              channels,
              nx,
              ny,
              nw,
              grid!,
              sums!,
              out,
              o,
            );
            o += channels;
            nx += a;
            ny += d;
            nw += g;
            continue;
          }
        }
        nx += a;
        ny += d;
        nw += g;
        if (sx < 0) sx = 0;
        if (sy < 0) sy = 0;
        if (sx > maxX) sx = maxX.toDouble();
        if (sy > maxY) sy = maxY.toDouble();
        final x0 = sx.toInt();
        final y0 = sy.toInt();
        final x1 = x0 < maxX ? x0 + 1 : x0;
        final y1 = y0 < maxY ? y0 + 1 : y0;
        final fx = sx - x0;
        final fy = sy - y0;
        final p00 = (y0 * width + x0) * channels;
        final p10 = (y0 * width + x1) * channels;
        final p01 = (y1 * width + x0) * channels;
        final p11 = (y1 * width + x1) * channels;
        for (var ch = 0; ch < channels; ch++) {
          final top =
              source[p00 + ch] + (source[p10 + ch] - source[p00 + ch]) * fx;
          final bottom =
              source[p01 + ch] + (source[p11 + ch] - source[p01 + ch]) * fx;
          out[o++] = (top + (bottom - top) * fy + 0.5).toInt();
        }
      }
    }
    return out;
  }

  /// 缩小处在输出像素的覆盖范围内取多个双线性样本，直接平均到最终像素。
  static void _average(
    Uint8List source,
    int width,
    int height,
    int channels,
    double nx,
    double ny,
    double nw,
    _SampleGrid grid,
    Float64List sums,
    Uint8List out,
    int offset,
  ) {
    sums.fillRange(0, channels, 0);
    final maxX = width - 1;
    final maxY = height - 1;
    final count = grid.x.length;
    for (var sample = 0; sample < count; sample++) {
      final denominator = nw + grid.w[sample];
      var sx = (nx + grid.x[sample]) / denominator - 0.5;
      var sy = (ny + grid.y[sample]) / denominator - 0.5;
      if (sx < 0) sx = 0;
      if (sy < 0) sy = 0;
      if (sx > maxX) sx = maxX.toDouble();
      if (sy > maxY) sy = maxY.toDouble();
      final x0 = sx.toInt();
      final y0 = sy.toInt();
      final x1 = x0 < maxX ? x0 + 1 : x0;
      final y1 = y0 < maxY ? y0 + 1 : y0;
      final fx = sx - x0;
      final fy = sy - y0;
      final p00 = (y0 * width + x0) * channels;
      final p10 = (y0 * width + x1) * channels;
      final p01 = (y1 * width + x0) * channels;
      final p11 = (y1 * width + x1) * channels;
      for (var ch = 0; ch < channels; ch++) {
        final upper =
            source[p00 + ch] + (source[p10 + ch] - source[p00 + ch]) * fx;
        final lower =
            source[p01 + ch] + (source[p11 + ch] - source[p01 + ch]) * fx;
        sums[ch] += upper + (lower - upper) * fy;
      }
    }
    for (var ch = 0; ch < channels; ch++) {
      out[offset + ch] = (sums[ch] / count + 0.5).toInt();
    }
  }

  /// 直角裁切的缩小可分离成横、竖两个加权和，只留一行浮点结果，不建立整张中间图。
  static Uint8List _axisAligned(
    Uint8List source,
    int width,
    int height,
    int channels,
    List<double> k,
    int outWidth,
    int outHeight,
    bool swapped,
  ) {
    final across = swapped ? height : width;
    final down = swapped ? width : height;
    final horizontal = _AxisSpan.build(
      across,
      outWidth,
      k[swapped ? 5 : 2] / k[8],
      k[swapped ? 3 : 0] / k[8],
    );
    final vertical = _AxisSpan.build(
      down,
      outHeight,
      k[swapped ? 2 : 5] / k[8],
      k[swapped ? 1 : 4] / k[8],
    );
    final row = Float64List(across * channels);
    final out = Uint8List(outWidth * outHeight * channels);
    var offset = 0;
    for (final span in vertical) {
      row.fillRange(0, row.length, 0);
      for (var tap = 0; tap < span.weights.length; tap++) {
        final weight = span.weights[tap];
        final line = span.first + tap;
        if (swapped) {
          for (var x = 0; x < across; x++) {
            final input = (x * width + line) * channels;
            final target = x * channels;
            for (var ch = 0; ch < channels; ch++) {
              row[target + ch] += source[input + ch] * weight;
            }
          }
        } else {
          final start = line * width * channels;
          for (var x = 0; x < row.length; x++) {
            row[x] += source[start + x] * weight;
          }
        }
      }
      for (final sample in horizontal) {
        for (var ch = 0; ch < channels; ch++) {
          var sum = 0.0;
          for (var tap = 0; tap < sample.weights.length; tap++) {
            sum +=
                row[(sample.first + tap) * channels + ch] * sample.weights[tap];
          }
          out[offset++] = (sum + 0.5).toInt();
        }
      }
    }
    return out;
  }

  /// 顺时针转 [turns] 个 90°（0～3），每像素 [channels] 个字节。
  /// 返回转好的字节，转了奇数次时宽高互换，调用方自己记着。
  static Uint8List rotate(
    Uint8List source,
    int width,
    int height,
    int channels,
    int turns,
  ) {
    final quarter = turns % 4;
    if (quarter == 0) return source;
    final outWidth = quarter.isOdd ? height : width;
    final outHeight = quarter.isOdd ? width : height;
    final out = Uint8List(source.length);
    var o = 0;
    for (var oy = 0; oy < outHeight; oy++) {
      for (var ox = 0; ox < outWidth; ox++) {
        // 输出的这个像素来自原图的哪里
        final int sx;
        final int sy;
        if (quarter == 1) {
          sx = oy;
          sy = height - 1 - ox;
        } else if (quarter == 2) {
          sx = width - 1 - ox;
          sy = height - 1 - oy;
        } else {
          sx = width - 1 - oy;
          sy = ox;
        }
        final s = (sy * width + sx) * channels;
        for (var ch = 0; ch < channels; ch++) {
          out[o++] = source[s + ch];
        }
      }
    }
    return out;
  }
}

/// 同一取样密度的透视偏移可复用，不为每个输出像素反复计算网格。
class _SampleGrid {
  _SampleGrid(List<double> k, int across, int down)
    : x = Float64List(across * down),
      y = Float64List(across * down),
      w = Float64List(across * down) {
    var index = 0;
    for (var row = 0; row < down; row++) {
      final dy = (row + 0.5) / down - 0.5;
      for (var column = 0; column < across; column++) {
        final dx = (column + 0.5) / across - 0.5;
        x[index] = k[0] * dx + k[1] * dy;
        y[index] = k[3] * dx + k[4] * dy;
        w[index++] = k[6] * dx + k[7] * dy;
      }
    }
  }

  final Float64List x;
  final Float64List y;
  final Float64List w;
}

class _AxisSpan {
  const _AxisSpan(this.first, this.weights);
  final int first;
  final Float64List weights;

  static List<_AxisSpan> build(
    int length,
    int count,
    double origin,
    double step,
  ) {
    return List.generate(count, (index) {
      if (step.abs() <= 1.000001) {
        final center = (origin + (index + 0.5) * step - 0.5).clamp(
          0.0,
          (length - 1).toDouble(),
        );
        final first = center.floor();
        final fraction = center - first;
        return _AxisSpan(
          first,
          Float64List.fromList([
            1 - fraction,
            if (first + 1 < length && fraction > 0) fraction,
          ]),
        );
      }
      final start = origin + index * step;
      final end = start + step;
      final left = math.min(start, end);
      final right = math.max(start, end);
      final first = left.floor().clamp(0, length - 1);
      final last = (right.ceil() - 1).clamp(0, length - 1);
      final weights = Float64List(last - first + 1);
      for (var pixel = first; pixel <= last; pixel++) {
        var covered = math.max(
          0.0,
          math.min(right, pixel + 1) - math.max(left, pixel),
        );
        if (pixel == 0 && left < 0) covered += math.min(right, 0) - left;
        if (pixel == length - 1 && right > length) {
          covered += right - math.max(left, length);
        }
        weights[pixel - first] = covered / step.abs();
      }
      return _AxisSpan(first, weights);
    });
  }
}
