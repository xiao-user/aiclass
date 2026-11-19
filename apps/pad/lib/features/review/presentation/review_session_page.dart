import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../design_system/design_system.dart';
import '../../../l10n/l10n.dart';
import '../../../shared/ink/ink_controller.dart';
import '../../../shared/ink/scratchpad_layer.dart';
import '../../../shared/widgets/problem_view.dart';
import '../../mistakes/mistakes.dart';
import '../../tutor/tutor.dart';
import '../domain/review_state.dart';
import 'review_providers.dart';
import 'review_session_controller.dart';

class ReviewSessionPage extends ConsumerStatefulWidget {
  const ReviewSessionPage({super.key});

  @override
  ConsumerState<ReviewSessionPage> createState() => _ReviewSessionPageState();
}

class _ReviewSessionPageState extends ConsumerState<ReviewSessionPage> {
  final _scratch = InkController();

  bool _scratchOpen = false;

  @override
  void dispose() {
    _scratch.dispose();
    super.dispose();
  }

  Future<void> _answer(ReviewOutcome outcome) async {
    await ref.read(reviewSessionProvider.notifier).answer(outcome);
    _scratch.clear();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final async = ref.watch(reviewSessionProvider);
    final s = async.value;

    return AppScaffold(
      title: Text(
        s == null || s.finished
            ? l10n.reviewTitle
            : l10n.reviewProgress(s.index + 1, s.queue.length),
      ),
      leading: AppIconButton(
        tooltip: l10n.commonClose,
        onPressed: () => context.pop(),
        icon: AppIcons.close,
      ),
      body: switch (s) {
        null =>
          async.hasError
              ? ErrorView(message: l10n.errorMessage(async.error!))
              : const LoadingView(),
        ReviewSessionState(finished: true) => _Finished(state: s),
        _ => _ItemView(
          entry: s.current!,
          revealed: s.revealed,
          explanationShown: s.explanationShown,
          onExplanationShown: () => ref
              .read(reviewSessionProvider.notifier)
              .recordExplanationHelp(s.current!.problem.id),
          scratch: _scratch,
          scratchOpen: _scratchOpen,
          onScratchOpenChanged: (open) => setState(() => _scratchOpen = open),
          onReveal: ref.read(reviewSessionProvider.notifier).reveal,
          onAnswer: _answer,
        ),
      },
    );
  }
}

class _ItemView extends StatelessWidget {
  const _ItemView({
    required this.entry,
    required this.revealed,
    required this.explanationShown,
    required this.onExplanationShown,
    required this.scratch,
    required this.scratchOpen,
    required this.onScratchOpenChanged,
    required this.onReveal,
    required this.onAnswer,
  });

  final MistakeEntry entry;
  final bool revealed;
  final bool explanationShown;
  final VoidCallback onExplanationShown;
  final InkController scratch;
  final bool scratchOpen;
  final ValueChanged<bool> onScratchOpenChanged;
  final VoidCallback onReveal;
  final ValueChanged<ReviewOutcome> onAnswer;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final wide = context.windowSize.atLeastExpanded;

    final problem = AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ProblemView(problem: entry.problem, showImage: true),
          const SizedBox(height: AppSpacing.m),
          ProblemExplainButton(
            key: ValueKey('explain:${entry.id}'),
            problem: entry.problem,
            onShown: onExplanationShown,
          ),
        ],
      ),
    );

    final actions = revealed
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _AnswerCard(entry: entry),
              if (entry.diagnosis case final diagnosis?
                  when diagnosis.trim().isNotEmpty) ...[
                const SizedBox(height: AppSpacing.m),
                _DiagnosisCard(diagnosis: diagnosis.trim()),
              ],
              MistakeDraftCard(sessionId: entry.sessionId),
              const SizedBox(height: AppSpacing.l),
              Text(
                l10n.reviewSelfAssess,
                style: context.textStyles.titleMedium,
              ),
              const SizedBox(height: AppSpacing.m),
              _OutcomeButtons(
                onAnswer: onAnswer,
                independentAllowed: !explanationShown,
              ),
            ],
          )
        : Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(l10n.reviewDoItFirst, style: context.textStyles.bodyLarge),
              const SizedBox(height: AppSpacing.l),
              AppButton.primary(
                onPressed: onReveal,
                icon: AppIcons.show,
                label: l10n.reviewReveal,
              ),
            ],
          );

    final margin = PageBody.paddingFor(context.windowSize);
    Widget layer(Widget child) => ScratchpadLayer(
      controller: scratch,
      open: scratchOpen,
      onOpenChanged: onScratchOpenChanged,
      margin: margin,
      child: child,
    );

    if (!wide) {
      return layer(
        ListView(
          padding: margin.copyWith(bottom: AppSizes.fabClearance),
          children: [
            problem,
            const SizedBox(height: AppSpacing.xl),
            actions,
          ],
        ),
      );
    }
    return PageBody(
      padding: EdgeInsets.zero,
      child: layer(
        Padding(
          padding: margin,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: SingleChildScrollView(
                  padding: EdgeInsets.only(
                    bottom: AppSizes.fabClearance - margin.bottom,
                  ),
                  child: problem,
                ),
              ),
              const SizedBox(width: AppSpacing.xl),
              SizedBox(
                width: 420,
                child: SingleChildScrollView(child: actions),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AnswerCard extends StatelessWidget {
  const _AnswerCard({required this.entry});

  final MistakeEntry entry;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AppCard(
      tone: AppTone.neutral,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l10n.mistakesAnswer, style: context.textStyles.titleSmall),
          const SizedBox(height: AppSpacing.xs),
          MathText(
            entry.finalAnswer ?? l10n.mistakesNoAnswerYet,
            style: context.textStyles.titleMedium,
          ),
          if (entry.methodPoints.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.m),
            Text(l10n.mistakesMethod, style: context.textStyles.titleSmall),
            for (final point in entry.methodPoints)
              Padding(
                padding: const EdgeInsets.only(top: AppSpacing.xs),
                child: MathText(
                  '• $point',
                  style: context.textStyles.bodyLarge,
                ),
              ),
          ],
        ],
      ),
    );
  }
}

class _DiagnosisCard extends StatelessWidget {
  const _DiagnosisCard({required this.diagnosis});

  final String diagnosis;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  l10n.mistakesDiagnosisLabel,
                  style: context.textStyles.titleSmall,
                ),
              ),
              const SizedBox(width: AppSpacing.s),
              AiBadge(label: l10n.aiGeneratedLabel),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          MathText(diagnosis, style: context.textStyles.bodyLarge),
        ],
      ),
    );
  }
}

class _OutcomeButtons extends StatelessWidget {
  const _OutcomeButtons({
    required this.onAnswer,
    this.independentAllowed = true,
  });

  final ValueChanged<ReviewOutcome> onAnswer;
  final bool independentAllowed;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    Widget button(ReviewOutcome outcome, AppTone tone, String label) {
      return Padding(
        padding: const EdgeInsets.only(bottom: AppSpacing.s),
        child: AppButton.tonal(
          tone: tone,
          onPressed: outcome == ReviewOutcome.independent && !independentAllowed
              ? null
              : () => onAnswer(outcome),
          icon: tone.icon,
          label: label,
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        button(
          ReviewOutcome.independent,
          AppTone.success,
          l10n.reviewOutcomeIndependent,
        ),
        button(
          ReviewOutcome.withHelp,
          AppTone.hint,
          l10n.reviewOutcomeWithHelp,
        ),
        button(
          ReviewOutcome.wrong,
          AppTone.corrective,
          l10n.reviewOutcomeWrong,
        ),
      ],
    );
  }
}

class _Finished extends ConsumerWidget {
  const _Finished({required this.state});

  final ReviewSessionState state;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    if (state.queue.isEmpty) {
      return EmptyView(
        icon: AppIcons.done,
        tone: AppTone.success,
        title: l10n.reviewAllDoneTitle,
        message: l10n.reviewAllDoneMessage,
        actionLabel: l10n.commonDone,
        onAction: () => context.pop(),
      );
    }

    final tomorrow = ref.watch(reviewForecastProvider).elementAtOrNull(1) ?? 0;
    final tiles = [
      StatTile(
        icon: AppIcons.trendingUp,
        value: '${state.promoted}',
        label: l10n.reviewFinishedPromoted,
      ),
      StatTile(
        icon: AppIcons.trophy,
        value: '${state.mastered}',
        label: l10n.reviewFinishedMastered,
        tone: AppTone.success,
        highlight: state.mastered > 0,
      ),
      StatTile(
        icon: AppIcons.calendar,
        value: '$tomorrow',
        label: l10n.reviewFinishedTomorrow,
      ),
    ];
    final wide = context.windowSize.atLeastMedium;
    return Center(
      child: SingleChildScrollView(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: AppSizes.contentNarrow),
          child: Padding(
            padding: AppInsets.cardRoomy,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Center(child: MilestoneBadge()),
                const SizedBox(height: AppSpacing.l),
                Text(
                  l10n.reviewFinishedTitle(state.queue.length),
                  style: context.textStyles.headlineSmall,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: AppSpacing.xl),
                if (wide)
                  Row(
                    children: [
                      for (var i = 0; i < tiles.length; i++) ...[
                        if (i > 0) const SizedBox(width: AppSpacing.m),
                        Expanded(child: tiles[i]),
                      ],
                    ],
                  )
                else
                  for (var i = 0; i < tiles.length; i++) ...[
                    if (i > 0) const SizedBox(height: AppSpacing.s),
                    tiles[i],
                  ],
                const SizedBox(height: AppSpacing.xl),
                AppButton.primary(
                  onPressed: () => context.pop(),
                  label: l10n.commonDone,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
