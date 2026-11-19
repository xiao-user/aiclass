import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../app_colors.dart';
import '../app_tone.dart';
import '../tokens.dart';
import 'spring.dart';

class ConfettiBurst extends StatefulWidget {
  const ConfettiBurst({
    super.key,
    this.count,
    this.seed = 7,
    this.origin = const Alignment(0, -0.2),
  });

  static const int dayCount = 30;
  static const int nightCount = 15;

  final int? count;
  final int seed;
  final Alignment origin;

  @override
  State<ConfettiBurst> createState() => _ConfettiBurstState();
}

class _ConfettiBurstState extends State<ConfettiBurst>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: AppMotion.confetti,
  );
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (!context.reduceMotion) _controller.forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (context.reduceMotion) return const SizedBox.shrink();
    final palette = [
      context.tone(AppTone.brand).accent,
      context.tone(AppTone.success).accent,
      context.tone(AppTone.hint).accent,
      context.tone(AppTone.summary).accent,
      context.tone(AppTone.corrective).accent,
    ];
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) => CustomPaint(
          painter: _ConfettiPainter(
            progress: _controller.value,
            palette: palette,
            particles: _particles(
              widget.count ??
                  (context.isDark
                      ? ConfettiBurst.nightCount
                      : ConfettiBurst.dayCount),
              widget.seed,
            ),
            origin: widget.origin,
          ),
          size: Size.infinite,
        ),
      ),
    );
  }

  static List<_Particle> _particles(int count, int seed) {
    final random = math.Random(seed);
    return [
      for (var i = 0; i < count; i++)
        _Particle(
          angle: -math.pi / 2 + (random.nextDouble() - 0.5) * math.pi * 2 / 3,
          speed: 420 + random.nextDouble() * 420,
          size: 6 + random.nextDouble() * 5,
          spin: (random.nextDouble() - 0.5) * 14,
          color: random.nextInt(5),
          round: random.nextBool(),
        ),
    ];
  }
}

class _Particle {
  const _Particle({
    required this.angle,
    required this.speed,
    required this.size,
    required this.spin,
    required this.color,
    required this.round,
  });

  final double angle;
  final double speed;
  final double size;
  final double spin;
  final int color;
  final bool round;
}

class _ConfettiPainter extends CustomPainter {
  _ConfettiPainter({
    required this.progress,
    required this.palette,
    required this.particles,
    required this.origin,
  });

  final double progress;
  final List<Color> palette;
  final List<_Particle> particles;
  final Alignment origin;

  static const _gravity = 1500.0;
  static const _seconds = 1.4;

  @override
  void paint(Canvas canvas, Size size) {
    if (progress <= 0 || progress >= 1) return;
    final t = progress * _seconds;
    final start = origin.alongSize(size);
    final opacity = progress < 0.75 ? 1.0 : (1 - progress) / 0.25;
    for (final p in particles) {
      final x = start.dx + math.cos(p.angle) * p.speed * t;
      final y =
          start.dy + math.sin(p.angle) * p.speed * t + 0.5 * _gravity * t * t;
      final paint = Paint()
        ..color = palette[p.color % palette.length].withValues(alpha: opacity);
      canvas
        ..save()
        ..translate(x, y)
        ..rotate(p.spin * t);
      if (p.round) {
        canvas.drawCircle(Offset.zero, p.size / 2, paint);
      } else {
        canvas.drawRect(
          Rect.fromCenter(
            center: Offset.zero,
            width: p.size,
            height: p.size * 0.55,
          ),
          paint,
        );
      }
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_ConfettiPainter old) => old.progress != progress;
}
