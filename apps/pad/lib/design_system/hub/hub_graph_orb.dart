import 'dart:math' as math;
import 'dart:ui' show PathMetric;

import 'package:flutter/widgets.dart';

import '../app_colors.dart';
import '../app_tone.dart';
import '../motion/spring.dart';
import '../perf/perf_scope.dart';
import '../tokens.dart';

class HubGraphLegendItem extends StatelessWidget {
  const HubGraphLegendItem({
    super.key,
    required this.label,
    required this.icon,
    this.hue,
  });
  final String label;
  final IconData icon;
  final HubHue? hue;

  @override
  Widget build(BuildContext context) => Padding(
    padding: AppInsets.tag,
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          icon,
          size: AppIconSizes.xs,
          color: hue?.fill ?? HubPalette.onHubMuted,
        ),
        const SizedBox(width: AppSpacing.xs),
        Text(
          label,
          style: context.textStyles.labelMedium?.copyWith(
            color: HubPalette.onHub,
          ),
        ),
      ],
    ),
  );
}

class HubGraphOrb extends StatefulWidget {
  const HubGraphOrb({
    super.key,
    this.tone = AppTone.neutral,
    this.hue,
    this.diameter = AppSizes.graphOrb,
    this.selected = false,
    this.highlighted = false,
    this.showProgress = false,
    this.progress,
    this.opacity = 1,
  });

  final AppTone tone;
  final HubHue? hue;
  final double diameter;
  final bool selected, highlighted, showProgress;
  final double? progress;

  final double opacity;

  static const scaleKey = ValueKey('hub-graph-orb-scale');

  @override
  State<HubGraphOrb> createState() => _HubGraphOrbState();
}

class _HubGraphOrbState extends State<HubGraphOrb>
    with SingleTickerProviderStateMixin {
  late final AnimationController _sweep = AnimationController(
    vsync: this,
    duration: AppMotion.graphNodeSweep,
    value: 1,
  );
  final _art = _OrbArtCache();

  var _played = false;
  var _cycles = 1;

  void _finishSweep() {
    _sweep.stop();
    _sweep.value = 1;
  }

  void _syncSweep() {
    if (!widget.selected) {
      _played = false;
      _finishSweep();
      return;
    }
    final cycles = PerfScope.tierOf(context).sweepCycles;
    final playable =
        cycles > 0 &&
        !context.reduceMotion &&
        TickerMode.valuesOf(context).enabled;
    if (!playable) {
      _finishSweep();
      return;
    }
    if (_played) return;
    _played = true;
    _cycles = cycles;
    _sweep
      ..duration = AppMotion.graphNodeSweep * cycles
      ..forward(from: 0);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncSweep();
  }

  @override
  void didUpdateWidget(HubGraphOrb oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selected != widget.selected) {
      _syncSweep();
    }
  }

  @override
  void dispose() {
    _sweep.dispose();
    _art.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final accent =
        (widget.hue == HubHue.blue
            ? HubPalette.graphBadgeBlue
            : widget.hue?.fill) ??
        (widget.tone == AppTone.neutral
            ? HubPalette.graphBadgeNeutral
            : context.tone(widget.tone).marker);
    return RepaintBoundary(
      child: SizedBox.square(
        dimension: widget.diameter + AppSizes.graphOrbHalo * 2,
        child: TweenAnimationBuilder<double>(
          tween: Tween(
            end: widget.selected
                ? AppSizes.graphOrbSelectedScale
                : widget.highlighted
                ? AppSizes.graphOrbHighlightedScale
                : 1,
          ),
          duration: context.springDuration(
            widget.selected ? AppSprings.bouncy : AppSprings.snappy,
          ),
          curve:
              (widget.selected ? AppSprings.bouncy : AppSprings.snappy).curve,
          builder: (context, scale, child) => Transform.scale(
            key: HubGraphOrb.scaleKey,
            scale: scale,
            child: child,
          ),
          child: TweenAnimationBuilder<_BadgeColors>(
            tween: _BadgeTween(end: _BadgeColors.of(accent)),
            duration: context.motion(AppMotion.slow),
            curve: AppMotion.standard,
            builder: (context, colors, _) => TweenAnimationBuilder<double>(
              tween: Tween(
                end: widget.selected ? 1 : (widget.highlighted ? .45 : 0),
              ),
              duration: context.motion(AppMotion.slow),
              curve: AppMotion.standard,
              builder: (context, focus, _) => AnimatedBuilder(
                animation: _sweep,
                builder: (context, _) => CustomPaint(
                  painter: _OrbPainter(
                    art: _art,
                    colors: colors,
                    focus: focus,
                    sweep: (_sweep.value * _cycles) % 1,
                    showSweep: _sweep.isAnimating,
                    showProgress: widget.showProgress,
                    progress: widget.progress,
                    opacity: widget.opacity,
                  ),
                  child: const SizedBox.expand(),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _BadgeColors {
  const _BadgeColors(this.fill, this.bottom, this.shell, this.glow);

  factory _BadgeColors.of(Color accent) {
    if (accent == HubPalette.graphBadgeBlue) {
      return const _BadgeColors(
        HubPalette.graphBadgeBlue,
        HubPalette.graphBadgeBottom,
        HubPalette.graphBadgeShell,
        HubPalette.graphBadgeGlow,
      );
    }
    return _BadgeColors(
      accent,
      Color.lerp(accent, HubPalette.onHub, .36)!,
      Color.lerp(accent, HubPalette.backdropBottom, .42)!,
      accent,
    );
  }

  final Color fill, bottom, shell, glow;

  @override
  bool operator ==(Object other) =>
      other is _BadgeColors &&
      fill == other.fill &&
      bottom == other.bottom &&
      shell == other.shell &&
      glow == other.glow;

  @override
  int get hashCode => Object.hash(fill, bottom, shell, glow);
}

class _BadgeTween extends Tween<_BadgeColors> {
  _BadgeTween({required super.end});

  @override
  _BadgeColors lerp(double t) => _BadgeColors(
    Color.lerp(begin!.fill, end!.fill, t)!,
    Color.lerp(begin!.bottom, end!.bottom, t)!,
    Color.lerp(begin!.shell, end!.shell, t)!,
    Color.lerp(begin!.glow, end!.glow, t)!,
  );
}

Path _hex(Offset center, double radius) {
  const vertices = [
    Offset(0, -1),
    Offset(.855, -.5),
    Offset(.855, .5),
    Offset(0, 1),
    Offset(-.855, .5),
    Offset(-.855, -.5),
  ];
  final points = [for (final p in vertices) center + p * radius];
  final path = Path();
  for (var i = 0; i < points.length; i++) {
    final previous = points[(i + points.length - 1) % points.length];
    final vertex = points[i];
    final next = points[(i + 1) % points.length];
    final incoming = Offset.lerp(vertex, previous, .16)!;
    final outgoing = Offset.lerp(vertex, next, .16)!;
    if (i == 0) {
      path.moveTo(incoming.dx, incoming.dy);
    } else {
      path.lineTo(incoming.dx, incoming.dy);
    }
    path.quadraticBezierTo(vertex.dx, vertex.dy, outgoing.dx, outgoing.dy);
  }
  return path..close();
}

Path _star(Offset c, double r) => Path()
  ..moveTo(c.dx, c.dy - r)
  ..cubicTo(
    c.dx + r * .20,
    c.dy - r * .22,
    c.dx + r * .22,
    c.dy - r * .20,
    c.dx + r,
    c.dy,
  )
  ..cubicTo(
    c.dx + r * .22,
    c.dy + r * .20,
    c.dx + r * .20,
    c.dy + r * .22,
    c.dx,
    c.dy + r,
  )
  ..cubicTo(
    c.dx - r * .20,
    c.dy + r * .22,
    c.dx - r * .22,
    c.dy + r * .20,
    c.dx - r,
    c.dy,
  )
  ..cubicTo(
    c.dx - r * .22,
    c.dy - r * .20,
    c.dx - r * .20,
    c.dy - r * .22,
    c.dx,
    c.dy - r,
  )
  ..close();

const _innerLight = [(.13, .25), (.07, .35), (.025, .8)];

class _OrbArt {
  _OrbArt(this.size, this.colors, this.focus) {
    center = size.center(Offset.zero);
    radius = size.shortestSide * .355;
    final bounds = Rect.fromCircle(center: center, radius: radius);
    core = _hex(center, radius);
    shell = _hex(center, radius * 1.22);
    rim = _hex(center, radius * 1.25);
    star = _star(center, radius * .38);
    for (final (width, _) in _innerLight) {
      inner.add(_hex(center, radius - radius * width / 2));
    }

    final glowShader = RadialGradient(
      colors: [
        colors.glow.withValues(alpha: .52 + focus * .16),
        colors.glow.withValues(alpha: .24 + focus * .10),
        colors.glow.withValues(alpha: 0),
      ],
      stops: const [0, .68, 1],
    ).createShader(Offset.zero & size);
    final shellShader = LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [
        colors.shell.withValues(alpha: .28),
        colors.shell.withValues(alpha: .42),
        colors.shell.withValues(alpha: .08),
      ],
      stops: const [0, .5, 1],
    ).createShader(bounds.inflate(radius * .22));
    final rimShader = LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [
        HubPalette.graphBadgeRim.withValues(alpha: .28 + focus * .16),
        colors.bottom.withValues(alpha: .18 + focus * .12),
      ],
    ).createShader(bounds.inflate(radius * .25));
    final coreShader = LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [colors.fill, colors.bottom],
    ).createShader(bounds);
    final lightShader = LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [
        HubPalette.onHub.withValues(alpha: .85),
        HubPalette.onHub.withValues(alpha: .45),
        HubPalette.onHub.withValues(alpha: .12),
      ],
      stops: const [0, .48, 1],
    ).createShader(bounds);
    final starRadius = radius * .38;
    final starShader = const LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [HubPalette.graphBadgeStarTop, HubPalette.graphBadgeStarBottom],
    ).createShader(Rect.fromCircle(center: center, radius: starRadius));
    _shaders = [
      glowShader,
      shellShader,
      rimShader,
      coreShader,
      lightShader,
      starShader,
    ];

    glow = Paint()..shader = glowShader;
    shellFill = Paint()..shader = shellShader;
    rimStroke = Paint()
      ..shader = rimShader
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = radius * .008;
    coreFill = Paint()..shader = coreShader;
    for (final (width, _) in _innerLight) {
      light.add(
        Paint()
          ..shader = lightShader
          ..style = PaintingStyle.stroke
          ..strokeJoin = StrokeJoin.round
          ..strokeWidth = radius * width,
      );
    }
    starFill = Paint()..shader = starShader;
    sweepGlow = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(AppSizes.borderThin, radius * .08);
    sweepLine = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = math.max(AppSizes.borderThin, radius * .016);
  }

  final Size size;
  final _BadgeColors colors;
  final double focus;

  late final Offset center;
  late final double radius;
  late final Path core, shell, rim, star;
  final inner = <Path>[];
  late final Paint glow, shellFill, rimStroke, coreFill, starFill;
  final light = <Paint>[];
  late final Paint sweepGlow, sweepLine;
  late final List<Shader> _shaders;

  late final PathMetric metric = core.computeMetrics().single;

  bool matches(Size size, _BadgeColors colors, double focus) =>
      this.size == size && this.colors == colors && this.focus == focus;

  void applyOpacity(double opacity) {
    final all = AppPalette.black.withValues(alpha: opacity);
    glow.color = all;
    shellFill.color = all;
    rimStroke.color = all;
    coreFill.color = all;
    starFill.color = all;
    for (var i = 0; i < light.length; i++) {
      light[i].color = AppPalette.black.withValues(
        alpha: _innerLight[i].$2 * opacity,
      );
    }
  }

  void dispose() {
    for (final shader in _shaders) {
      shader.dispose();
    }
  }
}

class _OrbArtCache {
  _OrbArt? _art;

  _OrbArt of(Size size, _BadgeColors colors, double focus) {
    final art = _art;
    if (art != null && art.matches(size, colors, focus)) return art;
    art?.dispose();
    return _art = _OrbArt(size, colors, focus);
  }

  void dispose() {
    _art?.dispose();
    _art = null;
  }
}

class _OrbPainter extends CustomPainter {
  const _OrbPainter({
    required this.art,
    required this.colors,
    required this.focus,
    required this.sweep,
    required this.showSweep,
    required this.showProgress,
    required this.progress,
    required this.opacity,
  });
  final _OrbArtCache art;
  final _BadgeColors colors;
  final double focus, sweep, opacity;
  final bool showSweep;
  final bool showProgress;
  final double? progress;

  @override
  void paint(Canvas canvas, Size size) {
    final a = art.of(size, colors, focus)..applyOpacity(opacity);
    canvas.drawCircle(a.center, size.shortestSide / 2, a.glow);
    canvas.drawPath(a.shell, a.shellFill);
    canvas.drawPath(a.rim, a.rimStroke);
    canvas.drawPath(a.core, a.coreFill);
    for (var i = 0; i < a.inner.length; i++) {
      canvas.drawPath(a.inner[i], a.light[i]);
    }
    if (showSweep) _paintSweep(canvas, a);
    canvas.drawPath(a.star, a.starFill);
    if (showProgress) {
      final ringRadius =
          size.shortestSide / 2 - AppSizes.graphOrbHalo + AppSpacing.xs;
      final ring = Rect.fromCircle(center: a.center, radius: ringRadius);
      canvas.drawCircle(
        a.center,
        ringRadius,
        Paint()
          ..color = HubPalette.glassStrong.withValues(
            alpha: HubPalette.glassStrong.a * opacity,
          )
          ..style = PaintingStyle.stroke
          ..strokeWidth = AppSizes.borderStrong,
      );
      if (progress != null) {
        canvas.drawArc(
          ring,
          -math.pi / 2,
          math.pi * 2 * progress!.clamp(0, 1),
          false,
          Paint()
            ..color = colors.fill.withValues(alpha: colors.fill.a * opacity)
            ..style = PaintingStyle.stroke
            ..strokeCap = StrokeCap.round
            ..strokeWidth = AppSizes.borderStrong,
        );
      }
    }
  }

  void _paintSweep(Canvas canvas, _OrbArt a) {
    final metric = a.metric;
    final length = metric.length;
    for (var i = 0; i < 10; i++) {
      final start = (sweep - .20 + i * .02) % 1;
      final end = start + .02;
      final segment = metric.extractPath(
        start * length,
        math.min(end, 1) * length,
      );
      if (end > 1) {
        segment.addPath(metric.extractPath(0, (end - 1) * length), Offset.zero);
      }
      final strength = (i + 1) / 10 * opacity;
      a.sweepGlow.color = HubPalette.graphBadgeStarTop.withValues(
        alpha: strength * .4,
      );
      canvas.drawPath(segment, a.sweepGlow);
      a.sweepLine.color = HubPalette.graphBadgeStarTop.withValues(
        alpha: strength,
      );
      canvas.drawPath(segment, a.sweepLine);
    }
  }

  @override
  bool shouldRepaint(_OrbPainter old) =>
      colors.fill != old.colors.fill ||
      colors.bottom != old.colors.bottom ||
      colors.shell != old.colors.shell ||
      colors.glow != old.colors.glow ||
      focus != old.focus ||
      sweep != old.sweep ||
      showSweep != old.showSweep ||
      showProgress != old.showProgress ||
      progress != old.progress ||
      opacity != old.opacity;
}
