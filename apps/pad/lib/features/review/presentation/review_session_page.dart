import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../design_system/design_system.dart';
import '../../../l10n/l10n.dart';
import '../../../shared/ink/ink_controller.dart';
import '../../../shared/ink/scratchpad_card.dart';
import '../../../shared/widgets/problem_view.dart';
import '../../mistakes/mistakes.dart';
import '../domain/review_state.dart';
import 'review_providers.dart';
import 'review_session_controller.dart';

/// 复习进行中（全屏）：题目（答案遮住）→ 我做好了 → 答案与方法 → 自评。
class ReviewSessionPage extends ConsumerStatefulWidget {
  const ReviewSessionPage({super.key});

  @override
  ConsumerState<ReviewSessionPage> createState() => _ReviewSessionPageState();
}

class _ReviewSessionPageState extends ConsumerState<ReviewSessionPage> {
  final _scratch = InkController();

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

    return Scaffold(
      appBar: AppBar(
        leading: AppIconButton(
          tooltip: l10n.commonClose,
          onPressed: () => context.pop(),
          icon: Icons.close_rounded,
        ),
        title: Text(
          s == null || s.finished
              ? l10n.reviewTitle
              : l10n.reviewProgress(s.index + 1, s.queue.length),
        ),
        // 每答完一题，进度条平滑向前填充一段
        bottom: s == null || s.queue.isEmpty
            ? null
            : PreferredSize(
                preferredSize: const Size.fromHeight(
                  AppSizes.progressBarHeight + AppSpacing.m,
                ),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.l,
                    0,
                    AppSpacing.l,
                    AppSpacing.m,
                  ),
                  child: AppProgressBar(value: s.index / s.queue.length),
                ),
              ),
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
          scratch: _scratch,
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
    required this.scratch,
    required this.onReveal,
    required this.onAnswer,
  });

  final MistakeEntry entry;
  final bool revealed;
  final InkController scratch;
  final VoidCallback onReveal;
  final ValueChanged<ReviewOutcome> onAnswer;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final wide = context.windowSize.atLeastExpanded;

    final problem = AppCard(
      child: ProblemView(problem: entry.problem, showImage: true),
    );

    final actions = revealed
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _AnswerCard(entry: entry),
              const SizedBox(height: AppSpacing.l),
              Text(
                l10n.reviewSelfAssess,
                style: context.textStyles.titleMedium,
              ),
              const SizedBox(height: AppSpacing.m),
              _OutcomeButtons(onAnswer: onAnswer),
            ],
          )
        : Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(l10n.reviewDoItFirst, style: context.textStyles.bodyLarge),
              const SizedBox(height: AppSpacing.l),
              AppButton.primary(
                onPressed: onReveal,
                icon: Icons.visibility_outlined,
                label: l10n.reviewReveal,
              ),
            ],
          );

    if (!wide) {
      return ListView(
        padding: PageBody.paddingFor(context.windowSize),
        children: [
          problem,
          const SizedBox(height: AppSpacing.xl),
          actions,
        ],
      );
    }
    return PageBody(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Flexible(child: SingleChildScrollView(child: problem)),
                const SizedBox(height: AppSpacing.m),
                Expanded(child: ScratchpadCard(controller: scratch)),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.xl),
          SizedBox(width: 420, child: SingleChildScrollView(child: actions)),
        ],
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

class _OutcomeButtons extends StatelessWidget {
  const _OutcomeButtons({required this.onAnswer});

  final ValueChanged<ReviewOutcome> onAnswer;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    // 自评三选一：语义色 + 图标 + 文字，"做错了"是珊瑚橙的纠正色而不是红色
    Widget button(ReviewOutcome outcome, AppTone tone, String label) {
      return Padding(
        padding: const EdgeInsets.only(bottom: AppSpacing.s),
        child: AppButton.tonal(
          tone: tone,
          onPressed: () => onAnswer(outcome),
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
    // 今天本来就没有要复习的题
    if (state.queue.isEmpty) {
      return EmptyView(
        icon: Icons.task_alt_rounded,
        tone: AppTone.success,
        title: l10n.reviewAllDoneTitle,
        message: l10n.reviewAllDoneMessage,
        actionLabel: l10n.commonDone,
        onAction: () => context.pop(),
      );
    }

    // 里程碑：一轮复习完成。三个数字都来自这一轮的真实结果
    final tomorrow = ref.watch(reviewForecastProvider).elementAtOrNull(1) ?? 0;
    final tiles = [
      StatTile(
        icon: Icons.trending_up_rounded,
        value: '${state.promoted}',
        label: l10n.reviewFinishedPromoted,
      ),
      StatTile(
        icon: Icons.emoji_events_outlined,
        value: '${state.mastered}',
        label: l10n.reviewFinishedMastered,
        tone: AppTone.success,
        highlight: state.mastered > 0,
      ),
      StatTile(
        icon: Icons.event_outlined,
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
