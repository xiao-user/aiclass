import 'package:flutter/material.dart';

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
    final target = value.clamp(0.0, 1.0);
    return Semantics(
      label: semanticsLabel,
      value: '${(target * 100).round()}%',
      child: ClipRRect(
        borderRadius: AppRadii.pill,
        child: SizedBox(
          height: AppSizes.progressBarHeight,
          child: ColoredBox(
            color: context.colors.surfaceContainerHigh,
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: target),
              duration: context.motion(AppMotion.slow),
              curve: AppMotion.standard,
              builder: (context, factor, _) => Align(
                alignment: AlignmentDirectional.centerStart,
                child: FractionallySizedBox(
                  widthFactor: factor,
                  heightFactor: 1,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: fill,
                      borderRadius: AppRadii.pill,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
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
