import 'dart:math' as math;
import 'dart:typed_data';

/// 相机预览帧的像素格式。
enum FrameFormat {
  /// 安卓 YUV_420_888：Y、U、V 三个平面，U、V 的宽高各是 Y 的一半；
  /// 相邻像素隔 [FramePlane.bytesPerPixel] 个字节（U、V 交错存放时是 2）。
  yuv420,

  /// 安卓 NV21：一个平面，先是 Y，后面是交错的 V、U（宽高各减半）。
  nv21,

  /// iOS 32BGRA：一个平面，每个像素 4 个字节。
  bgra8888,

  /// 解码好的照片：一个平面，每个像素 4 个字节（红绿蓝透明度）。
  rgba8888,

  /// 解码好的照片：一个平面，每个像素 3 个字节（红绿蓝）。
  rgb888,
}

/// 帧里的一个平面。
class FramePlane {
  const FramePlane(this.bytes, {required this.bytesPerRow, this.bytesPerPixel});

  final Uint8List bytes;

  /// 每行占多少字节（行尾可能有填充，比宽度大）。
  final int bytesPerRow;

  /// 相邻像素隔多少字节（只有安卓给）。
  final int? bytesPerPixel;
}

/// 相机预览的一帧。不用相机插件的类型，测试时可以自己造。
/// 安卓给的是传感器方向（没有转正），iOS 给的已经按界面方向转正。
class CameraFrame {
  const CameraFrame({
    required this.format,
    required this.width,
    required this.height,
    required this.planes,
  });

  final FrameFormat format;
  final int width;
  final int height;
  final List<FramePlane> planes;
}

/// 缩小、转正后的 RGB 小图（每像素 3 个字节，逐行存放）。
class SmallFrame {
  const SmallFrame(this.rgb, {required this.width, required this.height});

  final Uint8List rgb;
  final int width;
  final int height;

  double get aspectRatio => width / height;
}

/// 把预览帧缩成小图，给实时找边用（capture.md「实时找边」）。
///
/// 每个小图像素取它覆盖的那块区域里所有像素的平均，和拍照后找边缩图的方法一样。
/// 不能只取几个点：白纸放在白桌面上时纸边很淡，隔几个像素取一个点的缩图上
/// 纸边会被噪点淹没（test/fixtures/paper/white_desk_edge.jpg 就找不到）。
/// 1080p 的帧要读 300 万个字节，放在后台 isolate 里做。
abstract final class FrameSampler {
  /// 缩到长边 [longSide]（比它小的帧不放大），再顺时针转 [quarterTurns] 个 90°。
  /// 帧的数据和格式对不上（平面不够、长度不够）时返回 null。
  static SmallFrame? sample(
    CameraFrame frame, {
    required int quarterTurns,
    required int longSide,
  }) {
    final w = frame.width;
    final h = frame.height;
    if (w <= 0 || h <= 0) return null;
    final scale = math.min(1.0, longSide / math.max(w, h));
    final sw = math.max(1, (w * scale).round());
    final sh = math.max(1, (h * scale).round());
    final rgb = switch (frame.format) {
      FrameFormat.yuv420 => _yuv420(frame, sw, sh),
      FrameFormat.nv21 => _nv21(frame, sw, sh),
      FrameFormat.bgra8888 => _packed(frame, sw, sh, 4, 2, 1, 0),
      FrameFormat.rgba8888 => _packed(frame, sw, sh, 4, 0, 1, 2),
      FrameFormat.rgb888 => _packed(frame, sw, sh, 3, 0, 1, 2),
    };
    if (rgb == null) return null;
    return _rotate(rgb, sw, sh, quarterTurns % 4);
  }

  static Uint8List? _yuv420(CameraFrame frame, int sw, int sh) {
    if (frame.planes.length < 3) return null;
    final w = frame.width;
    final h = frame.height;
    final cw = (w + 1) >> 1;
    final ch = (h + 1) >> 1;
    final yPlane = frame.planes[0];
    final uPlane = frame.planes[1];
    final vPlane = frame.planes[2];
    final yBytes = yPlane.bytes;
    final uBytes = uPlane.bytes;
    final vBytes = vPlane.bytes;
    final yRow = yPlane.bytesPerRow;
    final uRow = uPlane.bytesPerRow;
    final vRow = vPlane.bytesPerRow;
    final yStep = yPlane.bytesPerPixel ?? 1;
    final uStep = uPlane.bytesPerPixel ?? 1;
    final vStep = vPlane.bytesPerPixel ?? 1;
    // 最后一个像素在数据范围内，循环里就不用逐个检查
    if ((h - 1) * yRow + (w - 1) * yStep >= yBytes.length ||
        (ch - 1) * uRow + (cw - 1) * uStep >= uBytes.length ||
        (ch - 1) * vRow + (cw - 1) * vStep >= vBytes.length) {
      return null;
    }

    final cols = _Cells(w, sw);
    final rows = _Cells(h, sh);
    final chromaCols = _Cells(cw, sw);
    final chromaRows = _Cells(ch, sh);
    final out = Uint8List(sw * sh * 3);
    var o = 0;
    for (var oy = 0; oy < sh; oy++) {
      for (var ox = 0; ox < sw; ox++) {
        var ys = 0;
        for (var py = rows.start[oy]; py < rows.end[oy]; py++) {
          final base = py * yRow;
          for (var px = cols.start[ox]; px < cols.end[ox]; px++) {
            ys += yBytes[base + px * yStep];
          }
        }
        var us = 0;
        var vs = 0;
        for (var cy = chromaRows.start[oy]; cy < chromaRows.end[oy]; cy++) {
          final uBase = cy * uRow;
          final vBase = cy * vRow;
          for (var cx = chromaCols.start[ox]; cx < chromaCols.end[ox]; cx++) {
            us += uBytes[uBase + cx * uStep];
            vs += vBytes[vBase + cx * vStep];
          }
        }
        final n = cols.size(ox) * rows.size(oy);
        final cn = chromaCols.size(ox) * chromaRows.size(oy);
        _yuvToRgb(out, o, ys / n, us / cn, vs / cn);
        o += 3;
      }
    }
    return out;
  }

  static Uint8List? _nv21(CameraFrame frame, int sw, int sh) {
    if (frame.planes.isEmpty) return null;
    final w = frame.width;
    final h = frame.height;
    final cw = (w + 1) >> 1;
    final ch = (h + 1) >> 1;
    final plane = frame.planes[0];
    final bytes = plane.bytes;
    final row = plane.bytesPerRow;
    final vuStart = row * h;
    if (vuStart + (ch - 1) * row + (cw - 1) * 2 + 1 >= bytes.length) {
      return null;
    }

    final cols = _Cells(w, sw);
    final rows = _Cells(h, sh);
    final chromaCols = _Cells(cw, sw);
    final chromaRows = _Cells(ch, sh);
    final out = Uint8List(sw * sh * 3);
    var o = 0;
    for (var oy = 0; oy < sh; oy++) {
      for (var ox = 0; ox < sw; ox++) {
        var ys = 0;
        for (var py = rows.start[oy]; py < rows.end[oy]; py++) {
          final base = py * row;
          for (var px = cols.start[ox]; px < cols.end[ox]; px++) {
            ys += bytes[base + px];
          }
        }
        var us = 0;
        var vs = 0;
        for (var cy = chromaRows.start[oy]; cy < chromaRows.end[oy]; cy++) {
          final base = vuStart + cy * row;
          for (var cx = chromaCols.start[ox]; cx < chromaCols.end[ox]; cx++) {
            vs += bytes[base + cx * 2];
            us += bytes[base + cx * 2 + 1];
          }
        }
        final n = cols.size(ox) * rows.size(oy);
        final cn = chromaCols.size(ox) * chromaRows.size(oy);
        _yuvToRgb(out, o, ys / n, us / cn, vs / cn);
        o += 3;
      }
    }
    return out;
  }

  /// 一个平面、每个像素 [bytesPerPixel] 个字节的帧（iOS 的 BGRA、解码好的照片）：
  /// [red]、[green]、[blue] 是三个颜色在一个像素里的位置。
  static Uint8List? _packed(
    CameraFrame frame,
    int sw,
    int sh,
    int bytesPerPixel,
    int red,
    int green,
    int blue,
  ) {
    if (frame.planes.isEmpty) return null;
    final w = frame.width;
    final h = frame.height;
    final plane = frame.planes[0];
    final bytes = plane.bytes;
    final row = plane.bytesPerRow;
    if ((h - 1) * row + (w - 1) * bytesPerPixel + bytesPerPixel - 1 >=
        bytes.length) {
      return null;
    }

    final cols = _Cells(w, sw);
    final rows = _Cells(h, sh);
    final out = Uint8List(sw * sh * 3);
    var o = 0;
    for (var oy = 0; oy < sh; oy++) {
      for (var ox = 0; ox < sw; ox++) {
        var r = 0;
        var g = 0;
        var b = 0;
        for (var py = rows.start[oy]; py < rows.end[oy]; py++) {
          final base = py * row;
          for (var px = cols.start[ox]; px < cols.end[ox]; px++) {
            final p = base + px * bytesPerPixel;
            r += bytes[p + red];
            g += bytes[p + green];
            b += bytes[p + blue];
          }
        }
        final n = cols.size(ox) * rows.size(oy);
        out[o] = (r / n).round();
        out[o + 1] = (g / n).round();
        out[o + 2] = (b / n).round();
        o += 3;
      }
    }
    return out;
  }

  /// 全范围（JFIF）BT.601：安卓相机给的 YUV 是这种。
  static void _yuvToRgb(Uint8List out, int o, double y, double u, double v) {
    final cb = u - 128;
    final cr = v - 128;
    out[o] = (y + 1.402 * cr).round().clamp(0, 255);
    out[o + 1] = (y - 0.344136 * cb - 0.714136 * cr).round().clamp(0, 255);
    out[o + 2] = (y + 1.772 * cb).round().clamp(0, 255);
  }

  /// 顺时针转 [turns] 个 90°。
  static SmallFrame _rotate(Uint8List rgb, int w, int h, int turns) {
    if (turns == 0) return SmallFrame(rgb, width: w, height: h);
    final outW = turns.isOdd ? h : w;
    final outH = turns.isOdd ? w : h;
    final out = Uint8List(rgb.length);
    var o = 0;
    for (var oy = 0; oy < outH; oy++) {
      for (var ox = 0; ox < outW; ox++) {
        // 输出的这个像素来自原图的哪里
        final int sx;
        final int sy;
        if (turns == 1) {
          sx = oy;
          sy = h - 1 - ox;
        } else if (turns == 2) {
          sx = w - 1 - ox;
          sy = h - 1 - oy;
        } else {
          sx = w - 1 - oy;
          sy = ox;
        }
        final s = (sy * w + sx) * 3;
        out[o] = rgb[s];
        out[o + 1] = rgb[s + 1];
        out[o + 2] = rgb[s + 2];
        o += 3;
      }
    }
    return SmallFrame(out, width: outW, height: outH);
  }
}

/// 把 [source] 个像素分给 [count] 个小图像素：第 k 个小图像素取 [start]～[end] 之间的
/// 像素（不含 end）。每格至少一个像素；格子比像素多时（色度只有一半分辨率）相邻的格子共用。
class _Cells {
  _Cells(int source, int count)
    : start = Int32List(count),
      end = Int32List(count) {
    for (var k = 0; k < count; k++) {
      final from = math.min(k * source ~/ count, source - 1);
      start[k] = from;
      end[k] = math.max(from + 1, (k + 1) * source ~/ count);
    }
  }

  final Int32List start;
  final Int32List end;

  int size(int k) => end[k] - start[k];
}
