import 'dart:math' as math;
import 'dart:ui';

abstract final class Perspective {
  static const double typicalEquivalentFocal = 26;

  static const double _minFocalFactor = 0.8;
  static const double _maxFocalFactor = 1.25;

  static double focalLengthFromExif(double equivalentFocal, int longSide) =>
      equivalentFocal / 43.27 * 1.25 * longSide;

  static double aspectRatio(
    List<Offset> corners, {
    required double width,
    required double height,
    double? focalLength,
  }) {
    final naive = _measured(corners);
    final cx = width / 2;
    final cy = height / 2;
    final m1 = _Vec(corners[0].dx - cx, corners[0].dy - cy, 1);
    final m2 = _Vec(corners[1].dx - cx, corners[1].dy - cy, 1);
    final m4 = _Vec(corners[2].dx - cx, corners[2].dy - cy, 1);
    final m3 = _Vec(corners[3].dx - cx, corners[3].dy - cy, 1);
    final d2 = m2.cross(m4).dot(m3);
    final d3 = m3.cross(m4).dot(m2);
    if (d2.abs() < 1e-9 || d3.abs() < 1e-9) return naive.ratio;
    final k2 = m1.cross(m4).dot(m3) / d2;
    final k3 = m1.cross(m4).dot(m2) / d3;
    final n2 = m2 * k2 - m1;
    final n3 = m3 * k3 - m1;

    final typical = focalLengthFromExif(
      typicalEquivalentFocal,
      math.max(width, height).round(),
    );
    var f2 = focalLength == null ? null : focalLength * focalLength;
    if (f2 == null) {
      final denominator = n2.z * n3.z;
      if (denominator.abs() > 1e-12) {
        final estimate = -(n2.x * n3.x + n2.y * n3.y) / denominator;
        final low = _minFocalFactor * typical;
        final high = _maxFocalFactor * typical;
        if (estimate > low * low && estimate < high * high) f2 = estimate;
      }
      f2 ??= typical * typical;
    }
    final ratio = math.sqrt(
      ((n2.x * n2.x + n2.y * n2.y) / f2 + n2.z * n2.z) /
          ((n3.x * n3.x + n3.y * n3.y) / f2 + n3.z * n3.z),
    );
    if (!ratio.isFinite || ratio < 0.25 || ratio > 4) return naive.ratio;
    return ratio;
  }

  static Size outputSize(
    List<Offset> corners, {
    required double width,
    required double height,
    double? focalLength,
  }) {
    final ratio = aspectRatio(
      corners,
      width: width,
      height: height,
      focalLength: focalLength,
    );
    final measured = _measured(corners);
    final across = measured.across;
    final down = measured.down;
    return down * ratio >= across
        ? Size(down * ratio, down)
        : Size(across, across / ratio);
  }

  static ({double across, double down, double ratio}) _measured(
    List<Offset> c,
  ) {
    final across = math.max((c[1] - c[0]).distance, (c[2] - c[3]).distance);
    final down = math.max((c[3] - c[0]).distance, (c[2] - c[1]).distance);
    return (across: across, down: down, ratio: across / math.max(down, 1e-9));
  }
}

class _Vec {
  const _Vec(this.x, this.y, this.z);

  final double x;
  final double y;
  final double z;

  _Vec cross(_Vec o) =>
      _Vec(y * o.z - z * o.y, z * o.x - x * o.z, x * o.y - y * o.x);

  double dot(_Vec o) => x * o.x + y * o.y + z * o.z;

  _Vec operator *(double k) => _Vec(x * k, y * k, z * k);

  _Vec operator -(_Vec o) => _Vec(x - o.x, y - o.y, z - o.z);
}
