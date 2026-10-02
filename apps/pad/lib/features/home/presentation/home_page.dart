import 'package:flutter/material.dart';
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
import '../../../shared/widgets/problem_view.dart';
import '../../mistakes/mistakes.dart';
import '../../review/review.dart';
import '../../tutor/tutor.dart';

/// 首页（docs/product/features/home.md）：3 秒内知道现在该做什么，拍题一步可达。
class HomePage extends ConsumerWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final wide = context.windowSize.atLeastExpanded;
    final showTry = !ref.watch(preferencesProvider.select((p) => p.demoTried));

    final primary = [
      const _CaptureHero(),
      const _ContinueCard(),
      const _RecentMistakes(),
    ];
    final secondary = [
      const _TodayTaskCard(),
      const _WeeklyCard(),
      if (showTry) const _TryDemoCard(),
      const _DiagnosisCard(),
    ];

    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          child: PageBody(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const _Header(),
                const SizedBox(height: AppSpacing.xl),
                if (wide)
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(flex: 2, child: _Column(children: primary)),
                      const SizedBox(width: AppSpacing.xl),
                      Expanded(child: _Column(children: secondary)),
                    ],
                  )
                else
                  _Column(
                    children: [
                      primary[0],
                      secondary[0],
                      primary[1],
                      primary[2],
                      ...secondary.skip(1),
                    ],
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Column extends StatelessWidget {
  const _Column({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final child in children) ...[
          child,
          const SizedBox(height: AppSpacing.l),
        ],
      ],
    );
  }
}

class _Header extends ConsumerWidget {
  const _Header();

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
    return Row(
      children: [
        AppAvatar(initial: profile?.nickname.characters.firstOrNull),
        const SizedBox(width: AppSpacing.m),
        Expanded(
          child: Text(
            l10n.homeGreeting(greeting, profile?.nickname ?? ''),
            style: context.textStyles.headlineSmall,
          ),
        ),
        TagChip(
          label: l10n.homeTodayMinutes(minutes),
          icon: Icons.timer_outlined,
        ),
      ],
    );
  }
}

class _CaptureHero extends ConsumerWidget {
  const _CaptureHero();

  /// 两个次要按钮并排所需的最小宽度（标准字号下）。
  static const _sideBySideMinWidth = 360.0;

  void _go(
    BuildContext context,
    WidgetRef ref,
    String action,
    String location,
  ) {
    ref.read(analyticsProvider).track('home_action', {'action': action});
    context.push(location);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        HeroActionCard(
          icon: Icons.photo_camera_rounded,
          title: l10n.homeCaptureTitle,
          subtitle: l10n.homeCaptureSubtitle,
          onTap: () => _go(context, ref, 'capture', AppRoutes.capture),
        ),
        const SizedBox(height: AppSpacing.m),
        // 两个并列的次要入口：放得下就并排；窄窗或字号放大后放不下，就上下排
        // （否则"从相册导入"会被挤成两行）
        LayoutBuilder(
          builder: (context, constraints) {
            final handwrite = AppButton.outline(
              expand: true,
              onPressed: () =>
                  _go(context, ref, 'handwrite', AppRoutes.handwrite),
              icon: Icons.draw_outlined,
              label: l10n.homeHandwrite,
            );
            final gallery = AppButton.outline(
              expand: true,
              onPressed: () => _go(
                context,
                ref,
                'gallery',
                '${AppRoutes.capture}?source=gallery',
              ),
              icon: Icons.photo_library_outlined,
              label: l10n.homeGallery,
            );
            if (constraints.maxWidth < context.scaled(_sideBySideMinWidth)) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  handwrite,
                  const SizedBox(height: AppSpacing.s),
                  gallery,
                ],
              );
            }
            return Row(
              children: [
                Expanded(child: handwrite),
                const SizedBox(width: AppSpacing.m),
                Expanded(child: gallery),
              ],
            );
          },
        ),
      ],
    );
  }
}

class _ContinueCard extends ConsumerWidget {
  const _ContinueCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(resumableSessionProvider);
    if (session == null) return const SizedBox.shrink();
    final l10n = context.l10n;
    return AppCard(
      onTap: () => context.push(AppRoutes.tutor(session.id)),
      child: Row(
        children: [
          Icon(
            Icons.play_circle_outline_rounded,
            size: AppIconSizes.l,
            color: context.colors.primary,
          ),
          const SizedBox(width: AppSpacing.l),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.homeContinueTitle,
                  style: context.textStyles.titleMedium,
                ),
                const SizedBox(height: AppSpacing.xs),
                ProblemView(
                  problem: session.problem,
                  maxLines: 1,
                  style: context.textStyles.bodyMedium,
                ),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.m),
          AppButton.secondary(
            onPressed: () => context.push(AppRoutes.tutor(session.id)),
            label: l10n.homeContinueAction,
            size: AppButtonSize.medium,
          ),
        ],
      ),
    );
  }
}

class _RecentMistakes extends ConsumerWidget {
  const _RecentMistakes();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final recent =
        (ref.watch(allMistakesProvider).value ?? const <MistakeEntry>[])
            .where((e) => e.isActive)
            .take(10)
            .toList();
    if (recent.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(
          title: l10n.homeRecentMistakes,
          trailing: AppButton.text(
            onPressed: () => context.go(AppRoutes.mistakes),
            label: l10n.commonSeeAll,
          ),
        ),
        SizedBox(
          height: context.scaled(AppSizes.recentCardHeight),
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: recent.length,
            separatorBuilder: (_, _) => const SizedBox(width: AppSpacing.m),
            itemBuilder: (context, index) => SizedBox(
              width: context.scaled(AppSizes.recentCardWidth),
              child: AppCard(
                onTap: () => context.go(AppRoutes.mistake(recent[index].id)),
                child: ProblemView(
                  problem: recent[index].problem,
                  maxLines: 4,
                  style: context.textStyles.bodyMedium,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _TodayTaskCard extends ConsumerWidget {
  const _TodayTaskCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final all = ref.watch(allMistakesProvider).value ?? const <MistakeEntry>[];
    final now = ref.watch(clockProvider).now();
    final due = const ReviewQueueBuilder()
        .build(
          all,
          now: now,
          stateOf: (e) => e.review,
          isActive: (e) => e.isActive,
          groupOf: (e) => e.primaryKnowledgePoint,
        )
        .length;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l10n.homeTodayTask, style: context.textStyles.titleMedium),
          const SizedBox(height: AppSpacing.m),
          if (due == 0)
            Row(
              children: [
                Icon(
                  Icons.task_alt_rounded,
                  color: context.tone(AppTone.success).accent,
                ),
                const SizedBox(width: AppSpacing.s),
                Expanded(child: Text(l10n.reviewAllDoneTitle)),
              ],
            )
          else ...[
            Text(
              l10n.reviewTodayCount(due),
              style: context.textStyles.headlineSmall,
            ),
            Text(
              l10n.reviewEstimate((due * 50 / 60).ceil()),
              style: context.textStyles.bodyMedium?.copyWith(
                color: context.colors.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: AppSpacing.m),
            // 首页的主操作是拍题，开始复习是次按钮
            AppButton.secondary(
              onPressed: () {
                ref.read(analyticsProvider).track('home_action', {
                  'action': 'review',
                });
                context.push(AppRoutes.reviewSession);
              },
              icon: Icons.play_arrow_rounded,
              label: l10n.reviewStart,
            ),
          ],
        ],
      ),
    );
  }
}

class _WeeklyCard extends ConsumerWidget {
  const _WeeklyCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final now = ref.watch(clockProvider).now();
    final weekStart = now.startOfWeek;
    final sessions =
        (ref.watch(recentSessionsProvider).value ?? const <TutorSession>[])
            .where(
              (s) =>
                  s.completedAt != null && !s.completedAt!.isBefore(weekStart),
            )
            .toList();
    final independent = sessions
        .where((s) => s.outcome?.independent ?? false)
        .length;
    final mastered =
        (ref.watch(allMistakesProvider).value ?? const <MistakeEntry>[])
            .where(
              (m) => m.masteredAt != null && !m.masteredAt!.isBefore(weekStart),
            )
            .length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 分区之间隔 24：列表已经在每一项后面留了 16，这里补 8
        const SizedBox(height: AppSpacing.s),
        SectionHeader(title: l10n.homeWeeklyTitle),
        StatTile(
          icon: Icons.school_outlined,
          value: '${sessions.length}',
          label: l10n.homeWeeklySessions,
        ),
        const SizedBox(height: AppSpacing.s),
        StatTile(
          icon: Icons.star_outline_rounded,
          value: '$independent',
          label: l10n.homeWeeklyIndependent,
        ),
        const SizedBox(height: AppSpacing.s),
        // 北极星指标：本周新掌握的题数。有了才突出，没有时不催促
        StatTile(
          icon: Icons.emoji_events_outlined,
          value: '$mastered',
          label: l10n.homeWeeklyMastered,
          tone: AppTone.success,
          highlight: mastered > 0,
        ),
      ],
    );
  }
}

class _TryDemoCard extends ConsumerWidget {
  const _TryDemoCard();

  Future<void> _start(BuildContext context, WidgetRef ref) async {
    ref.read(analyticsProvider).track('home_action', {'action': 'try_demo'});
    final demo = await ref.read(demoContentProvider.future);
    final session = await ref
        .read(tutorSessionRepositoryProvider)
        .create(demo.problems.first.problem);
    if (context.mounted) await context.push(AppRoutes.tutor(session.id));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final foreground = context.tone(AppTone.hint).onContainer;
    return AppCard(
      tone: AppTone.hint,
      onTap: () => _start(context, ref),
      child: Row(
        children: [
          const Icon(Icons.auto_awesome_rounded),
          const SizedBox(width: AppSpacing.m),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.homeTryTitle,
                  style: context.textStyles.titleMedium?.copyWith(
                    color: foreground,
                  ),
                ),
                Text(
                  l10n.homeTrySubtitle,
                  style: context.textStyles.bodyMedium?.copyWith(
                    color: foreground,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _DiagnosisCard extends StatelessWidget {
  const _DiagnosisCard();

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AppCard(
      onTap: () => context.push(AppRoutes.diagnosis),
      tone: AppTone.neutral,
      child: Row(
        children: [
          Icon(Icons.radar_rounded, color: context.colors.onSurfaceVariant),
          const SizedBox(width: AppSpacing.m),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.diagnosisTitle,
                  style: context.textStyles.titleMedium,
                ),
                Text(
                  l10n.comingSoon,
                  style: context.textStyles.bodySmall?.copyWith(
                    color: context.colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
