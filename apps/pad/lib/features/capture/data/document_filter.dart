import 'dart:math' as math;
import 'dart:typed_data';

import 'package:image/image.dart' as img;

/// 文稿滤镜（capture.md「设备端处理」）：把拍下的纸变成白底黑字，去掉阴影和底色渐变。
///
/// 自然灰度文稿：去阴影、净化纸面，保留笔画深浅、抗锯齿和铅笔字，避免强黑白效果。
/// 纯 Dart，所有平台一样；耗时和像素数成正比（100 万像素约几十毫秒，要放进 isolate）。
///
/// 做法：
/// 1. 每一小块纸取偏亮的那一档当作这块纸本来的亮度（字再密也拉不低它），平滑成一张"底色图"
/// 2. 原图除以底色图：阴影、台灯的亮暗渐变都变成 1，字是 1 以下的数
/// 3. 温和拉开色阶：只把很深的笔画压黑，保留中灰笔画、边缘和细线的连续过渡
/// 4. 字很淡的照片（拍糊了、分辨率低、铅笔字）：最暗的 1% 像素也只比纸暗一小截，按同一个黑点拉，
///    字会发灰。这时适度提高黑点到 [faintBlackPoint]，先做最多 35% 的 3×3 去噪混合，
///    限制噪点同时保住细笔画；程度按字有多淡连续变化，字够黑时不做淡字处理
///
/// 大块的深色（粗黑线框、黑色实心块）不当成纸的底色：底色图有个下限（整张纸亮度的
/// [floor] 倍），低于它的地方按下限算，实心块仍然是黑的；纸上的阴影一般没有这么深。
class DocumentFilter {
  const DocumentFilter({
    this.blackPoint = 0.25,
    this.whitePoint = 0.96,
    this.percentile = 0.9,
    this.floor = 0.55,
    this.faintBlackPoint = 0.5,
    this.clearInk = 0.5,
    this.faintInk = 0.7,
  }) : assert(faintInk > clearInk),
       assert(whitePoint > blackPoint),
       assert(whitePoint > faintBlackPoint);

  /// 字清晰的照片：比纸暗到这个比例以下的全黑。再高，笔画会变粗、二维码这类细节糊成一团，
  /// 纸面的麻点也会冒出来；字本身就很淡的照片见 [faintBlackPoint]。
  final double blackPoint;

  /// 达到纸的这个比例以上的全白：纸纹、噪点、JPEG 的块状瑕疵都在这条线以上。
  final double whitePoint;

  /// 每一小块里取第几档亮度当作纸的底色（0～1）。
  final double percentile;

  /// 底色图的下限，按整张纸亮度的比例。
  final double floor;

  /// 淡字增强的黑点上限：保留深浅，不把铅笔字和边缘都压成纯黑。
  final double faintBlackPoint;

  /// 最暗的 1% 像素比纸暗到这个比例以下，算字清晰：用 [blackPoint]、不模糊。
  final double clearInk;

  /// 最暗的 1% 像素只暗到这个比例（比它更亮），算字很淡：用 [faintBlackPoint]、整幅模糊；
  /// 在 [clearInk] 和它之间按比例过渡。
  final double faintInk;

  /// 比值（原图 ÷ 底色图）分成的档数：1.0 = 200，所以 0～1.275 放得进一个字节。
  static const double _steps = 200;

  /// 看"字有多暗"取的像素比例：最暗的 1% 基本就是笔画（字再稀也有这么多；
  /// 太小会被灰尘、黑边这类个别点带偏）。
  static const double _inkShare = 0.01;

  /// 全量模糊会把细铅笔线抹淡，只混入少量去噪结果。
  static const double _maxFaintSmoothing = 0.35;

  /// 小块的边长（像素）：比一个字大，比阴影的渐变小。
  static int cellSize(int width, int height) =>
      math.max(8, math.max(width, height) ~/ 80);

  /// 把 [source] 变成白底黑字，返回灰度图（红绿蓝三个通道相同，JPEG / PNG 编码和别的处理都能直接用）。
  img.Image apply(img.Image source) {
    final width = source.width;
    final height = source.height;
    final gray = grayPlane(
      source.getBytes(order: img.ChannelOrder.rgb),
      width,
      height,
    );
    final bytes = Uint8List(width * height * 3);
    for (var i = 0, j = 0; i < gray.length; i++, j += 3) {
      final v = gray[i];
      bytes[j] = v;
      bytes[j + 1] = v;
      bytes[j + 2] = v;
    }
    return img.Image.fromBytes(
      width: width,
      height: height,
      bytes: bytes.buffer,
      numChannels: 3,
    );
  }

  /// [rgb] 是按行排的红绿蓝三个字节一组的像素；返回同样大小的灰度（0 黑～255 白）。
  Uint8List grayPlane(Uint8List rgb, int width, int height) {
    assert(rgb.length >= width * height * 3);
    return grayPlaneOfLuma(_luma(rgb, width * height), width, height);
  }

  /// 红绿蓝字节（每像素 3 个）换成亮度图（0 黑～255 白）。
  static Uint8List lumaPlane(Uint8List rgb, int width, int height) =>
      _luma(rgb, width * height);

  /// 和 [grayPlane] 一样，输入已经是亮度图（每个像素一个字节）：矫正时直接取亮度的话，
  /// 少绕"先出三个通道、再算亮度"这一圈。
  Uint8List grayPlaneOfLuma(Uint8List luma, int width, int height) {
    assert(luma.length >= width * height);
    final cell = cellSize(width, height);
    final grid = _background(luma, width, height, cell);
    final plane = _ratio(luma, width, height, cell, grid);

    var black = blackPoint;
    final faint = _faintness(plane);
    if (faint > 0) {
      _soften(plane, width, height, faint * _maxFaintSmoothing);
      black += (faintBlackPoint - blackPoint) * faint;
    }
    _stretch(plane, black);
    return plane;
  }

  /// 亮度 = 0.299 红 + 0.587 绿 + 0.114 蓝（整数运算）。
  static Uint8List _luma(Uint8List rgb, int pixels) {
    final luma = Uint8List(pixels);
    for (var i = 0, j = 0; i < pixels; i++, j += 3) {
      luma[i] = (rgb[j] * 77 + rgb[j + 1] * 150 + rgb[j + 2] * 29) >> 8;
    }
    return luma;
  }

  /// 每个小块里偏亮的一档，再平滑，再按整张纸的亮度设下限。
  _Grid _background(Uint8List luma, int width, int height, int cell) {
    final columns = (width + cell - 1) ~/ cell;
    final rows = (height + cell - 1) ~/ cell;
    final values = Float32List(columns * rows);
    final histogram = Int32List(256);
    for (var gy = 0; gy < rows; gy++) {
      final y0 = gy * cell;
      final y1 = math.min(y0 + cell, height);
      for (var gx = 0; gx < columns; gx++) {
        final x0 = gx * cell;
        final x1 = math.min(x0 + cell, width);
        histogram.fillRange(0, 256, 0);
        for (var y = y0; y < y1; y++) {
          final row = y * width;
          for (var x = x0; x < x1; x++) {
            histogram[luma[row + x]]++;
          }
        }
        final target = ((x1 - x0) * (y1 - y0) * percentile).ceil();
        var seen = 0;
        var level = 0;
        for (; level < 255; level++) {
          seen += histogram[level];
          if (seen >= target) break;
        }
        values[gy * columns + gx] = level.toDouble();
      }
    }

    // 取邻居的中位数：单独一小块被字压低的值（一格里字比纸多）不算，阴影的边也不会被抹开
    final smooth = _median(values, columns, rows);
    // 整张纸的亮度：偏亮的那一档（纸占大半，大块阴影、深色块拉不低它）
    final sorted = Float32List.fromList(smooth)..sort();
    final paper =
        sorted[(sorted.length * 0.7).floor().clamp(0, sorted.length - 1)];
    final lowest = math.max(paper * floor, 1.0);
    for (var i = 0; i < smooth.length; i++) {
      if (smooth[i] < lowest) smooth[i] = lowest;
    }
    return _Grid(smooth, columns, rows);
  }

  /// 3×3 中位数，边上的格子只取存在的邻居。
  static Float32List _median(Float32List values, int columns, int rows) {
    final out = Float32List(values.length);
    final around = Float32List(9);
    for (var y = 0; y < rows; y++) {
      for (var x = 0; x < columns; x++) {
        var count = 0;
        for (var dy = -1; dy <= 1; dy++) {
          final yy = y + dy;
          if (yy < 0 || yy >= rows) continue;
          for (var dx = -1; dx <= 1; dx++) {
            final xx = x + dx;
            if (xx < 0 || xx >= columns) continue;
            // 插入排序：最多 9 个数
            final v = values[yy * columns + xx];
            var i = count++;
            while (i > 0 && around[i - 1] > v) {
              around[i] = around[i - 1];
              i--;
            }
            around[i] = v;
          }
        }
        out[y * columns + x] = around[count ~/ 2];
      }
    }
    return out;
  }

  /// 原图 ÷ 底色图（双线性插值到每个像素），乘 [_steps] 取整（最大 255）。
  static Uint8List _ratio(
    Uint8List luma,
    int width,
    int height,
    int cell,
    _Grid grid,
  ) {
    // 每一列的两个相邻格子和权重（格子的中心在 (g + 0.5) * cell）
    final left = Int32List(width);
    final right = Int32List(width);
    final across = Float32List(width);
    for (var x = 0; x < width; x++) {
      final f = (x + 0.5) / cell - 0.5;
      final i = f.floor();
      across[x] = f - i;
      left[x] = i.clamp(0, grid.columns - 1);
      right[x] = (i + 1).clamp(0, grid.columns - 1);
    }

    final out = Uint8List(width * height);
    final line = Float32List(grid.columns);
    for (var y = 0; y < height; y++) {
      final f = (y + 0.5) / cell - 0.5;
      final i = f.floor();
      final down = f - i;
      final upper = i.clamp(0, grid.rows - 1) * grid.columns;
      final lower = (i + 1).clamp(0, grid.rows - 1) * grid.columns;
      for (var gx = 0; gx < grid.columns; gx++) {
        line[gx] =
            grid.values[upper + gx] +
            (grid.values[lower + gx] - grid.values[upper + gx]) * down;
      }
      final row = y * width;
      for (var x = 0; x < width; x++) {
        final a = line[left[x]];
        final background = a + (line[right[x]] - a) * across[x];
        final index = (luma[row + x] * _steps / background).toInt();
        out[row + x] = index > 255 ? 255 : index;
      }
    }
    return out;
  }

  /// 字有多淡：0 = 清晰（最暗的 1% 像素比纸暗到 [clearInk] 以下），1 = 很淡（只暗到 [faintInk] 以上），
  /// 中间连续过渡。
  double _faintness(Uint8List ratio) {
    if (ratio.isEmpty) return 0;
    final histogram = Int32List(256);
    for (final v in ratio) {
      histogram[v]++;
    }
    final target = (ratio.length * _inkShare).ceil();
    var seen = 0;
    var level = 0;
    for (; level < 255; level++) {
      seen += histogram[level];
      if (seen >= target) break;
    }
    return ((level / _steps - clearInk) / (faintInk - clearInk)).clamp(
      0.0,
      1.0,
    );
  }

  /// 3×3 二项式模糊（权重 1 2 1 / 2 4 2 / 1 2 1），按 [amount] 和原值混合，原地改；边上重复最外一圈。
  static void _soften(Uint8List plane, int width, int height, double amount) {
    // 横向 1 2 1 的加权和（最大 4 × 255），只留上、中、下三行：原地改的时候，下面的行还是原值
    var up = Int32List(width);
    var middle = Int32List(width);
    var down = Int32List(width);
    void rowSums(int y, Int32List into) {
      final row = y * width;
      for (var x = 0; x < width; x++) {
        final left = plane[row + (x > 0 ? x - 1 : 0)];
        final right = plane[row + (x < width - 1 ? x + 1 : x)];
        into[x] = left + 2 * plane[row + x] + right;
      }
    }

    rowSums(0, up);
    rowSums(0, middle);
    rowSums(math.min(1, height - 1), down);
    for (var y = 0; y < height; y++) {
      final row = y * width;
      for (var x = 0; x < width; x++) {
        final soft = (up[x] + 2 * middle[x] + down[x]) / 16;
        final value = plane[row + x];
        plane[row + x] = (value + (soft - value) * amount).round();
      }
      final spare = up;
      up = middle;
      middle = down;
      down = spare;
      if (y + 1 < height) rowSums(math.min(y + 2, height - 1), down);
    }
  }

  /// 按黑点、白点拉开色阶（平滑阶梯），原地改。
  void _stretch(Uint8List plane, double black) {
    final levels = Uint8List(256);
    final span = whitePoint - black;
    for (var i = 0; i < 256; i++) {
      final t = ((i / _steps - black) / span).clamp(0.0, 1.0);
      levels[i] = (t * t * (3 - 2 * t) * 255).round();
    }
    for (var i = 0; i < plane.length; i++) {
      plane[i] = levels[plane[i]];
    }
  }
}

class _Grid {
  const _Grid(this.values, this.columns, this.rows);

  final Float32List values;
  final int columns;
  final int rows;
}
