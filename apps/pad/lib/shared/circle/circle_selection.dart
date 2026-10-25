import 'dart:math' as math;
import 'dart:ui';

/// 一次真实落笔形成的套索。预测点不进入此模型。
class CircleSelection {
  const CircleSelection._(this.points, this.bounds);
  final List<Offset> points;
  final Rect bounds;

  static CircleSelection? from(List<Offset> points, Size viewport) {
    if (points.length < 6) return null;
    var left = double.infinity, top = double.infinity;
    var right = double.negativeInfinity, bottom = double.negativeInfinity;
    var area = 0.0;
    for (var i = 0; i < points.length; i++) {
      final p = points[i], q = points[(i + 1) % points.length];
      if (!p.dx.isFinite || !p.dy.isFinite) return null;
      left = math.min(left, p.dx);
      top = math.min(top, p.dy);
      right = math.max(right, p.dx);
      bottom = math.max(bottom, p.dy);
      area += p.dx * q.dy - q.dx * p.dy;
    }
    final rect = Rect.fromLTRB(
      left,
      top,
      right,
      bottom,
    ).intersect(Offset.zero & viewport);
    if (rect.width < 24 || rect.height < 24 || area.abs() / 2 < 300) {
      return null;
    }
    if ((points.first - points.last).distance >
        math.max(24, rect.longestSide * .2)) {
      return null;
    }
    return CircleSelection._(List.unmodifiable(points), rect);
  }

  Path get path => Path()..addPolygon(points, true);

  /// 外接矩形只用于快速排除，背景必须与真实圈内区域相交。
  bool overlaps(Rect rect) =>
      bounds.overlaps(rect) &&
      !Path.combine(
        PathOperation.intersect,
        path,
        Path()..addRect(rect),
      ).getBounds().isEmpty;

  /// 图片像素和逻辑坐标分别映射，不能直接使用设备 DPR。
  Rect imageRect(Size viewport, Size image) => Rect.fromLTRB(
    bounds.left / viewport.width * image.width,
    bounds.top / viewport.height * image.height,
    bounds.right / viewport.width * image.width,
    bounds.bottom / viewport.height * image.height,
  );
}
