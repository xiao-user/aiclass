import 'package:flutter/widgets.dart';

import '../app_colors.dart';
import '../app_tone.dart';
import '../motion/spring.dart';
import '../tokens.dart';

/// 分段进度条里一段的状态。
enum SegmentState {
  /// 还没做。
  pending,

  /// 正在做的这一题。
  current,

  /// 独立答对。
  success,

  /// 带着帮助做对（提示、讲题带过）。
  helped,

  /// 答错（纠正红）。
  corrective,

  /// 跳过。
  skipped,
}

/// 一组练习的进度：每题一格，做完变色（答对绿、带帮助明黄、答错红）。
/// 格子填满时用弹簧从左到右填进去，略冲过头再落回。
class SegmentedProgress extends StatelessWidget {
  const SegmentedProgress({
    super.key,
    required this.segments,
    this.semanticsLabel,
    this.trackColor,
    this.currentColor,
    this.successColor,
  });

  final List<SegmentState> segments;
  final String? semanticsLabel;

  /// 深色工作区可指定白色未完成轨道；其他页面沿用主题容器色。
  final Color? trackColor;
  final Color? currentColor;
  final Color? successColor;

  @override
  Widget build(BuildContext context) {
    final done = segments
        .where((s) => s != SegmentState.pending && s != SegmentState.current)
        .length;
    return Semantics(
      label: semanticsLabel,
      value: '$done/${segments.length}',
      child: Row(
        children: [
          for (var i = 0; i < segments.length; i++) ...[
            if (i > 0) const SizedBox(width: AppSpacing.xs),
            Expanded(
              child: _Segment(
                state: segments[i],
                trackColor: trackColor,
                currentColor: currentColor,
                successColor: successColor,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _Segment extends StatelessWidget {
  const _Segment({
    required this.state,
    this.trackColor,
    this.currentColor,
    this.successColor,
  });

  final SegmentState state;
  final Color? trackColor;
  final Color? currentColor;
  final Color? successColor;

  @override
  Widget build(BuildContext context) {
    final track = trackColor ?? context.colors.surfaceContainerHigh;
    final spring = AppSprings.bouncy;
    final fill = switch (state) {
      SegmentState.success =>
        successColor ?? context.tone(AppTone.success).marker,
      SegmentState.helped => context.tone(AppTone.hint).marker,
      SegmentState.corrective => context.tone(AppTone.corrective).marker,
      SegmentState.skipped => context.colors.outline,
      SegmentState.current => context.tone(AppTone.brand).marker,
      SegmentState.pending => track,
    };
    final filled =
        state != SegmentState.pending && state != SegmentState.current;
    return SizedBox(
      height: AppSizes.progressBarHeight,
      child: ClipPath.shape(
        shape: AppShapes.pill,
        child: Stack(
          fit: StackFit.expand,
          children: [
            ColoredBox(
              color: state == SegmentState.current
                  ? currentColor ?? fill.withValues(alpha: 0.35)
                  : track,
            ),
            TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: filled ? 1 : 0),
              duration: context.springDuration(spring),
              curve: spring.curve,
              builder: (context, t, _) => FractionallySizedBox(
                alignment: Alignment.centerLeft,
                widthFactor: t.clamp(0.0, 1.0),
                child: ColoredBox(color: fill),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
