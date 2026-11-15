import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router/app_routes.dart';
import '../../../core/analytics/analytics.dart';
import '../../../core/utils/clock.dart';
import '../../../design_system/design_system.dart';
import '../../../l10n/l10n.dart';
import '../../../shared/data/knowledge_catalog.dart';
import '../../../shared/data/profile_repository.dart';
import '../../../shared/data/settings_providers.dart';
import '../../../shared/demo/demo_content.dart';
import '../../../shared/domain/enums.dart';
import '../../learning/learning.dart';
import '../../review/review.dart';
import '../../tutor/tutor.dart';
import '../data/practice_providers.dart';
import '../domain/practice_models.dart';
import 'next_step.dart';
import 'widgets/chapter_blocks.dart';
import 'widgets/hub_blocks.dart';

enum PracticeTab { recommend, chapters, review }

/// 练习（枢纽页）：顶上三个页签「为你推荐 / 按章节 / 错题复习」，每个页签是一屏装得下的功能块。
/// 点块进入做题、章节、复习（功能区）。设计见 docs/product/06-hub-style.md 第 4.2 节。
class PracticeHomePage extends ConsumerStatefulWidget {
  const PracticeHomePage({super.key, this.initialTab = PracticeTab.recommend});

  final PracticeTab initialTab;

  @override
  ConsumerState<PracticeHomePage> createState() => _PracticeHomePageState();
}

class _PracticeHomePageState extends ConsumerState<PracticeHomePage> {
  late PracticeTab _tab = widget.initialTab;

  /// 「按章节」里选的年级；没选过就是自己的年级。放在页面里：切页签再回来还在，顶带里的胶囊也读它。
  /// 当前科目没有这个年级时用最近的一个（[nearestGrade]），选的值不丢，切回来还是它。
  Grade? _grade;

  @override
  void didUpdateWidget(PracticeHomePage old) {
    super.didUpdateWidget(old);
    if (old.initialTab != widget.initialTab) _tab = widget.initialTab;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final due = ref.watch(todayReviewQueueProvider).length;
    final subject = ref.watch(practiceSubjectProvider);
    final grades =
        ref.watch(knowledgeCatalogProvider).value?.gradesOf(subject) ??
        Grade.values;
    final grade = nearestGrade(
      grades,
      _grade ??
          ref.watch(currentProfileProvider.select((p) => p?.grade)) ??
          Grade.grade7,
    );
    // 年级胶囊和「按教材目录」：expanded 及以上放进顶带（竖向让给块）；窄一些的窗口里顶带要给三个页签留宽，
    // 它们在舞台上面单独一行。科目胶囊每个页签都在（推荐、章节、复习都跟着科目）
    final pillsInBar = context.windowSize.atLeastExpanded;

    return Column(
      children: [
        HubTopBar(
          trailing: [
            const SubjectSelect(),
            if (_tab == PracticeTab.chapters && pillsInBar) ...[
              if (grades.length > 1)
                ChapterGradePills(
                  grades: grades,
                  grade: grade,
                  onChanged: (g) => setState(() => _grade = g),
                ),
              if (subject == Subject.math) const TextbookPill(),
            ],
          ],
          tabs: HubTabs<PracticeTab>(
            selected: _tab,
            onChanged: (tab) => setState(() => _tab = tab),
            tabs: [
              HubTab(
                value: PracticeTab.recommend,
                label: l10n.practiceTabRecommend,
              ),
              HubTab(
                value: PracticeTab.chapters,
                label: l10n.practiceTabChapters,
              ),
              HubTab(
                value: PracticeTab.review,
                label: due > 0
                    ? '${l10n.practiceTabReview} $due'
                    : l10n.practiceTabReview,
              ),
            ],
          ),
        ),
        Expanded(
          child: switch (_tab) {
            PracticeTab.recommend => _RecommendStage(
              onOpenChapters: () => setState(() => _tab = PracticeTab.chapters),
            ),
            PracticeTab.chapters => ChapterBlocks(
              grades: grades,
              grade: grade,
              onGradeChanged: (g) => setState(() => _grade = g),
              showGradePills: !pillsInBar,
            ),
            PracticeTab.review => const ReviewHub(),
          },
        ),
      ],
    );
  }
}

class _RecommendStage extends ConsumerWidget {
  const _RecommendStage({required this.onOpenChapters});

  final VoidCallback onOpenChapters;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final recommendations = ref.watch(recommendationsProvider);
    final controller = ref.read(recommendationsProvider.notifier);

    final showTry = !ref.watch(preferencesProvider.select((p) => p.demoTried));
    final questionCards = [
      for (final (label, icon, hue, route, action) in [
        (
          l10n.homeHandwrite,
          AppIcons.handwrite,
          HubHue.mint,
          AppRoutes.handwrite,
          'handwrite',
        ),
        (l10n.askHomePill, AppIcons.help, HubHue.blue, AppRoutes.ask, 'ask'),
      ])
        HubBlock(
          hue: hue,
          icon: icon,
          title: label,
          onTap: () {
            ref.read(analyticsProvider).track('practice_action', {
              'action': action,
            });
            context.push(route);
          },
        ),
      if (showTry)
        HubBlock(
          hue: HubHue.purple,
          icon: AppIcons.ai,
          title: l10n.homeTryTitle,
          onTap: () => _startDemo(context, ref),
        ),
    ];

    Widget stage({Widget? hero, List<Widget> blocks = const []}) {
      final cards = [...blocks, ...questionCards];
      if (cards.length > HubMosaic.maxBlocks) {
        return HubGrid(children: [?hero, ...cards]);
      }
      return HubMosaic(
        arrangement: HubMosaicArrangement.centered,
        hero: hero,
        blocks: cards,
        minBlockHeight: AppSizes.hubCellMinHeight,
      );
    }

    return recommendations.when(
      loading: () => stage(blocks: [const LoadingView()]),
      error: (error, _) => stage(
        blocks: [
          ErrorView(
            message: l10n.errorMessage(error),
            retryLabel: l10n.commonRetry,
            onRetry: () => ref.invalidate(recommendationsProvider),
          ),
        ],
      ),
      data: (sets) {
        final step = ref.watch(nextStepProvider);
        // 今天约定的组数做满了：不再推新的一组（错题复习仍然在）
        final reached = ref.watch(practiceQuotaProvider).reached;
        // 主推块：上次的误解优先，其次是混合的一组或摸底
        final main = reached
            ? null
            : sets
                      .where(
                        (s) =>
                            s.reasons.firstOrNull?.code == ReasonCode.diagnosis,
                      )
                      .firstOrNull ??
                  sets
                      .where(
                        (s) =>
                            s.kind == PracticeSetKind.mixed ||
                            s.kind == PracticeSetKind.diagnostic,
                      )
                      .firstOrNull;
        final challenge = reached
            ? null
            : sets
                  .where((s) => s.kind == PracticeSetKind.challenge)
                  .firstOrNull;
        final dueCount = ref.watch(todayReviewQueueProvider).length;
        final now = ref.watch(clockProvider).now();

        // "换一组"放在主推块的行动胶囊旁边（只有主推的是推荐的一组时）
        Widget? extra;
        if (step is PlanStep) {
          extra = controller.canReroll(now)
              ? HubPill(
                  icon: AppIcons.shuffle,
                  label: l10n.practiceReroll,
                  onTap: controller.reroll,
                )
              : HubPill(action: true, label: l10n.practiceRerollLimit);
        }

        return stage(
          hero: step == null ? null : NextStepBlock(step: step, extra: extra),
          blocks: [
            // 有没做完的一组时，"为你精选"退到小块里
            if (step is ResumeStep && main != null)
              PlanBlock(plan: main, hue: HubHue.blue),
            if (challenge != null)
              PlanBlock(plan: challenge, hue: HubHue.purple),
            if (dueCount > 0)
              ReviewBlock(
                count: dueCount,
                onStart: () => context.push(AppRoutes.reviewSession),
              ),
            ChaptersBlock(onOpen: onOpenChapters),
            if (step == null && challenge == null)
              HubBlock(
                hue: HubHue.blue,
                icon: AppIcons.practice,
                title: l10n.practiceEmptyTitle,
                subtitle: l10n.practiceEmptyMessage,
                subtitleMaxLines: 4,
              ),
          ],
        );
      },
    );
  }
}

Future<void> _startDemo(BuildContext context, WidgetRef ref) async {
  ref.read(analyticsProvider).track('practice_action', {'action': 'try_demo'});
  final repository = ref.read(tutorSessionRepositoryProvider);
  final demo = await ref.read(demoContentProvider.future);
  if (!context.mounted) return;
  final session = await repository.create(demo.problems.first.problem);
  if (context.mounted) await context.push(AppRoutes.tutor(session.id));
}
