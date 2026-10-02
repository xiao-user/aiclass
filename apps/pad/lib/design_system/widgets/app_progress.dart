import 'dart:math' as math;

import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';

import '../app_colors.dart';
import '../app_tone.dart';
import '../tokens.dart';

/// 圆角进度条，值变化时平滑填充（[AppMotion.slow]）。
/// 用于复习进度、"已掌握 / 全部错题"的占比。
class AppProgressBar extends StatelessWidget {
  const AppProgressBar({
    super.key,
    required this.value,
    this.tone = AppTone.brand,
    this.semanticsLabel,
  });

  /// 0～1。
  final double value;
  final AppTone tone;
  final String? semanticsLabel;

  @override
  Widget build(BuildContext context) {
    final fill = context.tone(tone).accent;
    return FDeterminateProgress(
      value: value.clamp(0.0, 1.0),
      semanticsLabel: semanticsLabel,
      style: FDeterminateProgressStyleDelta.delta(
        fillDecoration: DecorationDelta.shapeDelta(color: fill),
      ),
    );
  }
}

/// 分段掌握度：每一段代表复习间隔的一个级别，走完最后一段就是"已掌握"。
/// 已掌握时整条变成功语气的绿色。
class MasteryMeter extends StatelessWidget {
  const MasteryMeter({
    super.key,
    required this.steps,
    required this.filled,
    this.mastered = false,
    this.semanticsLabel,
  });

  /// 总段数（复习间隔的级数）。
  final int steps;

  /// 已经走完的段数。
  final int filled;
  final bool mastered;
  final String? semanticsLabel;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colors;
    final done = mastered ? steps : filled.clamp(0, steps);
    final fill = context
        .tone(mastered ? AppTone.success : AppTone.brand)
        .accent;
    return Semantics(
      label: semanticsLabel,
      value: '$done/$steps',
      child: Row(
        children: [
          for (var i = 0; i < steps; i++) ...[
            if (i > 0) const SizedBox(width: AppSpacing.xs),
            Expanded(
              child: AnimatedContainer(
                duration: context.motion(AppMotion.fast),
                curve: AppMotion.standard,
                height: AppSizes.progressBarHeight,
                decoration: BoxDecoration(
                  color: i < done ? fill : scheme.surfaceContainerHigh,
                  borderRadius: AppRadii.pill,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// 转圈的加载指示：不知道要等多久时用。默认品牌蓝，[size] 取 [AppIconSizes]。
class AppSpinner extends StatelessWidget {
  const AppSpinner({
    super.key,
    this.size = AppIconSizes.m,
    this.color,
    this.semanticsLabel,
  });

  final double size;

  /// 为空用品牌蓝；放在实心色块（按钮）里时传该色块上的文字色。
  final Color? color;
  final String? semanticsLabel;

  @override
  Widget build(BuildContext context) {
    return FCircularProgress(
      semanticsLabel: semanticsLabel,
      style: FCircularProgressStyleDelta.delta(
        iconStyle: IconThemeDataDelta.value(
          IconThemeData(color: color ?? context.colors.primary, size: size),
        ),
      ),
    );
  }
}

/// 圆环进度（护眼休息的倒计时）：从顶部顺时针填充，圆环中间放 [child]。
/// 值变化时平滑过渡（[AppMotion.slow]）。
class AppProgressRing extends StatelessWidget {
  const AppProgressRing({
    super.key,
    required this.value,
    this.child,
    this.size = AppSizes.countdownRing,
    this.tone = AppTone.brand,
  });

  /// 0～1。
  final double value;
  final Widget? child;
  final double size;
  final AppTone tone;

  @override
  Widget build(BuildContext context) {
    final track = context.colors.surfaceContainerHigh;
    final fill = context.tone(tone).accent;
    return SizedBox.square(
      dimension: size,
      child: TweenAnimationBuilder<double>(
        tween: Tween(end: value.clamp(0.0, 1.0)),
        duration: context.motion(AppMotion.slow),
        curve: AppMotion.standard,
        builder: (context, animated, child) => CustomPaint(
          painter: _RingPainter(
            value: animated,
            track: track,
            fill: fill,
            strokeWidth: AppSpacing.s,
          ),
          child: child,
        ),
        child: Center(child: child),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  const _RingPainter({
    required this.value,
    required this.track,
    required this.fill,
    required this.strokeWidth,
  });

  final double value;
  final Color track;
  final Color fill;
  final double strokeWidth;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = (Offset.zero & size).deflate(strokeWidth / 2);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(rect, 0, 2 * math.pi, false, paint..color = track);
    if (value > 0) {
      canvas.drawArc(
        rect,
        -math.pi / 2,
        2 * math.pi * value,
        false,
        paint..color = fill,
      );
    }
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.value != value ||
      old.track != track ||
      old.fill != fill ||
      old.strokeWidth != strokeWidth;
}
