import 'package:flutter/widgets.dart';

import '../app_colors.dart';
import '../tokens.dart';

/// 手写提问的静态色雾：顶部粉紫、左侧粉橙，向下淡入浅灰。
class HandwritingBackground extends StatelessWidget {
  const HandwritingBackground({super.key});

  @override
  Widget build(BuildContext context) {
    final dark = context.colors.brightness == Brightness.dark;
    return IgnorePointer(
      child: ExcludeSemantics(
        child: RepaintBoundary(
          child: CustomPaint(
            painter: _HandwritingBackgroundPainter(
              base: dark
                  ? HandwritingPalette.darkBase
                  : HandwritingPalette.base,
              dark: dark,
            ),
          ),
        ),
      ),
    );
  }
}

class _HandwritingBackgroundPainter extends CustomPainter {
  const _HandwritingBackgroundPainter({required this.base, required this.dark});

  final Color base;
  final bool dark;

  Color get pink =>
      dark ? HandwritingPalette.darkPink : HandwritingPalette.pink;
  Color get lavender =>
      dark ? HandwritingPalette.darkLavender : HandwritingPalette.lavender;
  Color get peach =>
      dark ? HandwritingPalette.darkPeach : HandwritingPalette.peach;

  @override
  void paint(Canvas canvas, Size size) {
    final bounds = Offset.zero & size;
    canvas.drawRect(bounds, Paint()..color = base);
    canvas.drawRect(
      bounds,
      Paint()
        ..shader = LinearGradient(colors: [pink, lavender])
            .createShader(bounds),
    );
    canvas.save();
    canvas.clipRect(bounds);
    canvas.translate(size.width * 0.04, size.height * 0.18);
    canvas.scale(size.width * 0.9, size.height * 0.26);
    canvas.drawCircle(
      Offset.zero,
      1,
      Paint()
        ..shader = RadialGradient(
          colors: [
            peach,
            peach.withValues(alpha: 0.65),
            peach.withValues(alpha: 0),
          ],
          stops: const [0, 0.4, 1],
        ).createShader(const Rect.fromLTRB(-1, -1, 1, 1)),
    );
    canvas.restore();
    canvas.drawRect(
      bounds,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [base.withValues(alpha: 0), base.withValues(alpha: 0), base],
          stops: const [0, 0.12, 0.38],
        ).createShader(bounds),
    );
  }

  @override
  bool shouldRepaint(_HandwritingBackgroundPainter oldDelegate) =>
      oldDelegate.base != base || oldDelegate.dark != dark;
}
