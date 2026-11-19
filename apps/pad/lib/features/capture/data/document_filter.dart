import 'dart:math' as math;
import 'dart:typed_data';

import 'package:image/image.dart' as img;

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

  final double blackPoint;

  final double whitePoint;

  final double percentile;

  final double floor;

  final double faintBlackPoint;

  final double clearInk;

  final double faintInk;

  static const double _steps = 200;

  static const double _inkShare = 0.01;

  static const double _minContrast = 0.8;

  static int cellSize(int width, int height) =>
      math.max(8, math.max(width, height) ~/ 80);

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

  Uint8List grayPlane(Uint8List rgb, int width, int height) {
    assert(rgb.length >= width * height * 3);
    return grayPlaneOfLuma(_luma(rgb, width * height), width, height);
  }

  static Uint8List lumaPlane(Uint8List rgb, int width, int height) =>
      _luma(rgb, width * height);

  Uint8List grayPlaneOfLuma(Uint8List luma, int width, int height) {
    assert(luma.length >= width * height);
    final cell = cellSize(width, height);
    final grid = _background(luma, width, height, cell);
    final plane = _ratio(luma, width, height, cell, grid);

    var black = blackPoint;
    final faint = _faintness(plane);
    if (faint > 0) {
      black += (faintBlackPoint - blackPoint) * faint;
    }
    _stretch(plane, black);
    return plane;
  }

  static Uint8List _luma(Uint8List rgb, int pixels) {
    final luma = Uint8List(pixels);
    for (var i = 0, j = 0; i < pixels; i++, j += 3) {
      luma[i] = (rgb[j] * 77 + rgb[j + 1] * 150 + rgb[j + 2] * 29) >> 8;
    }
    return luma;
  }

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

    final smooth = _median(values, columns, rows);
    final sorted = Float32List.fromList(smooth)..sort();
    final paper =
        sorted[(sorted.length * 0.7).floor().clamp(0, sorted.length - 1)];
    final lowest = math.max(paper * floor, 1.0);
    for (var i = 0; i < smooth.length; i++) {
      if (smooth[i] < lowest) smooth[i] = lowest;
    }
    return _Grid(smooth, columns, rows);
  }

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

  static Uint8List _ratio(
    Uint8List luma,
    int width,
    int height,
    int cell,
    _Grid grid,
  ) {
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

  void _stretch(Uint8List plane, double black) {
    final levels = Uint8List(256);
    final span = whitePoint - black;
    for (var i = 0; i < 256; i++) {
      final ratio = i / _steps;
      final t = ((ratio - black) / span).clamp(0.0, 1.0);
      final smooth = t * t * (3 - 2 * t);
      final lightEdge = (1 - (1 - ratio) * _minContrast).clamp(0.0, 1.0);
      levels[i] = (math.min(smooth, lightEdge) * 255).round();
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
