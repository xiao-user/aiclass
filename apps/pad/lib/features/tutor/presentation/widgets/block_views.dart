import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../design_system/design_system.dart';
import '../../../../l10n/l10n.dart';
import '../../../../shared/data/knowledge_catalog.dart';
import '../../../../shared/data/skill_catalog.dart';
import '../../../../shared/widgets/problem_view.dart';
import '../../domain/tutor_block.dart';
import 'function_plot_view.dart';
import 'interactive_block_view.dart';
import 'tutor_block_actions.dart';

class TutorBlockView extends StatelessWidget {
  const TutorBlockView({
    super.key,
    required this.block,
    this.streaming = false,
    this.reveal = false,
  });

  final TutorBlock block;
  final bool streaming;

  final bool reveal;

  @override
  Widget build(BuildContext context) {
    final body = context.textStyles.bodyLarge;
    return switch (block) {
      TextBlock(:final markdown) => MathText(
        markdown,
        style: body,
        streaming: streaming,
        reveal: reveal,
      ),
      MathBlock(:final latex) => Center(child: MathDisplay(latex)),
      final StepsBlock b => _StepsView(block: b),
      QuestionBlock(:final markdown) => AppCallout(
        tone: AppTone.brand,
        subtle: true,
        icon: AppIcons.help,
        child: MathText(
          markdown,
          style: context.textStyles.titleMedium?.copyWith(
            color: context.tone(AppTone.brand).onContainer,
          ),
          streaming: streaming,
          reveal: reveal,
        ),
      ),
      HintBlock(:final level, :final markdown) => AppCallout(
        tone: AppTone.hint,
        subtle: true,
        label: context.l10n.tutorHintLevel(level),
        child: MathText(
          markdown,
          style: body?.copyWith(color: context.tone(AppTone.hint).onContainer),
          streaming: streaming,
          reveal: reveal,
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
        subtle: true,
        icon: AppIcons.practice,
        label: context.l10n.tutorVariantTitle,
        child: ProblemView(problem: problem),
      ),
      final NextStepBlock b => _NextStepView(block: b),
      BeatBlock() => const SizedBox.shrink(),
      VerdictBlock() => const SizedBox.shrink(),
      UnsupportedBlock() => Text(
        context.l10n.tutorUnsupportedBlock,
        style: context.textStyles.bodyMedium?.copyWith(
          color: context.colors.onSurfaceVariant,
        ),
      ),
    };
  }

  Widget _feedback(BuildContext context, FeedbackTone tone, String markdown) {
    final appTone = switch (tone) {
      FeedbackTone.positive => AppTone.success,
      FeedbackTone.corrective => AppTone.corrective,
      FeedbackTone.neutral => AppTone.neutral,
    };
    return AppCallout(
      tone: appTone,
      subtle: true,
      child: MathText(
        markdown,
        style: context.textStyles.bodyLarge?.copyWith(
          color: context.tone(appTone).onContainer,
        ),
        streaming: streaming,
        reveal: reveal,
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
                StepNumber(number: i + 1),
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
      subtle: true,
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

class _NextStepView extends ConsumerWidget {
  const _NextStepView({required this.block});

  final NextStepBlock block;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final kp = block.knowledgePointId;
    final skill = block.skillId;
    final name = skill != null
        ? ref.watch(skillCatalogProvider).value?.nameOf(skill) ?? ''
        : kp != null
        ? ref.watch(knowledgeCatalogProvider).value?.nameOf(kp) ?? ''
        : '';
    final (icon, message, action) = switch (block.action) {
      NextStepAction.practiceKp => (
        AppIcons.practice,
        l10n.askNextPractice(name),
        l10n.askNextPracticeAction,
      ),
      NextStepAction.openMistakes => (
        AppIcons.mistakes,
        l10n.askNextMistakes(name),
        l10n.askNextMistakesAction,
      ),
      NextStepAction.startTutor => (
        AppIcons.ai,
        l10n.askNextTutor,
        l10n.askNextTutorAction,
      ),
      NextStepAction.capture => (
        AppIcons.camera,
        l10n.askNextCapture,
        l10n.askNextCaptureAction,
      ),
      NextStepAction.unknown => (null, null, null),
    };
    if (message == null) return const SizedBox.shrink();
    final actions = TutorBlockActions.maybeOf(context);
    return AppCallout(
      tone: AppTone.brand,
      subtle: true,
      icon: icon,
      label: l10n.askNextStepLabel,
      message: message,
      actionLabel: actions == null ? null : action,
      onAction: actions == null ? null : () => actions.onNextStep(block),
    );
  }
}
