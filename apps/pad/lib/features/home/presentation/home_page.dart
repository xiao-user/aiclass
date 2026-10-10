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
/// 拍题是坞左边常驻的 AI 球，首页上的拍题块是给第一次用的学生看的说明。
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
      const _CaptureBlock(),
      _TodayBlock(due: due),
      if (snapshot != null) _GraphBlock(snapshot: snapshot),
      if (recent.isNotEmpty) _MistakesBlock(latest: recent.first),
      if (weekly.hasData) _WeeklyBlock(stats: weekly),
      if (showTry) const _TryBlock(),
    ];

    return Column(
      children: [
        const _TopBar(),
        Expanded(
          child: HubMosaic(
            hero: step == null ? null : NextStepBlock(step: step),
            blocks: blocks.take(HubMosaic.maxBlocks).toList(),
          ),
        ),
      ],
    );
  }
}

/// 本周的讲题成果：讲完几道、其中几道独立完成、复习中新掌握几道。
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
      (ref.watch(allMistakesProvider).value ?? const <MistakeEntry>[])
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

/// 拍题块：卡住的题拍下来，AI 一步步带着做。坞左边的 AI 球始终都在，
/// 这里是给第一次用的学生看的说明，也带着手写提问和相册两个入口。
class _CaptureBlock extends ConsumerWidget {
  const _CaptureBlock();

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
      hue: HubHue.teal,
      icon: AppIcons.camera,
      title: l10n.homeCaptureTitle,
      subtitle: l10n.homeCaptureSubtitle,
      art: const AssetSlot(ArtSlots.homeCapture),
      onTap: () => _go(context, ref, 'capture', AppRoutes.capture),
      footer: Wrap(
        spacing: AppSpacing.s,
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
      builder: (context, inner) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          HubBlockHeader(
            icon: AppIcons.playCircle,
            title: l10n.homeContinueTitle,
          ),
          const SizedBox(height: AppSpacing.xs),
          Expanded(
            child: ProblemSnippet(problem: session.problem, maxLines: 2),
          ),
          const SizedBox(height: AppSpacing.s),
          HubPill(icon: AppIcons.play, label: l10n.homeContinueAction),
        ],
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
      hue: done ? HubHue.green : HubHue.amber,
      icon: done ? AppIcons.done : AppIcons.review,
      title: l10n.homeTodayTask,
      subtitle: done
          ? l10n.reviewAllDoneTitle
          : '${l10n.reviewTodayCount(due)} · ${l10n.reviewEstimate((due * secondsPerReviewItem / 60).ceil())}',
      art: const AssetSlot(ArtSlots.homeReview),
      footer: done
          ? null
          : HubPill(icon: AppIcons.play, label: l10n.reviewStart),
      onTap: done
          ? null
          : () {
              _track(ref, 'review');
              context.push(AppRoutes.reviewSession);
            },
    );
  }
}

/// 我的知识图谱的一瞥：几个数字加一个入口。卡住的知识点放在这里提醒，不吓人。
class _GraphBlock extends StatelessWidget {
  const _GraphBlock({required this.snapshot});

  final LearningSnapshot snapshot;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final cold = snapshot.isEmpty;
    final counts = snapshot.countByStatus();
    final stuck = snapshot.stuck.length;
    return HubBlock(
      hue: HubHue.violet,
      icon: AppIcons.knowledge,
      title: l10n.homeGraphTitle,
      subtitle: cold
          ? l10n.homeGraphCold
          : l10n.homeGraphSummary(
              counts[KpStatus.mastered] ?? 0,
              counts[KpStatus.solid] ?? 0,
              counts[KpStatus.learning] ?? 0,
            ),
      art: const AssetSlot(ArtSlots.homeGraph),
      footer: stuck > 0
          ? HubPill(icon: AppIcons.alert, label: l10n.homeStuckHint(stuck))
          : null,
      onTap: () => context.go(cold ? AppRoutes.practice : AppRoutes.graph),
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
      semanticsLabel: l10n.homeRecentMistakes,
      onTap: () {
        _track(ref, 'mistake');
        context.push(AppRoutes.mistake(latest.id));
      },
      builder: (context, inner) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          HubBlockHeader(
            icon: AppIcons.mistakes,
            title: l10n.homeRecentMistakes,
          ),
          const SizedBox(height: AppSpacing.xs),
          Expanded(child: ProblemSnippet(problem: latest.problem, maxLines: 3)),
          const SizedBox(height: AppSpacing.s),
          HubPill(
            label: l10n.commonSeeAll,
            onTap: () => context.go(AppRoutes.mistakes),
          ),
        ],
      ),
    );
  }
}

/// 本周进步：讲完几道、独立完成几道；"新掌握"是北极星指标，有了才突出。
class _WeeklyBlock extends StatelessWidget {
  const _WeeklyBlock({required this.stats});

  final _Weekly stats;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return HubBlock(
      hue: HubHue.green,
      icon: AppIcons.trophy,
      title: l10n.homeWeeklyTitle,
      subtitle: l10n.hubWeeklySummary(stats.sessions, stats.independent),
      art: const AssetSlot(ArtSlots.homeWeekly),
      footer: stats.mastered > 0
          ? HubPill(
              icon: AppIcons.award,
              label: l10n.hubWeeklyMastered(stats.mastered),
            )
          : null,
    );
  }
}

class _TryBlock extends ConsumerWidget {
  const _TryBlock();

  Future<void> _start(BuildContext context, WidgetRef ref) async {
    _track(ref, 'try_demo');
    final demo = await ref.read(demoContentProvider.future);
    final session = await ref
        .read(tutorSessionRepositoryProvider)
        .create(demo.problems.first.problem);
    if (context.mounted) await context.push(AppRoutes.tutor(session.id));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    return HubBlock(
      hue: HubHue.rose,
      icon: AppIcons.ai,
      title: l10n.homeTryTitle,
      subtitle: l10n.homeTrySubtitle,
      art: const AssetSlot(ArtSlots.homeTry),
      onTap: () => _start(context, ref),
    );
  }
}
