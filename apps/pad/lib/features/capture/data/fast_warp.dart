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
    int outHeight,
  ) {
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

    final out = Uint8List(outWidth * outHeight * channels);
    final maxX = width - 1;
    final maxY = height - 1;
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
