import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../app_colors.dart';
import '../app_tone.dart';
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

/// 星图式光核。颜色表达学习状态，焦点只改变几何与亮度。
/// 交互与读屏由整个节点热区统一处理；数值只由 [progress] 弧表达。
class HubGraphOrb extends StatelessWidget {
  const HubGraphOrb({
    super.key,
    required this.child,
    this.tone = AppTone.neutral,
    this.hue,
    this.diameter = AppSizes.graphOrb,
    this.selected = false,
    this.highlighted = false,
    this.showProgress = false,
    this.progress,
  });

  final Widget child;
  final AppTone tone;
  final HubHue? hue;
  final double diameter;
  final bool selected, highlighted, showProgress;
  final double? progress;

  @override
  Widget build(BuildContext context) {
    final accent =
        hue?.fill ??
        (tone == AppTone.neutral
            ? HubPalette.onHubMuted
            : context.tone(tone).marker);
    return SizedBox.square(
      dimension: diameter + AppSizes.graphOrbHalo * 2,
      child: TweenAnimationBuilder<Color?>(
        tween: ColorTween(end: accent),
        duration: context.motion(AppMotion.slow),
        curve: AppMotion.standard,
        builder: (context, color, child) => TweenAnimationBuilder<double>(
          tween: Tween(end: selected ? 1 : (highlighted ? .45 : 0)),
          duration: context.motion(AppMotion.slow),
          curve: AppMotion.standard,
          builder: (context, focus, child) => CustomPaint(
            painter: _OrbPainter(
              accent: color!,
              focus: focus,
              showProgress: showProgress,
              progress: progress,
            ),
            child: child,
          ),
          child: child,
        ),
        child: Center(child: child),
      ),
    );
  }
}

class _OrbPainter extends CustomPainter {
  const _OrbPainter({
    required this.accent,
    required this.focus,
    required this.showProgress,
    required this.progress,
  });
  final Color accent;
  final double focus;
  final bool showProgress;
  final double? progress;

  Path _hex(Offset center, double radius) {
    final path = Path();
    for (var i = 0; i < 6; i++) {
      final angle = -math.pi / 2 + i * math.pi / 3;
      final point = center + Offset(math.cos(angle), math.sin(angle)) * radius;
      if (i == 0) {
        path.moveTo(point.dx, point.dy);
      } else {
        path.lineTo(point.dx, point.dy);
      }
    }
    return path..close();
  }

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final r = size.shortestSide / 2 - AppSizes.graphOrbHalo;
    final coreRadius = r * (.68 + focus * .12);
    final coreBounds = Rect.fromCircle(center: center, radius: coreRadius);
    // 有限渐变代替 blur，没有每帧循环或离屏模糊层。
    canvas.drawCircle(
      center,
      size.shortestSide / 2,
      Paint()
        ..shader = RadialGradient(
          colors: [
            accent.withValues(alpha: .32 + focus * .38),
            accent.withValues(alpha: .10 + focus * .15),
            accent.withValues(alpha: 0),
          ],
          stops: const [0, .5, 1],
        ).createShader(Offset.zero & size),
    );
    canvas.drawPath(
      _hex(center, coreRadius),
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-.25, -.35),
          radius: 1,
          colors: [
            Color.lerp(
              accent,
              HubPalette.onHub,
              focus * .3,
            )!.withValues(alpha: .55 + focus * .4),
            accent.withValues(alpha: .2 + focus * .35),
            HubPalette.backdropBottom.withValues(alpha: .8),
          ],
          stops: const [0, .6, 1],
        ).createShader(coreBounds),
    );
    canvas.drawPath(
      _hex(center, coreRadius),
      Paint()
        ..color = accent.withValues(alpha: .8 + focus * .2)
        ..style = PaintingStyle.stroke
        ..strokeWidth = AppSizes.borderThin + focus * AppSizes.borderThin,
    );
    canvas.drawPath(
      _hex(center, r),
      Paint()
        ..color = accent.withValues(alpha: .28 + focus * .52)
        ..style = PaintingStyle.stroke
        ..strokeWidth = AppSizes.borderThin,
    );
    if (focus > 0) {
      canvas.drawPath(
        _hex(center, r + AppSpacing.xs * focus),
        Paint()
          ..color = accent.withValues(alpha: focus * .4)
          ..style = PaintingStyle.stroke
          ..strokeWidth = AppSizes.borderThin,
      );
    }
    if (showProgress) {
      final ring = Rect.fromCircle(center: center, radius: r + AppSpacing.xs);
      canvas.drawCircle(
        center,
        ring.width / 2,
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
            ..color = accent
            ..style = PaintingStyle.stroke
            ..strokeCap = StrokeCap.round
            ..strokeWidth = AppSizes.borderStrong,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_OrbPainter old) =>
      accent != old.accent ||
      focus != old.focus ||
      showProgress != old.showProgress ||
      progress != old.progress;
}
