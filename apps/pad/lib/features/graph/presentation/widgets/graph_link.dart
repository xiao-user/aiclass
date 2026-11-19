import 'dart:ui' show PathMetric;

import 'package:flutter/painting.dart';

import '../../../../design_system/design_system.dart';
import '../../../learning/domain/graph_layout.dart';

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

class GraphLinkShape {
  GraphLinkShape._({
    required this._metric,
    required this.shaftLength,
    required this.shaft,
    required this.arrow,
    required this.bounds,
  });

  static GraphLinkShape? of(EdgeCurve curve) {
    const arrowSize = AppSizes.graphArrowSize;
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

  final double shaftLength;
  final Path shaft;
  final Path arrow;

  final Rect bounds;

  Path shaftTo(double progress) => progress >= 1
      ? shaft
      : _metric.extractPath(0, shaftLength * progress.clamp(0.0, 1.0));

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

  GraphLinkShape? operator [](GraphEdge edge) => _shapes[edge];

  int get length => _shapes.length;
}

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
