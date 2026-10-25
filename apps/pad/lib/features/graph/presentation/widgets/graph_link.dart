import 'package:flutter/painting.dart';

import '../../../learning/domain/graph_layout.dart';

/// 单层细曲线与方向箭头，保留原图谱的线条样式。
void drawGraphLink(
  Canvas canvas,
  EdgeCurve curve,
  Color color, {
  required double width,
  double opacity = 1,
  double progress = 1,
  double arrowSize = 7,
}) {
  final full = Path()
    ..moveTo(curve.start.dx, curve.start.dy)
    ..cubicTo(
      curve.control1.dx,
      curve.control1.dy,
      curve.control2.dx,
      curve.control2.dy,
      curve.end.dx,
      curve.end.dy,
    );
  var path = full;
  if (progress < 1) {
    path = Path();
    for (final metric in full.computeMetrics()) {
      path.addPath(
        metric.extractPath(0, metric.length * progress),
        Offset.zero,
      );
    }
  }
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
  final direction = curve.end - curve.control2;
  if (direction.distance == 0) return;
  final unit = direction / direction.distance;
  final normal = Offset(-unit.dy, unit.dx);
  final arrow = arrowSize;
  final base = curve.end - unit * arrow;
  canvas.drawPath(
    Path()
      ..moveTo(curve.end.dx, curve.end.dy)
      ..lineTo(
        base.dx + normal.dx * arrow * .55,
        base.dy + normal.dy * arrow * .55,
      )
      ..lineTo(
        base.dx - normal.dx * arrow * .55,
        base.dy - normal.dy * arrow * .55,
      )
      ..close(),
    Paint()..color = color.withValues(alpha: opacity),
  );
}
