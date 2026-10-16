import 'dart:typed_data';
import 'dart:ui';

/// 射影变换（单应矩阵）：把一个四边形的四个角映射到另一个四边形，四边形里面的点跟着透视变形。
///
/// 自动扫描的"摆正"动画用它：照片里歪着的纸（四边形），逐渐变成端正的矩形
/// （capture.md「自动扫描」）。纯数学，不依赖 Flutter 的组件。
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

  /// 把 [from] 的四个角（左上、右上、右下、左下）映射到 [to] 的四个角。
  /// 四个角里有三个在一条线上（四边形塌了）时算不出来，返回 null。
  static Homography? fromQuads(List<Offset> from, List<Offset> to) {
    assert(from.length == 4 && to.length == 4);
    final source = _unitSquareTo(from);
    final target = _unitSquareTo(to);
    if (source == null || target == null) return null;
    final back = source.inverse();
    return back == null ? null : target._then(back);
  }

  /// 单位正方形（0,0）（1,0）（1,1）（0,1）映射到 [quad] 的四个角（Heckbert 的做法）。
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
      // 平行四边形：不需要透视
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

  // 3×3 矩阵（按行）：[a b c; d e f; g h i]
  final double _a, _b, _c, _d, _e, _f, _g, _h, _i;

  /// 把 [p] 映射过去。
  Offset map(Offset p) {
    final w = _g * p.dx + _h * p.dy + _i;
    return Offset(
      (_a * p.dx + _b * p.dy + _c) / w,
      (_d * p.dx + _e * p.dy + _f) / w,
    );
  }

  /// 反过来的变换；矩阵不可逆时返回 null。
  Homography? inverse() {
    // 伴随矩阵（不用除以行列式：射影变换乘以常数不变，最后统一归一化）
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

  /// 先做 [other]，再做这个：`(this ∘ other)(p) == this(other(p))`。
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

  /// 右下角的数除成 1（它是 0 时保持原样：变换把原点推到了无穷远，不会发生在正常的画面里）。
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

  /// 3×3 矩阵的九个数（按行：a b c d e f g h i；归一化后 i 是 1）。
  /// 要对大量像素逐个映射时用它，比一个个调 [map] 少分配对象（`FastWarp`）。
  List<double> get coefficients => [_a, _b, _c, _d, _e, _f, _g, _h, _i];

  /// 给 `Canvas.transform` 用的 4×4 矩阵（按列排）：画出来的东西就按这个变换透视变形。
  Float64List toMatrix4() => Float64List.fromList([
    _a, _d, 0, _g, //
    _b, _e, 0, _h,
    0, 0, 1, 0,
    _c, _f, 0, _i,
  ]);
}
