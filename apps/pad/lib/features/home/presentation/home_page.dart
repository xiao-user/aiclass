import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router/app_routes.dart';
import '../../../core/analytics/analytics.dart';
import '../../../core/utils/clock.dart';
import '../../../design_system/design_system.dart';
import '../../../l10n/l10n.dart';
import '../../../shared/data/profile_repository.dart';
import '../../../shared/data/settings_providers.dart';
import '../../../shared/demo/demo_content.dart';
import '../../../shared/eye_care/eye_care_controller.dart';
import '../../../shared/widgets/problem_snippet.dart';
import '../../learning/learning.dart';
import '../../mistakes/mistakes.dart';
import '../../practice/practice.dart';
import '../../review/review.dart';
import '../../tutor/tutor.dart';

/// 首页（枢纽页，docs/product/features/home.md、06-hub-style.md 第 4.1 节）：
/// 3 秒内知道现在该做什么，拍题一步可达，一屏装得下，不滚动。
///
/// 一屏只有一个"下一步"：AI 为你选好的一组练习（主推块，整页唯一的行动胶囊）；
/// 没做完的讲题、拍题、今日复习、图谱、最近错题、本周进步是小块，每块只露一条状态，点进去才是功能区。
/// 坞上没有拍题球（2026-10-10 去掉），拍题的入口就是首页上的拍题块。
class HomePage extends ConsumerWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final step = ref.watch(nextStepProvider);
    final session = ref.watch(resumableSessionProvider);
    final snapshot = ref.watch(learningSnapshotProvider).value;
    final due = ref.watch(todayReviewQueueProvider).length;
    final recent = [
      for (final e
          in ref.watch(allMistakesProvider).value ?? const <MistakeEntry>[])
        if (e.isActive) e,
    ];
    final weekly = _weeklyStats(ref);
    final showTry = !ref.watch(preferencesProvider.select((p) => p.demoTried));

    final blocks = <Widget>[
      if (session != null) _ContinueBlock(session: session),
      _CaptureBlock(showTry: showTry),
      if (due > 0) _TodayBlock(due: due),
      if (snapshot != null || weekly.hasData || due == 0)
        _LearningOverview(
          snapshot: snapshot,
          stats: weekly,
          reviewDone: due == 0,
        ),
      if (recent.isNotEmpty) _MistakesBlock(latest: recent.first),
    ];

    return Column(
      children: [
        const _TopBar(),
        Expanded(
          child: HubMosaic(
            arrangement: HubMosaicArrangement.centered,
            hero: step == null ? null : NextStepBlock(step: step),
            blocks: blocks.take(HubMosaic.maxBlocks).toList(),
          ),
        ),
      ],
    );
  }
}

/// 本周成果：讲完题量、独立完成题量，以及新掌握的知识点数。
class _Weekly {
  const _Weekly({
    required this.sessions,
    required this.independent,
    required this.mastered,
  });

  final int sessions;
  final int independent;
  final int mastered;

  /// 没有任何数据时不显示这一块：不放"0"，也不催促。
  bool get hasData => sessions > 0 || mastered > 0;
}

_Weekly _weeklyStats(WidgetRef ref) {
  final weekStart = ref.watch(clockProvider).now().startOfWeek;
  final sessions =
      (ref.watch(recentSessionsProvider).value ?? const <TutorSession>[])
          .where(
            (s) => s.completedAt != null && !s.completedAt!.isBefore(weekStart),
          )
          .toList();
  final mastered =
      (ref.watch(learningSnapshotProvider).value?.mastery.values ??
              const <KpMastery>[])
          .where(
            (m) => m.masteredAt != null && !m.masteredAt!.isBefore(weekStart),
          )
          .length;
  return _Weekly(
    sessions: sessions.length,
    independent: sessions.where((s) => s.outcome?.independent ?? false).length,
    mastered: mastered,
  );
}

class _TopBar extends ConsumerWidget {
  const _TopBar();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final profile = ref.watch(currentProfileProvider);
    final hour = ref.watch(clockProvider).now().hour;
    final minutes = ref.watch(eyeCareProvider.select((s) => s.todayMinutes));
    final greeting = switch (hour) {
      >= 5 && < 11 => l10n.greetingMorning,
      >= 11 && < 13 => l10n.greetingNoon,
      >= 13 && < 18 => l10n.greetingAfternoon,
      _ => l10n.greetingEvening,
    };
    return HubTopBar(
      leading: AppAvatar(initial: profile?.nickname.characters.firstOrNull),
      title: l10n.homeGreeting(greeting, profile?.nickname ?? ''),
      trailing: [
        if (!context.windowSize.isCompact)
          HubPill(
            glass: true,
            icon: AppIcons.timer,
            label: l10n.homeTodayMinutes(minutes),
          ),
      ],
    );
  }
}

void _track(WidgetRef ref, String action) =>
    ref.read(analyticsProvider).track('home_action', {'action': action});

/// 拍题块：卡住的题拍下来，AI 一步步带着做。坞上没有拍题球，拍题的入口就在这里，
/// 也带着手写提问和相册两个入口。
class _CaptureBlock extends ConsumerWidget {
  const _CaptureBlock({required this.showTry});
  final bool showTry;

  void _go(
    BuildContext context,
    WidgetRef ref,
    String action,
    String location,
  ) {
    _track(ref, action);
    context.push(location);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    return HubBlock(
      hue: HubHue.cyan,
      icon: AppIcons.camera,
      title: l10n.homeCaptureTitle,
      onTap: () => _go(context, ref, 'capture', AppRoutes.capture),
      footer: Wrap(
        spacing: AppSpacing.s,
        runSpacing: AppSpacing.s,
        children: [
          HubPill(
            icon: AppIcons.handwrite,
            label: l10n.homeHandwrite,
            onTap: () => _go(context, ref, 'handwrite', AppRoutes.handwrite),
          ),
          HubPill(
            icon: AppIcons.gallery,
            label: l10n.homeGallery,
            onTap: () => _go(
              context,
              ref,
              'gallery',
              '${AppRoutes.capture}?source=gallery',
            ),
          ),
          HubPill(
            icon: AppIcons.help,
            label: l10n.askHomePill,
            onTap: () => _go(context, ref, 'ask', AppRoutes.ask),
          ),
          // 第四个胶囊在窄窗 + 特大字号下会超出块的最小高度（360 宽时四个
          // 胶囊各占一行）。窄窗先保证上面三个入口，试一试是首次才有的小动作。
          if (showTry && !context.windowSize.isCompact)
            HubPill(
              icon: AppIcons.ai,
              label: l10n.homeTryTitle,
              onTap: () => _startDemo(context, ref),
            ),
        ],
      ),
    );
  }
}

/// 没做完的讲题：题目摘要 + 继续。
class _ContinueBlock extends ConsumerWidget {
  const _ContinueBlock({required this.session});

  final TutorSession session;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    return HubBlock(
      hue: HubHue.indigo,
      semanticsLabel: '${l10n.homeContinueTitle}，${l10n.homeContinueAction}',
      onTap: () {
        _track(ref, 'continue');
        context.push(AppRoutes.tutor(session.id));
      },
      icon: AppIcons.playCircle,
      title: l10n.homeContinueTitle,
      detail: ProblemSnippet(problem: session.problem, maxLines: 2),
      detailMaxLines: 2,
      footer: HubPill(
        action: true,
        icon: AppIcons.play,
        label: l10n.homeContinueAction,
      ),
    );
  }
}

/// 今日复习：待复习几道 + 开始；没有待复习时是"今天的复习完成了"。
class _TodayBlock extends ConsumerWidget {
  const _TodayBlock({required this.due});

  final int due;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final done = due == 0;
    return HubBlock(
      hue: done ? HubHue.emerald : HubHue.amber,
      icon: done ? AppIcons.done : AppIcons.review,
      title: l10n.homeTodayTask,
      inlineHeader: true,
      value: done ? null : due.toString(),
      subtitle: done
          ? l10n.reviewAllDoneTitle
          : l10n.hubDueEstimate((due * secondsPerReviewItem / 60).ceil()),
      footer: done
          ? null
          : HubPill(action: true, icon: AppIcons.play, label: l10n.reviewStart),
      onTap: done
          ? null
          : () {
              _track(ref, 'review');
              context.push(AppRoutes.reviewSession);
            },
    );
  }
}

/// 图谱与真实周数据合并，不为每个指标再增加彩色卡片。
class _LearningOverview extends StatelessWidget {
  const _LearningOverview({
    required this.snapshot,
    required this.stats,
    required this.reviewDone,
  });
  final LearningSnapshot? snapshot;
  final _Weekly stats;
  final bool reviewDone;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final cold = snapshot?.isEmpty ?? true;
    final counts = snapshot?.countByStatus() ?? const <KpStatus, int>{};
    final metrics = <Widget>[
      if (stats.sessions > 0)
        HubMetric(
          value: stats.sessions.toString(),
          label: l10n.homeWeeklySessions,
        ),
      if (stats.independent > 0)
        HubMetric(
          value: stats.independent.toString(),
          label: l10n.homeWeeklyIndependent,
        ),
      if (stats.mastered > 0)
        HubMetric(
          value: stats.mastered.toString(),
          label: l10n.homeWeeklyMastered,
        ),
    ];
    return HubSummaryPanel(
      builder: (context, inner) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (snapshot != null)
            HubSummaryRow(
              icon: AppIcons.textbook,
              title: l10n.homeGraphTitle,
              showChevron: false,
              detail: Text(
                l10n.homeGraphCounts(
                  counts[KpStatus.mastered] ?? 0,
                  counts.values.fold(0, (total, count) => total + count) -
                      (counts[KpStatus.mastered] ?? 0),
                ),
                style: context.textStyles.bodyMedium?.copyWith(
                  color: HubPalette.onHubSecondary,
                ),
              ),
              onTap: () =>
                  context.go(cold ? AppRoutes.practice : AppRoutes.graph),
            ),
          if ((snapshot?.stuck.length ?? 0) > 0 &&
              inner.maxHeight >= context.scaled(AppSizes.hubBlockMinHeight))
            HubPill(
              icon: AppIcons.alert,
              label: l10n.homeStuckHint(snapshot!.stuck.length),
            ),
          const Spacer(),
          if (metrics.isNotEmpty &&
              inner.maxHeight >=
                  context.scaled(
                    AppSizes.hubBlockMinHeight +
                        AppSpacing.xl +
                        ((snapshot?.stuck.length ?? 0) > 0
                            ? AppSizes.hubPillHeight
                            : 0) +
                        (reviewDone
                            ? AppFontSizes.bodySmall * 1.5 + AppSpacing.s
                            : 0),
                  )) ...[
            Text(
              l10n.homeWeeklyTitle,
              style: context.textStyles.titleSmall?.copyWith(
                color: HubPalette.onHub,
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var i = 0; i < metrics.length; i++) ...[
                  if (i > 0) const SizedBox(width: AppSpacing.s),
                  Expanded(child: metrics[i]),
                ],
              ],
            ),
          ],
          if (reviewDone) ...[
            const SizedBox(height: AppSpacing.s),
            Text(
              l10n.reviewAllDoneTitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: context.textStyles.bodySmall?.copyWith(
                color: HubPalette.onHubSecondary,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// 最近的一道错题：题干摘要 + 查看全部。
class _MistakesBlock extends ConsumerWidget {
  const _MistakesBlock({required this.latest});

  final MistakeEntry latest;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    return HubBlock(
      hue: HubHue.coral,
      neutral: true,
      semanticsLabel: l10n.homeRecentMistakes,
      onTap: () {
        _track(ref, 'mistake');
        context.push(AppRoutes.mistake(latest.id));
      },
      icon: AppIcons.mistakes,
      title: l10n.homeRecentMistakes,
      detail: ProblemSnippet(problem: latest.problem, maxLines: 3),
      footer: HubPill(
        action: true,
        label: l10n.commonSeeAll,
        onTap: () => context.go(AppRoutes.mistakes),
      ),
    );
  }
}

Future<void> _startDemo(BuildContext context, WidgetRef ref) async {
  _track(ref, 'try_demo');
  final demo = await ref.read(demoContentProvider.future);
  final session = await ref
      .read(tutorSessionRepositoryProvider)
      .create(demo.problems.first.problem);
  if (context.mounted) await context.push(AppRoutes.tutor(session.id));
}
