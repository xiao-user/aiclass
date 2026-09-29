import 'package:flutter/material.dart';

import '../../../../design_system/design_system.dart';
import '../../../../l10n/l10n.dart';
import '../../../../shared/widgets/problem_view.dart';
import '../../domain/tutor_block.dart';
import 'function_plot_view.dart';
import 'interactive_block_view.dart';

/// 按类型渲染 AI 回复的内容块。新增块类型时：协议文档 → [TutorBlock] → 这里加一个分支。
class TutorBlockView extends StatelessWidget {
  const TutorBlockView({
    super.key,
    required this.block,
    this.streaming = false,
  });

  final TutorBlock block;
  final bool streaming;

  @override
  Widget build(BuildContext context) {
    final body = context.textStyles.bodyLarge;
    return switch (block) {
      TextBlock(:final markdown) => MathText(
        markdown,
        style: body,
        streaming: streaming,
      ),
      MathBlock(:final latex) => Center(child: MathDisplay(latex)),
      final StepsBlock b => _StepsView(block: b),
      QuestionBlock(:final markdown) => AppCallout(
        tone: AppTone.brand,
        icon: Icons.help_outline_rounded,
        child: MathText(
          markdown,
          style: context.textStyles.titleMedium?.copyWith(
            color: context.tone(AppTone.brand).onContainer,
          ),
          streaming: streaming,
        ),
      ),
      HintBlock(:final level, :final markdown) => AppCallout(
        tone: AppTone.hint,
        label: context.l10n.tutorHintLevel(level),
        child: MathText(
          markdown,
          style: body?.copyWith(color: context.tone(AppTone.hint).onContainer),
          streaming: streaming,
        ),
      ),
      FeedbackBlock(:final tone, :final markdown) => _feedback(
        context,
        tone,
        markdown,
      ),
      final FunctionPlotBlock b => FunctionPlotView(block: b),
      final InteractiveBlock b => InteractiveBlockView(block: b),
      final SummaryBlock b => _SummaryView(block: b),
      VariantBlock(:final problem) => AppCallout(
        tone: AppTone.brand,
        icon: Icons.fitness_center_rounded,
        label: context.l10n.tutorVariantTitle,
        child: ProblemView(problem: problem),
      ),
      UnsupportedBlock() => Text(
        context.l10n.tutorUnsupportedBlock,
        style: context.textStyles.bodyMedium?.copyWith(
          color: context.colors.onSurfaceVariant,
        ),
      ),
    };
  }

  /// 对错反馈：颜色 + 图标 + 文字。答错是珊瑚橙的"还差一点"，不是红色。
  Widget _feedback(BuildContext context, FeedbackTone tone, String markdown) {
    final appTone = switch (tone) {
      FeedbackTone.positive => AppTone.success,
      FeedbackTone.corrective => AppTone.corrective,
      FeedbackTone.neutral => AppTone.neutral,
    };
    return AppCallout(
      tone: appTone,
      child: MathText(
        markdown,
        style: context.textStyles.bodyLarge?.copyWith(
          color: context.tone(appTone).onContainer,
        ),
        streaming: streaming,
      ),
    );
  }
}

class _StepsView extends StatelessWidget {
  const _StepsView({required this.block});

  final StepsBlock block;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (block.title != null)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.s),
            child: Text(block.title!, style: context.textStyles.titleSmall),
          ),
        for (var i = 0; i < block.items.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.s),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CircleAvatar(
                  radius: AppSizes.stepBadge / 2,
                  backgroundColor: context.colors.primaryContainer,
                  child: Text(
                    '${i + 1}',
                    style: context.textStyles.labelMedium?.copyWith(
                      color: context.colors.onPrimaryContainer,
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.s),
                Expanded(
                  child: MathText(
                    block.items[i],
                    style: context.textStyles.bodyLarge,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _SummaryView extends StatelessWidget {
  const _SummaryView({required this.block});

  final SummaryBlock block;

  @override
  Widget build(BuildContext context) {
    final foreground = context.tone(AppTone.summary).onContainer;
    return AppCard(
      tone: AppTone.summary,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(AppTone.summary.icon),
              const SizedBox(width: AppSpacing.s),
              Expanded(
                child: Text(
                  block.title,
                  style: context.textStyles.titleMedium?.copyWith(
                    color: foreground,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.s),
          for (final point in block.points)
            Padding(
              padding: const EdgeInsets.only(top: AppSpacing.xs),
              child: MathText(
                '• $point',
                style: context.textStyles.bodyLarge?.copyWith(
                  color: foreground,
                ),
              ),
            ),
        ],
      ),
    );
  }
}
