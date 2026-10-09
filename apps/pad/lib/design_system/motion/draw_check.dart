import 'package:flutter/widgets.dart';

import 'spring.dart';

/// 对勾：笔画从左到右描出来（240 ms）。"减少动态效果"时直接画好。
class DrawCheck extends StatelessWidget {
  const DrawCheck({super.key, required this.color, required this.size});

  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: context.reduceMotion
          ? Duration.zero
          : const Duration(milliseconds: 240),
      curve: const Cubic(0.2, 0, 0, 1),
      builder: (context, t, _) => CustomPaint(
        size: Size.square(size),
        painter: _CheckPainter(progress: t, color: color),
      ),
    );
  }
}

class _CheckPainter extends CustomPainter {
  _CheckPainter({required this.progress, required this.color});

  final double progress;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(size.width * 0.2, size.height * 0.55)
      ..lineTo(size.width * 0.43, size.height * 0.76)
      ..lineTo(size.width * 0.82, size.height * 0.28);
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = size.width * 0.13
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    for (final metric in path.computeMetrics()) {
      canvas.drawPath(metric.extractPath(0, metric.length * progress), paint);
    }
  }

  @override
  bool shouldRepaint(_CheckPainter old) =>
      old.progress != progress || old.color != color;
}
