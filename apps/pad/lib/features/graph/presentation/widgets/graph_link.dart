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

void drawGraphLink(
  Canvas canvas,
  EdgeCurve curve,
  Color color, {
  required double width,
  double opacity = 1,
  double progress = 1,
  double arrowSize = AppSizes.graphArrowSize,
}) {
  final full = graphLinkPath(curve);
  final metric = full.computeMetrics().firstOrNull;
  if (metric == null || metric.length == 0) return;
  final shaftLength = (metric.length - arrowSize - AppSizes.graphArrowGap)
      .clamp(0.0, metric.length);
  final path = metric.extractPath(0, shaftLength * progress.clamp(0.0, 1.0));
  final paint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round;
  canvas.drawPath(
    path,
    paint
      ..color = color.withValues(alpha: opacity)
      ..strokeWidth = width,
  );
  if (progress < 1) return;
  final tangent = metric.getTangentForOffset(metric.length);
  if (tangent == null) return;
  final unit = tangent.vector;
  final normal = Offset(-unit.dy, unit.dx);
  final arrow = arrowSize;
  final base = curve.end - unit * arrow;
  canvas.drawPath(
    Path()
      ..moveTo(
        base.dx + normal.dx * arrow * .42,
        base.dy + normal.dy * arrow * .42,
      )
      ..lineTo(curve.end.dx, curve.end.dy)
      ..lineTo(
        base.dx - normal.dx * arrow * .42,
        base.dy - normal.dy * arrow * .42,
      )
      ..close(),
    Paint()
      ..color = color.withValues(alpha: opacity)
      ..style = PaintingStyle.fill,
  );
}
