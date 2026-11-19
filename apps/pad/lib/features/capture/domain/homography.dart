import 'dart:typed_data';
import 'dart:ui';

class Homography {
  const Homography._(
    this._a,
    this._b,
    this._c,
    this._d,
    this._e,
    this._f,
    this._g,
    this._h,
    this._i,
  );

  static Homography? fromQuads(List<Offset> from, List<Offset> to) {
    assert(from.length == 4 && to.length == 4);
    final source = _unitSquareTo(from);
    final target = _unitSquareTo(to);
    if (source == null || target == null) return null;
    final back = source.inverse();
    return back == null ? null : target._then(back);
  }

  static Homography? _unitSquareTo(List<Offset> quad) {
    final p0 = quad[0];
    final p1 = quad[1];
    final p2 = quad[2];
    final p3 = quad[3];
    final dx1 = p1.dx - p2.dx;
    final dx2 = p3.dx - p2.dx;
    final dx3 = p0.dx - p1.dx + p2.dx - p3.dx;
    final dy1 = p1.dy - p2.dy;
    final dy2 = p3.dy - p2.dy;
    final dy3 = p0.dy - p1.dy + p2.dy - p3.dy;
    if (dx3.abs() < _epsilon && dy3.abs() < _epsilon) {
      return Homography._(
        p1.dx - p0.dx,
        p3.dx - p0.dx,
        p0.dx,
        p1.dy - p0.dy,
        p3.dy - p0.dy,
        p0.dy,
        0,
        0,
        1,
      );
    }
    final det = dx1 * dy2 - dx2 * dy1;
    if (det.abs() < _epsilon) return null;
    final g = (dx3 * dy2 - dx2 * dy3) / det;
    final h = (dx1 * dy3 - dx3 * dy1) / det;
    return Homography._(
      p1.dx - p0.dx + g * p1.dx,
      p3.dx - p0.dx + h * p3.dx,
      p0.dx,
      p1.dy - p0.dy + g * p1.dy,
      p3.dy - p0.dy + h * p3.dy,
      p0.dy,
      g,
      h,
      1,
    );
  }

  static const double _epsilon = 1e-12;

  final double _a, _b, _c, _d, _e, _f, _g, _h, _i;

  Offset map(Offset p) {
    final w = _g * p.dx + _h * p.dy + _i;
    return Offset(
      (_a * p.dx + _b * p.dy + _c) / w,
      (_d * p.dx + _e * p.dy + _f) / w,
    );
  }

  Homography? inverse() {
    final a = _e * _i - _f * _h;
    final b = _c * _h - _b * _i;
    final c = _b * _f - _c * _e;
    final d = _f * _g - _d * _i;
    final e = _a * _i - _c * _g;
    final f = _c * _d - _a * _f;
    final g = _d * _h - _e * _g;
    final h = _b * _g - _a * _h;
    final i = _a * _e - _b * _d;
    final det = _a * a + _b * d + _c * g;
    if (det.abs() < _epsilon) return null;
    return Homography._(a, b, c, d, e, f, g, h, i)._normalized();
  }

  Homography _then(Homography other) => Homography._(
    _a * other._a + _b * other._d + _c * other._g,
    _a * other._b + _b * other._e + _c * other._h,
    _a * other._c + _b * other._f + _c * other._i,
    _d * other._a + _e * other._d + _f * other._g,
    _d * other._b + _e * other._e + _f * other._h,
    _d * other._c + _e * other._f + _f * other._i,
    _g * other._a + _h * other._d + _i * other._g,
    _g * other._b + _h * other._e + _i * other._h,
    _g * other._c + _h * other._f + _i * other._i,
  )._normalized();

  Homography _normalized() {
    if (_i.abs() < _epsilon) return this;
    return Homography._(
      _a / _i,
      _b / _i,
      _c / _i,
      _d / _i,
      _e / _i,
      _f / _i,
      _g / _i,
      _h / _i,
      1,
    );
  }

  List<double> get coefficients => [_a, _b, _c, _d, _e, _f, _g, _h, _i];

  Float64List toMatrix4() => Float64List.fromList([
    _a,
    _d,
    0,
    _g,
    _b,
    _e,
    0,
    _h,
    0,
    0,
    1,
    0,
    _c,
    _f,
    0,
    _i,
  ]);
}
