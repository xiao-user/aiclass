import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../app_colors.dart';
import '../app_tone.dart';
import '../motion/spring.dart';
import '../tokens.dart';

/// 与光核共用状态颜色，避免图例把「有把握」与「已掌握」显示成同色。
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

/// 参考图的实心圆角六边形徽章，状态色与选中柔光独立。
/// 交互与读屏由整个节点热区统一处理；数值只由 [progress] 弧表达。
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
  });

  final AppTone tone;
  final HubHue? hue;
  final double diameter;
  final bool selected, highlighted, showProgress;
  final double? progress;

  /// 稳定的缩放容器，便于核对弹簧过冲，布局热区始终不变。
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
  void _finishSweep() {
    _sweep.stop();
    _sweep.value = 1;
  }

  void _syncSweep() {
    final running =
        widget.selected &&
        !context.reduceMotion &&
        TickerMode.valuesOf(context).enabled;
    if (running) {
      if (!_sweep.isAnimating) _sweep.repeat();
    } else {
      _finishSweep();
    }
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
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final accent =
        (widget.hue == HubHue.blue || widget.hue == HubHue.indigo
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
                    colors: colors,
                    focus: focus,
                    sweep: _sweep.value,
                    showSweep: _sweep.isAnimating,
                    showProgress: widget.showProgress,
                    progress: widget.progress,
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

/// 蓝色使用参考取样；其他状态只换色相，材质与几何一致。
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

class _OrbPainter extends CustomPainter {
  const _OrbPainter({
    required this.colors,
    required this.focus,
    required this.sweep,
    required this.showSweep,
    required this.showProgress,
    required this.progress,
  });
  final _BadgeColors colors;
  final double focus, sweep;
  final bool showSweep;
  final bool showProgress;
  final double? progress;

  /// 顶点向相邻边退让后用二次曲线连接，六角不再是尖角或裁角。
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

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.shortestSide * .355;
    final bounds = Rect.fromCircle(center: center, radius: radius);
    final core = _hex(center, radius);
    // 外晕为有限径向渐变，无离屏合成层或循环动画。
    canvas.drawCircle(
      center,
      size.shortestSide / 2,
      Paint()
        ..shader = RadialGradient(
          colors: [
            colors.glow.withValues(alpha: .52 + focus * .16),
            colors.glow.withValues(alpha: .24 + focus * .10),
            colors.glow.withValues(alpha: 0),
          ],
          stops: const [0, .68, 1],
        ).createShader(Offset.zero & size),
    );
    canvas.drawPath(
      _hex(center, radius * 1.22),
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            colors.shell.withValues(alpha: .28),
            colors.shell.withValues(alpha: .42),
            colors.shell.withValues(alpha: .08),
          ],
          stops: const [0, .5, 1],
        ).createShader(bounds.inflate(radius * .22)),
    );
    canvas.drawPath(
      _hex(center, radius * 1.25),
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            HubPalette.graphBadgeRim.withValues(alpha: .28 + focus * .16),
            colors.bottom.withValues(alpha: .18 + focus * .12),
          ],
        ).createShader(bounds.inflate(radius * .25))
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = radius * .008,
    );
    canvas.drawPath(
      core,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [colors.fill, colors.bottom],
        ).createShader(bounds),
    );
    // 白色高光是独立的内发光，沿整圈轮廓向内扩散，不参与主体填充。
    // 先裁主体，再画模糊边缘；不需要 saveLayer，白光也不会溢到外壳。
    canvas.save();
    canvas.clipPath(core);
    final innerLight = LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [
        HubPalette.onHub.withValues(alpha: .85),
        HubPalette.onHub.withValues(alpha: .45),
        HubPalette.onHub.withValues(alpha: .12),
      ],
      stops: const [0, .48, 1],
    ).createShader(bounds);
    canvas.drawPath(
      core,
      Paint()
        ..shader = innerLight
        ..style = PaintingStyle.stroke
        ..strokeWidth = radius * .055
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, radius * .035),
    );
    canvas.drawPath(
      core,
      Paint()
        ..shader = innerLight
        ..style = PaintingStyle.stroke
        ..strokeWidth = radius * .012
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, radius * .004),
    );
    canvas.restore();
    if (showSweep) {
      final metric = core.computeMetrics().single;
      // 相位直接映射弧长，匀速跨起点衔接，不再缓入缓出或整圈淡入淡出。
      final head = sweep;
      for (var i = 0; i < 10; i++) {
        final start = (head - .20 + i * .02) % 1;
        final end = start + .02;
        final segment = metric.extractPath(
          start * metric.length,
          math.min(end, 1) * metric.length,
        );
        if (end > 1) {
          segment.addPath(
            metric.extractPath(0, (end - 1) * metric.length),
            Offset.zero,
          );
        }
        final light = HubPalette.graphBadgeStarTop.withValues(
          alpha: (i + 1) / 10,
        );
        canvas.drawPath(
          segment,
          Paint()
            ..color = light
            ..style = PaintingStyle.stroke
            ..strokeWidth = math.max(AppSizes.borderThin, radius * .04)
            ..maskFilter = MaskFilter.blur(BlurStyle.normal, radius * .025),
        );
        canvas.drawPath(
          segment,
          Paint()
            ..color = light
            ..style = PaintingStyle.stroke
            ..strokeCap = StrokeCap.round
            ..strokeWidth = math.max(AppSizes.borderThin, radius * .016),
        );
      }
    }
    final starRadius = radius * .38;
    canvas.drawPath(
      _star(center, starRadius),
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            HubPalette.graphBadgeStarTop,
            HubPalette.graphBadgeStarBottom,
          ],
        ).createShader(Rect.fromCircle(center: center, radius: starRadius)),
    );
    if (showProgress) {
      // 章级真实数值沿原位置表达，不把星形亮度当作成绩。
      final ringRadius =
          size.shortestSide / 2 - AppSizes.graphOrbHalo + AppSpacing.xs;
      final ring = Rect.fromCircle(center: center, radius: ringRadius);
      canvas.drawCircle(
        center,
        ringRadius,
        Paint()
          ..color = HubPalette.glassStrong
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
            ..color = colors.fill
            ..style = PaintingStyle.stroke
            ..strokeCap = StrokeCap.round
            ..strokeWidth = AppSizes.borderStrong,
        );
      }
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
      progress != old.progress;
}
