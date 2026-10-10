import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:math_expressions/math_expressions.dart';

import '../../../../design_system/design_system.dart';
import '../../domain/tutor_block.dart';

/// 函数图像（原生绘制）：坐标网格、坐标轴、曲线、标注点。
class FunctionPlotView extends StatelessWidget {
  const FunctionPlotView({super.key, required this.block});

  final FunctionPlotBlock block;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colors;
    final highlight = context.tone(AppTone.corrective).accent;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AspectRatio(
          aspectRatio: 16 / 10,
          child: DecoratedBox(
            decoration: ShapeDecoration(
              color: context.appColors.paper,
              // 纸张的边：画布本来就是一张纸，不是装饰描边
              shape: AppShapes.of(
                AppRadii.control,
                side: BorderSide(color: scheme.outlineVariant),
              ),
            ),
            child: ClipRSuperellipse(
              borderRadius: AppRadii.control,
              child: CustomPaint(
                painter: _PlotPainter(
                  block: block,
                  curveColors: [scheme.primary, highlight],
                  axisColor: scheme.onSurfaceVariant,
                  gridColor: context.appColors.paperLine,
                  pointColor: highlight,
                  pointRingColor: context.appColors.paper,
                  labelStyle: context.textStyles.labelMedium!.copyWith(
                    color: scheme.onSurface,
                  ),
                ),
              ),
            ),
          ),
        ),
        if (block.caption != null) ...[
          const SizedBox(height: AppSpacing.s),
          MathText(block.caption!, style: context.textStyles.bodyMedium),
        ],
      ],
    );
  }
}

class _PlotPainter extends CustomPainter {
  _PlotPainter({
    required this.block,
    required this.curveColors,
    required this.axisColor,
    required this.gridColor,
    required this.pointColor,
    required this.pointRingColor,
    required this.labelStyle,
  }) : _curves = [
         for (final s in block.series)
           _sample(s.expression, block.xMin, block.xMax),
       ];

  final FunctionPlotBlock block;
  final List<Color> curveColors;
  final Color axisColor;
  final Color gridColor;
  final Color pointColor;
  final Color pointRingColor;
  final TextStyle labelStyle;
  final List<List<Offset>> _curves;

  static const int _samples = 240;
  static final _parser = GrammarParser();

  static List<Offset> _sample(String expression, double xMin, double xMax) {
    final Expression parsed;
    try {
      parsed = _parser.parse(expression);
    } on Object {
      return const [];
    }
    final points = <Offset>[];
    for (var i = 0; i <= _samples; i++) {
      final x = xMin + (xMax - xMin) * i / _samples;
      final context = ContextModel()..bindVariableName('x', Number(x));
      final y = RealEvaluator(context).evaluate(parsed).toDouble();
      if (y.isFinite) points.add(Offset(x, y));
    }
    return points;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final allY = [
      for (final curve in _curves) ...curve.map((p) => p.dy),
      for (final p in block.points) p.y,
    ];
    var yMin = block.yMin ?? (allY.isEmpty ? -5 : allY.reduce(math.min));
    var yMax = block.yMax ?? (allY.isEmpty ? 5 : allY.reduce(math.max));
    if (block.yMin == null) yMin = math.min(yMin, 0) - 0.5;
    if (block.yMax == null) yMax = math.max(yMax, 0) + 0.5;
    final xMin = block.xMin;
    final xMax = block.xMax;
    if (yMax - yMin < 1e-6) yMax = yMin + 1;

    const pad = 24.0;
    final plot = Rect.fromLTRB(pad, pad, size.width - pad, size.height - pad);
    Offset map(double x, double y) => Offset(
      plot.left + (x - xMin) / (xMax - xMin) * plot.width,
      plot.bottom - (y - yMin) / (yMax - yMin) * plot.height,
    );

    // 网格：按范围选择 1 / 2 / 5 的整数步长
    double step(double range) => range <= 12 ? 1 : (range <= 24 ? 2 : 5);
    final grid = Paint()
      ..color = gridColor
      ..strokeWidth = 1;
    final xs = step(xMax - xMin);
    for (var x = (xMin / xs).ceil() * xs; x <= xMax; x += xs) {
      canvas.drawLine(map(x, yMin), map(x, yMax), grid);
    }
    final ys = step(yMax - yMin);
    for (var y = (yMin / ys).ceil() * ys; y <= yMax; y += ys) {
      canvas.drawLine(map(xMin, y), map(xMax, y), grid);
    }

    // 坐标轴
    final axis = Paint()
      ..color = axisColor
      ..strokeWidth = 1.6;
    if (yMin <= 0 && yMax >= 0) {
      canvas.drawLine(map(xMin, 0), map(xMax, 0), axis);
    }
    if (xMin <= 0 && xMax >= 0) {
      canvas.drawLine(map(0, yMin), map(0, yMax), axis);
    }
    _label(canvas, 'x', map(xMax, 0) + const Offset(-14, 4));
    _label(canvas, 'y', map(0, yMax) + const Offset(6, 0));
    _label(canvas, 'O', map(0, 0) + const Offset(-16, 2));

    // 曲线
    for (var i = 0; i < _curves.length; i++) {
      final curve = _curves[i];
      if (curve.length < 2) continue;
      final path = Path()
        ..moveTo(
          map(curve[0].dx, curve[0].dy).dx,
          map(curve[0].dx, curve[0].dy).dy,
        );
      for (final p in curve.skip(1)) {
        final o = map(p.dx, p.dy);
        path.lineTo(o.dx, o.dy);
      }
      canvas.save();
      canvas.clipRect(plot.inflate(2));
      canvas.drawPath(
        path,
        Paint()
          ..color = curveColors[i % curveColors.length]
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..strokeJoin = StrokeJoin.round,
      );
      canvas.restore();
    }

    // 标注点
    for (final point in block.points) {
      final o = map(point.x, point.y);
      canvas
        ..drawCircle(o, 6, Paint()..color = pointColor)
        ..drawCircle(
          o,
          6,
          Paint()
            ..color = pointRingColor
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2,
        );
      if (point.label != null) {
        _label(canvas, point.label!, o + const Offset(8, -26));
      }
    }
  }

  void _label(Canvas canvas, String text, Offset at) {
    TextPainter(
        text: TextSpan(text: text, style: labelStyle),
        textDirection: TextDirection.ltr,
      )
      ..layout()
      ..paint(canvas, at);
  }

  @override
  bool shouldRepaint(_PlotPainter old) =>
      old.block != block || old.curveColors.first != curveColors.first;
}
