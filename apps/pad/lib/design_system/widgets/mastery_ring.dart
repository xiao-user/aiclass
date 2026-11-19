import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../app_colors.dart';
import '../app_tone.dart';
import '../motion/count_up.dart';
import '../motion/spring.dart';
import '../tokens.dart';

class MasteryRing extends StatelessWidget {
  const MasteryRing({
    super.key,
    required this.value,
    this.from,
    this.size = AppSizes.masteryRing,
    this.tone = AppTone.brand,
    this.emptyLabel = '—',
    this.showPercent = true,
    this.child,
    this.colors,
  });

  final double? value;
  final double? from;
  final double size;
  final AppTone tone;
  final String emptyLabel;

  final bool showPercent;
  final Widget? child;

  final MasteryRingColors? colors;

  @override
  Widget build(BuildContext context) {
    final v = value;
    final colors = this.colors;
    final toneColors = context.tone(tone);
    final track = colors?.track ?? context.colors.surfaceContainerHigh;
    final labelColor = colors?.label ?? context.colors.onSurface;
    final emptyColor = colors?.label ?? context.colors.onSurfaceVariant;
    final stroke = size * 0.14;
    final spring = AppSprings.bouncy;
    final start = from ?? 0;

    Widget center;
    if (child != null) {
      center = child!;
    } else if (v == null) {
      center = Text(
        emptyLabel,
        style: context.textStyles.titleMedium?.copyWith(color: emptyColor),
      );
    } else if (showPercent) {
      center = CountUp(
        value: v * 100,
        from: start * 100,
        format: (x) => '${x.round().clamp(0, 100)}%',
        style:
            (size >= AppSizes.masteryRing
                    ? context.textStyles.headlineSmall
                    : context.textStyles.labelLarge)
                ?.copyWith(color: labelColor),
      );
    } else {
      center = const SizedBox.shrink();
    }

    return Semantics(
      label: v == null ? emptyLabel : '${(v * 100).round()}%',
      excludeSemantics: true,
      child: SizedBox.square(
        dimension: size,
        child: Stack(
          alignment: Alignment.center,
          children: [
            TweenAnimationBuilder<double>(
              tween: Tween(begin: start, end: v ?? 0),
              duration: context.springDuration(spring),
              curve: spring.curve,
              builder: (context, t, _) => CustomPaint(
                size: Size.square(size),
                painter: _RingPainter(
                  progress: t,
                  track: track,
                  fill: colors?.fill ?? toneColors.accent,
                  stroke: stroke,
                ),
              ),
            ),
            center,
          ],
        ),
      ),
    );
  }
}

@immutable
class MasteryRingColors {
  const MasteryRingColors({
    required this.fill,
    required this.track,
    required this.label,
  });

  final Color fill;
  final Color track;
  final Color label;
}

class _RingPainter extends CustomPainter {
  _RingPainter({
    required this.progress,
    required this.track,
    required this.fill,
    required this.stroke,
  });

  final double progress;
  final Color track;
  final Color fill;
  final double stroke;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final arc = rect.deflate(stroke / 2);
    final base = Paint()
      ..color = track
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke;
    canvas.drawArc(arc, 0, math.pi * 2, false, base);
    if (progress <= 0) return;
    final paint = Paint()
      ..color = fill
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(
      arc,
      -math.pi / 2,
      math.pi * 2 * progress.clamp(0.0, 1.0),
      false,
      paint,
    );
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.progress != progress || old.fill != fill || old.track != track;
}
