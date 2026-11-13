import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router/app_routes.dart';
import '../../../core/analytics/analytics.dart';
import '../../../design_system/design_system.dart';
import '../../../l10n/l10n.dart';
import '../../../shared/data/profile_repository.dart';
import '../../../shared/domain/student_profile.dart';
import '../../../shared/eye_care/eye_care_controller.dart';
import '../../../shared/widgets/problem_snippet.dart';
import '../../../shared/widgets/student_avatar.dart';
import '../../mistakes/mistakes.dart';
import '../../practice/practice.dart';
import '../../review/review.dart';
import '../../tutor/tutor.dart';

/// 首页（枢纽页，docs/product/features/home.md、06-hub-style.md 第 4.1 节）：
/// 3 秒内知道现在该做什么，拍题一步可达，一屏装得下，不滚动。
///
/// 一屏只有一个"下一步"：AI 为你选好的一组练习（主推块，整页唯一的行动胶囊）；
/// 没做完的讲题、拍题、今日复习、最近错题是小块，每块只露一条状态，点进去才是功能区。
/// 坞上没有拍题球（2026-10-10 去掉），拍题的入口就是首页上的拍题块。
class HomePage extends ConsumerWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final step = ref.watch(nextStepProvider);
    final session = ref.watch(resumableSessionProvider);
    final due = ref.watch(todayReviewQueueProvider).length;
    final recent = [
      for (final e
          in ref.watch(allMistakesProvider).value ?? const <MistakeEntry>[])
        if (e.isActive) e,
    ];

    final blocks = <Widget>[
      if (session != null) _ContinueBlock(session: session),
      const _CaptureBlock(),
      if (due > 0) _TodayBlock(due: due),
      if (recent.isNotEmpty) _MistakesBlock(latest: recent.first),
    ];

    return Column(
      children: [
        const _TopBar(),
        Expanded(
          child: HubMosaic(
            arrangement: HubMosaicArrangement.centered,
            hero: step == null ? null : NextStepBlock(step: step),
            blocks: blocks,
            minBlockHeight: AppSizes.hubCellMinHeight,
          ),
        ),
      ],
    );
  }
}

class _TopBar extends ConsumerWidget {
  const _TopBar();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final profile = ref.watch(currentProfileProvider);
    final minutes = ref.watch(eyeCareProvider.select((s) => s.todayMinutes));
    return HubTopBar(
      leading: StudentAvatarView(
        avatar: profile?.avatar ?? StudentAvatar.boyBlue,
      ),
      title: profile?.nickname ?? l10n.defaultNickname,
      subtitle: profile == null
          ? null
          : '${l10n.gradeLabel(profile.grade)}  ${profile.className.isEmpty ? l10n.studentClassUnset : profile.className}',
      trailing: [
        HubPill(
          glass: true,
          icon: AppIcons.learn,
          label: l10n.classroomEntry,
          onTap: () {
            _track(ref, 'classroom');
            context.push(AppRoutes.classroom);
          },
        ),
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

/// 拍题独立卡：整块进入拍照页，选图由拍照页负责。
class _CaptureBlock extends ConsumerWidget {
  const _CaptureBlock();

  @override
  Widget build(BuildContext context, WidgetRef ref) => HubBlock(
    hue: HubHue.mint,
    backgroundArt: ArtSlots.homeCapture,
    icon: AppIcons.camera,
    title: context.l10n.homeCaptureTitle,
    onTap: () {
      _track(ref, 'capture');
      context.push(AppRoutes.capture);
    },
  );
}

/// 没做完的讲题：单行题目摘要，整卡继续。
class _ContinueBlock extends ConsumerWidget {
  const _ContinueBlock({required this.session});

  final TutorSession session;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    return HubBlock(
      hue: HubHue.blue,
      backgroundArt: ArtSlots.homeResume,
      semanticsLabel: '${l10n.homeContinueTitle}，${l10n.homeContinueAction}',
      onTap: () {
        _track(ref, 'continue');
        context.push(AppRoutes.tutor(session.id));
      },
      icon: AppIcons.playCircle,
      title: l10n.homeContinueTitle,
      detail: ProblemSnippet(problem: session.problem, maxLines: 1),
      detailMaxLines: 1,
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
      backgroundArt: ArtSlots.homeReview,
      icon: done ? AppIcons.done : AppIcons.review,
      title: l10n.homeTodayTask,
      inlineHeader: true,
      subtitle: done ? l10n.reviewAllDoneTitle : l10n.homeTaskCount(due),
      subtitleMaxLines: 1,
      onTap: done
          ? null
          : () {
              _track(ref, 'review');
              context.push(AppRoutes.reviewSession);
            },
    );
  }
}

/// 最近的一道错题：单行题干摘要，整卡查看详情。
class _MistakesBlock extends ConsumerWidget {
  const _MistakesBlock({required this.latest});

  final MistakeEntry latest;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    return HubBlock(
      hue: HubHue.red,
      backgroundArt: ArtSlots.homeMistakes,
      neutral: true,
      semanticsLabel: l10n.homeRecentMistakes,
      onTap: () {
        _track(ref, 'mistake');
        context.push(AppRoutes.mistake(latest.id));
      },
      icon: AppIcons.mistakes,
      title: l10n.homeRecentMistakes,
      detail: ProblemSnippet(problem: latest.problem, maxLines: 1),
      detailMaxLines: 1,
    );
  }
}
