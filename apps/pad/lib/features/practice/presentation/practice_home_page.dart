import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router/app_routes.dart';
import '../../../core/utils/clock.dart';
import '../../../design_system/design_system.dart';
import '../../../l10n/l10n.dart';
import '../../learning/learning.dart';
import '../../review/review.dart';
import '../data/practice_providers.dart';
import '../domain/practice_models.dart';
import 'practice_labels.dart';
import 'start_practice.dart';
import 'widgets/chapter_list.dart';
import 'widgets/resume_card.dart';
import 'widgets/set_card.dart';

enum PracticeTab { recommend, chapters, review }

/// 练习首页：为你推荐 / 按章节 / 错题复习。
class PracticeHomePage extends ConsumerStatefulWidget {
  const PracticeHomePage({super.key, this.initialTab = PracticeTab.recommend});

  final PracticeTab initialTab;

  @override
  ConsumerState<PracticeHomePage> createState() => _PracticeHomePageState();
}

class _PracticeHomePageState extends ConsumerState<PracticeHomePage> {
  late PracticeTab _tab = widget.initialTab;

  @override
  void didUpdateWidget(PracticeHomePage old) {
    super.didUpdateWidget(old);
    if (old.initialTab != widget.initialTab) _tab = widget.initialTab;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final due = ref.watch(todayReviewQueueProvider).length;

    return AppScaffold(
      title: Text(l10n.practiceTitle),
      body: Column(
        children: [
          PageBody(
            maxWidth: AppSizes.contentMedium,
            padding: PageBody.paddingFor(context.windowSize)
                .copyWith(top: AppSpacing.s, bottom: AppSpacing.s),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: AppSegmented<PracticeTab>(
                selected: _tab,
                onChanged: (tab) => setState(() => _tab = tab),
                segments: [
                  AppSegment(
                    value: PracticeTab.recommend,
                    label: l10n.practiceTabRecommend,
                  ),
                  AppSegment(
                    value: PracticeTab.chapters,
                    label: l10n.practiceTabChapters,
                  ),
                  AppSegment(
                    value: PracticeTab.review,
                    label: due > 0
                        ? '${l10n.practiceTabReview} $due'
                        : l10n.practiceTabReview,
                  ),
                ],
              ),
            ),
          ),
          Expanded(
            child: switch (_tab) {
              PracticeTab.recommend => const _RecommendTab(),
              PracticeTab.chapters => const ChapterList(),
              PracticeTab.review => const SingleChildScrollView(
                child: ReviewOverview(),
              ),
            },
          ),
        ],
      ),
    );
  }
}

class _RecommendTab extends ConsumerWidget {
  const _RecommendTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final recommendations = ref.watch(recommendationsProvider);
    final resumable = ref.watch(resumableSessionProvider).value;
    final snapshot = ref.watch(learningSnapshotProvider).value;
    final nameOf = ref.watch(kpNameProvider);
    final now = ref.watch(clockProvider).now();
    final controller = ref.read(recommendationsProvider.notifier);

    return recommendations.when(
      loading: () => const LoadingView(),
      error: (error, _) => ErrorView(
        message: l10n.errorMessage(error),
        retryLabel: l10n.commonRetry,
        onRetry: () => ref.invalidate(recommendationsProvider),
      ),
      data: (sets) {
        final main = sets
            .where(
              (s) =>
                  s.kind == PracticeSetKind.mixed ||
                  s.kind == PracticeSetKind.diagnostic,
            )
            .firstOrNull;
        final challenge = sets
            .where((s) => s.kind == PracticeSetKind.challenge)
            .firstOrNull;
        final dueCount = ref.watch(todayReviewQueueProvider).length;

        if (main == null && challenge == null && resumable == null) {
          return EmptyView(
            icon: AppIcons.practice,
            title: l10n.practiceEmptyTitle,
            message: l10n.practiceEmptyMessage,
          );
        }

        PracticeSetCard card(PracticeSetPlan plan, {bool primary = false}) {
          final focus = plan.focusKp;
          final diagnostic = plan.kind == PracticeSetKind.diagnostic;
          return PracticeSetCard(
            plan: plan,
            primary: primary,
            title: diagnostic
                ? l10n.practiceDiagnosticTitle(plan.size)
                : nameOf(focus),
            reasons: [
              for (final r in plan.reasons) l10n.planReasonText(r, nameOf),
            ],
            mastery: diagnostic ? null : snapshot?.masteryOf(focus),
            onStart: () => startPlan(context, ref, plan),
          );
        }

        final wide = context.windowSize.atLeastExpanded;
        final secondary = <Widget>[
          if (dueCount > 0)
            ReviewCard(
              count: dueCount,
              onStart: () => context.push(AppRoutes.reviewSession),
            ),
          if (challenge != null) card(challenge),
        ];
        final canReroll = controller.canReroll(now);

        // 有没做完的一组时，「继续」是这一屏的主按钮
        final children = <Widget>[
          if (resumable != null)
            ResumeCard(
              session: resumable,
              title: nameOf(resumable.plan.focusKp),
              onResume: () => resumeSession(context, ref, resumable),
              onDiscard: () async {
                await ref.read(practiceSessionRepositoryProvider).clear();
                ref.invalidate(resumableSessionProvider);
              },
            ),
          if (main != null) card(main, primary: resumable == null),
          if (secondary.isNotEmpty)
            wide && secondary.length > 1
                ? IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (var i = 0; i < secondary.length; i++) ...[
                          if (i > 0) const SizedBox(width: AppSpacing.l),
                          Expanded(child: secondary[i]),
                        ],
                      ],
                    ),
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (var i = 0; i < secondary.length; i++) ...[
                        if (i > 0) const SizedBox(height: AppSpacing.l),
                        secondary[i],
                      ],
                    ],
                  ),
          if (main != null)
            canReroll
                ? Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: AppButton.text(
                      icon: AppIcons.shuffle,
                      label: l10n.practiceReroll,
                      onPressed: controller.reroll,
                    ),
                  )
                : Text(
                    l10n.practiceRerollLimit,
                    style: context.textStyles.bodyMedium?.copyWith(
                      color: context.colors.onSurfaceVariant,
                    ),
                  ),
        ];

        return SingleChildScrollView(
          child: PageBody(
            maxWidth: AppSizes.contentMedium,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < children.length; i++) ...[
                  if (i > 0) const SizedBox(height: AppSpacing.l),
                  StaggerIn(index: i, child: children[i]),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}
