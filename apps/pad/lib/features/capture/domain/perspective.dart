import 'dart:math' as math;
import 'dart:ui';

/// 透视矫正后的纸张该是什么尺寸（capture.md「设备端处理」）。
///
/// 不能直接拿照片里四条边的长度当宽高：斜着拍时近处的边长、远处的边短，A4 竖版前倾
/// 45° 拍，量出来的宽高比是 1.1，矫正出来就成了横版，字被压扁。这里按 Zhang & He
/// 《Whiteboard scanning and image enhancement》（2007）的方法，由四个角和相机焦距
/// 算出纸张真实的宽高比，不预设纸张大小：A4、B5、8 开试卷、两页摊开的练习册都一样。
///
/// 焦距：照片 EXIF 里有等效焦距时用它（[focalLengthFromExif]）；没有时，四边形在两个
/// 方向上都有透视的话可以从四个角反算出来；都不行时用常见的手机、平板主摄焦距。
abstract final class Perspective {
  /// 常见主摄的 35 mm 等效焦距（毫米）：手机、平板大多在 24～28 之间。
  static const double typicalEquivalentFocal = 26;

  /// 35 mm 等效焦距换算成像素：按 4:3 画幅的对角线算（等效焦距按传感器对角线定义，
  /// 手机、平板的传感器多是 4:3，16:9 的照片是从中裁出来的，宽度不变）。
  /// 用华为 BZT3 的照片核对过：从纸张四个角反算出的焦距和这样换算的差 4% 以内。
  static double focalLengthFromExif(double equivalentFocal, int longSide) =>
      equivalentFocal / 43.27 * 1.25 * longSide;

  /// 纸张的宽高比（宽 ÷ 高）。[corners] 是左上、右上、右下、左下（像素），
  /// [width]、[height] 是照片大小，[focalLength] 是焦距（像素，没有时传 null）。
  static double aspectRatio(
    List<Offset> corners, {
    required double width,
    required double height,
    double? focalLength,
  }) {
    final naive = _measured(corners);
    final cx = width / 2;
    final cy = height / 2;
    // 以照片中心为原点的齐次坐标：m1 左上、m2 右上、m3 左下、m4 右下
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
      // 两个方向上都有透视时，焦距可以从四个角反算；离常见值太远（四个角不准）时不用
      final denominator = n2.z * n3.z;
      if (denominator.abs() > 1e-12) {
        final estimate = -(n2.x * n3.x + n2.y * n3.y) / denominator;
        if (estimate > 0.25 * typical * typical &&
            estimate < 4 * typical * typical) {
          f2 = estimate;
        }
      }
      f2 ??= typical * typical;
    }
    final ratio = math.sqrt(
      ((n2.x * n2.x + n2.y * n2.y) / f2 + n2.z * n2.z) /
          ((n3.x * n3.x + n3.y * n3.y) / f2 + n3.z * n3.z),
    );
    // 四个角明显不是一个矩形拍出来的（例如框只框了纸的一部分）时，算出来可能离谱
    if (!ratio.isFinite || ratio < 0.25 || ratio > 4) return naive.ratio;
    return ratio;
  }

  /// 矫正输出的宽高（像素）：宽高比按 [aspectRatio]，分辨率按照片里较长的那组对边，
  /// 另一个方向按比例放大，不丢细节。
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

  /// 照片里量出来的宽（上下两条边较长的）、高（左右两条边较长的）。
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
