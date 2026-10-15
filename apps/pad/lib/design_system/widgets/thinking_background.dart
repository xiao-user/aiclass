import 'package:flutter/widgets.dart';

import '../app_colors.dart';
import '../tokens.dart';

/// 识题等待的静态色雾：上方青蓝、左侧淡紫，底部回到冷白。
/// 自己不排帧，也不接收指针；书页的循环不会让这一层重新绘制。
class ThinkingBackground extends StatelessWidget {
  const ThinkingBackground({super.key});

  @override
  Widget build(BuildContext context) {
    final dark = context.colors.brightness == Brightness.dark;
    return IgnorePointer(
      child: ExcludeSemantics(
        child: RepaintBoundary(
          child: CustomPaint(
            painter: _ThinkingMistPainter(
              base: dark ? context.colors.surface : ThinkingPalette.white,
              strength: dark ? 0.11 : 1,
            ),
          ),
        ),
      ),
    );
  }
}

class _ThinkingMistPainter extends CustomPainter {
  const _ThinkingMistPainter({required this.base, required this.strength});

  final Color base;
  final double strength;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = base);
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    _wash(
      canvas,
      size,
      ThinkingPalette.mistLavender,
      center: const Offset(0.02, 0.43),
      extent: const Size(0.96, 0.46),
      alpha: 0.8,
    );
    _wash(
      canvas,
      size,
      ThinkingPalette.mistBlue,
      center: const Offset(0.45, 0.4),
      extent: const Size(0.75, 0.46),
      alpha: 0.9,
    );
    _wash(
      canvas,
      size,
      ThinkingPalette.mistCyan,
      center: const Offset(0.64, 0.14),
      extent: const Size(1.02, 0.48),
      alpha: 0.82,
    );
    canvas.restore();
  }

  void _wash(
    Canvas canvas,
    Size size,
    Color color, {
    required Offset center,
    required Size extent,
    required double alpha,
  }) {
    canvas.save();
    canvas.translate(size.width * center.dx, size.height * center.dy);
    canvas.scale(size.width * extent.width, size.height * extent.height);
    canvas.drawCircle(
      Offset.zero,
      1,
      Paint()
        ..shader = RadialGradient(
          colors: [
            color.withValues(alpha: alpha * strength),
            color.withValues(alpha: alpha * strength * 0.68),
            color.withValues(alpha: 0),
          ],
          stops: const [0, 0.42, 1],
        ).createShader(const Rect.fromLTRB(-1, -1, 1, 1)),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_ThinkingMistPainter old) =>
      old.base != base || old.strength != strength;
}
