import 'dart:math' as math;
import 'dart:typed_data';

class PageTurn {
  const PageTurn(
    this.turns, {
    this.axisSure = false,
    this.directionSure = false,
    this.cue = 0,
  }) : assert(turns >= 0 && turns < 4);

  final int turns;

  final bool axisSure;

  final bool directionSure;

  final double cue;

  static const unknown = PageTurn(0);

  @override
  String toString() =>
      'PageTurn($turns, axis ${axisSure ? 'sure' : 'unsure'}, '
      'direction ${directionSure ? 'sure' : 'unsure'}, cue ${cue.toStringAsFixed(3)})';
}

abstract final class PageOrientation {
  static const double _referenceSide = 700;

  static const int _inkLevel = 160;

  static const double _minInk = 0.003;

  static const double _border = 0.025;

  static const double _present = 0.004;

  static const int _minLines = 3;

  static const double _axisRatio = 1.5;

  static const double _maxLine = 80;

  static const double _flipMargin = 0.03;

  static const double _sureMargin = 0.01;

  static const int _minCue = 4;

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
      return PageTurn(
        cue != null && cue < -_flipMargin ? 2 : 0,
        axisSure: true,
        directionSure: cue != null && cue.abs() >= _flipMargin,
        cue: cue ?? 0,
      );
    }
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

  static double _longSpan(List<(double, double)> ends) =>
      _percentile([for (final (first, last) in ends) last - first], 0.9);

  static double? _cue(List<(double, double)> ends, int along) {
    if (ends.length < _minCue) return null;
    final starts = [for (final (first, _) in ends) first];
    final lasts = [for (final (_, last) in ends) last];

    final low = _percentile(starts, 0.1);
    final high = _percentile(lasts, 0.9);
    var inward = 0.0;
    var short = 0.0;
    for (var i = 0; i < starts.length; i++) {
      inward += math.max(0.0, starts[i] - low);
      short += math.max(0.0, high - lasts[i]);
    }
    return (short - inward) / starts.length / along;
  }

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

  static double _percentile(List<double> values, double fraction) {
    final sorted = [...values]..sort();
    final position = fraction * (sorted.length - 1);
    final lower = position.floor();
    final upper = position.ceil();
    return sorted[lower] + (sorted[upper] - sorted[lower]) * (position - lower);
  }
}
