import 'dart:ui' show PathMetric;

import 'package:flutter/painting.dart';

import '../../../../design_system/design_system.dart';
import '../../../learning/domain/graph_layout.dart';

/// 细曲线与独立实体箭头：线身提前结束，箭头保留间隔和自身尺寸。
Path graphLinkPath(EdgeCurve curve) => Path()
  ..moveTo(curve.start.dx, curve.start.dy)
  ..cubicTo(
    curve.control1.dx,
    curve.control1.dy,
    curve.control2.dx,
    curve.control2.dy,
    curve.end.dx,
    curve.end.dy,
  );

/// 一条连线的几何：线身（给箭头和间隔留出位置）和实心箭头各一条路径，外加包围盒。
///
/// 随布局算一次、反复使用：重画只是 `drawPath`，不再逐帧 `computeMetrics` / 新建路径
/// （docs/tech/performance.md 规则 5）。补学链的点亮动画要画到一半的线身，用 [shaftTo]。
class GraphLinkShape {
  GraphLinkShape._({
    required this._metric,
    required this.shaftLength,
    required this.shaft,
    required this.arrow,
    required this.bounds,
  });

  /// 曲线退化（长度为 0）时没有形状，返回 null。
  static GraphLinkShape? of(
    EdgeCurve curve, {
    double arrowSize = AppSizes.graphArrowSize,
  }) {
    final metric = graphLinkPath(curve).computeMetrics().firstOrNull;
    if (metric == null || metric.length == 0) return null;
    final shaftLength = (metric.length - arrowSize - AppSizes.graphArrowGap)
        .clamp(0.0, metric.length);
    final shaft = metric.extractPath(0, shaftLength);
    final arrow = Path();
    final tangent = metric.getTangentForOffset(metric.length);
    if (tangent != null) {
      final unit = tangent.vector;
      final normal = Offset(-unit.dy, unit.dx);
      final base = curve.end - unit * arrowSize;
      arrow
        ..moveTo(
          base.dx + normal.dx * arrowSize * .42,
          base.dy + normal.dy * arrowSize * .42,
        )
        ..lineTo(curve.end.dx, curve.end.dy)
        ..lineTo(
          base.dx - normal.dx * arrowSize * .42,
          base.dy - normal.dy * arrowSize * .42,
        )
        ..close();
    }
    return GraphLinkShape._(
      metric: metric,
      shaftLength: shaftLength,
      shaft: shaft,
      arrow: arrow,
      bounds: shaft.getBounds().expandToInclude(arrow.getBounds()),
    );
  }

  final PathMetric _metric;

  /// 线身的长度（不含箭头和间隔）。
  final double shaftLength;
  final Path shaft;
  final Path arrow;

  /// 线身和箭头的包围盒（不含线宽）。
  final Rect bounds;

  /// 画到 [progress]（0～1）时的线身；1 就是整条 [shaft]。
  Path shaftTo(double progress) => progress >= 1
      ? shaft
      : _metric.extractPath(0, shaftLength * progress.clamp(0.0, 1.0));

  /// 画一条：[progress] 不到 1 时只有线身，没有箭头（方向在画完之后才出现）。
  void draw(
    Canvas canvas,
    Color color, {
    required double width,
    double opacity = 1,
    double progress = 1,
  }) {
    canvas.drawPath(
      shaftTo(progress),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..color = color.withValues(alpha: opacity)
        ..strokeWidth = width,
    );
    if (progress < 1) return;
    canvas.drawPath(
      arrow,
      Paint()
        ..color = color.withValues(alpha: opacity)
        ..style = PaintingStyle.fill,
    );
  }
}

/// 一张图上所有连线的几何，按边查。随布局建一次（布局换了才重建）。
class GraphLinkShapes {
  GraphLinkShapes(
    Iterable<GraphEdge> edges,
    EdgeCurve? Function(GraphEdge edge) curveOf,
  ) {
    for (final edge in edges) {
      final curve = curveOf(edge);
      if (curve == null) continue;
      final shape = GraphLinkShape.of(curve);
      if (shape != null) _shapes[edge] = shape;
    }
  }

  final _shapes = <GraphEdge, GraphLinkShape>{};

  /// 这条边的形状；端点没有位置或曲线退化的边没有。
  GraphLinkShape? operator [](GraphEdge edge) => _shapes[edge];

  int get length => _shapes.length;
}

/// 一组样式相同（颜色、粗细、透明度）的连线一起画：线身共用一支画笔，一条边一次 `drawPath`
/// （引擎能按包围盒跳过看不见的边）；箭头并成一条路径只画一次。
void drawGraphLinks(
  Canvas canvas,
  Iterable<GraphLinkShape> shapes,
  Color color, {
  required double width,
  double opacity = 1,
}) {
  final resolved = color.withValues(alpha: opacity);
  final stroke = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..color = resolved
    ..strokeWidth = width;
  final arrows = Path();
  var any = false;
  for (final shape in shapes) {
    canvas.drawPath(shape.shaft, stroke);
    arrows.addPath(shape.arrow, Offset.zero);
    any = true;
  }
  if (!any) return;
  canvas.drawPath(
    arrows,
    Paint()
      ..color = resolved
      ..style = PaintingStyle.fill,
  );
}

/// 临时画一条（不缓存形状）：测试和一次性的场合用，地图上的连线走 [GraphLinkShapes]。
void drawGraphLink(
  Canvas canvas,
  EdgeCurve curve,
  Color color, {
  required double width,
  double opacity = 1,
  double progress = 1,
  double arrowSize = AppSizes.graphArrowSize,
}) {
  GraphLinkShape.of(
    curve,
    arrowSize: arrowSize,
  )?.draw(canvas, color, width: width, opacity: opacity, progress: progress);
}
