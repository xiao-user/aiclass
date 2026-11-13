import 'dart:async';

import 'package:classroom_protocol/classroom_protocol.dart' as cp;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router/app_routes.dart';
import '../../../design_system/design_system.dart';
import '../../../l10n/l10n.dart';
import '../../learning/learning.dart';
import '../../practice/practice.dart';
import 'classroom_controller.dart';
import 'classroom_stage.dart';
import 'widgets/join_views.dart';
import 'widgets/lesson_view.dart';

/// 课堂页（docs/product/features/classroom.md）：首页「上课」进来，全屏盖住坞。
///
/// 上课期间这一页就是平板的全部：返回要确认（退出后大屏格子显示"离开"）；页面不出声、只留触感；
/// 圈选问 AI 不在这一页出现，唯一的 AI 入口是揭晓后答错的「AI 带我订正」（老师放开平板后才有）。
class ClassroomPage extends ConsumerStatefulWidget {
  const ClassroomPage({super.key});

  @override
  ConsumerState<ClassroomPage> createState() => _ClassroomPageState();
}

class _ClassroomPageState extends ConsumerState<ClassroomPage> {
  late final AppLifecycleListener _lifecycle;
  cp.BuzzResult? _buzzResult;
  Timer? _buzzTimer;

  ClassroomController get _controller =>
      ref.read(classroomControllerProvider.notifier);

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onStateChange: _onLifecycle);
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _buzzTimer?.cancel();
    super.dispose();
  }

  void _onLifecycle(AppLifecycleState lifecycle) {
    final session = _controller.session;
    if (session == null ||
        ref.read(classroomControllerProvider).phase != ClassroomPhase.joined) {
      return;
    }
    final page = presencePageOf(stageOf(session, _controller.batch));
    switch (lifecycle) {
      case AppLifecycleState.resumed:
        _controller.presence(cp.PresenceState.active, page);
      case AppLifecycleState.hidden:
        _controller.presence(cp.PresenceState.background, page);
      case _:
        break;
    }
  }

  void _onNotice(ClassroomNotice notice) {
    final l10n = context.l10n;
    final feedback = hapticsOnlyFeedback(context.feedback);
    switch (notice) {
      case PickedNotice():
        feedback.fire(FeedbackEvent.select);
        showAppToast(
          context,
          l10n.classroomPicked,
          tone: AppTone.brand,
          icon: AppIcons.wave,
        );
      case BuzzNotice(:final result):
        if (result == cp.BuzzResult.won) feedback.fire(FeedbackEvent.complete);
        _buzzTimer?.cancel();
        setState(() => _buzzResult = result);
        _buzzTimer = Timer(const Duration(seconds: 3), () {
          if (mounted) setState(() => _buzzResult = null);
        });
      case SubmitNotice(:final status):
        final message = switch (status) {
          cp.AnswerAckStatus.rejectedLocked => l10n.classroomRejectedLocked,
          cp.AnswerAckStatus.rejectedInvalid => l10n.classroomRejectedInvalid,
          _ => l10n.classroomRejectedClosed,
        };
        showAppToast(context, message, tone: AppTone.hint);
      case PhotoFailedNotice():
        showAppToast(context, l10n.classroomPhotoFailed, tone: AppTone.hint);
    }
  }

  Future<void> _confirmLeave() async {
    final l10n = context.l10n;
    final leave = await showAppConfirm(
      context: context,
      title: l10n.classroomLeaveTitle,
      confirmLabel: l10n.classroomLeaveConfirm,
      cancelLabel: l10n.commonCancel,
    );
    if (!leave || !mounted) return;
    await _controller.exit();
    if (mounted) context.go(AppRoutes.home);
  }

  Future<void> _home() async {
    await _controller.exit();
    if (mounted) context.go(AppRoutes.home);
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(classroomControllerProvider, (previous, next) {
      final notice = next.notice;
      if (notice != null && notice.id != previous?.notice?.id) {
        _onNotice(notice);
      }
    });
    final state = ref.watch(classroomControllerProvider);
    final l10n = context.l10n;
    final inLesson =
        state.phase == ClassroomPhase.joined ||
        state.phase == ClassroomPhase.pending;
    return AppFeedbackScope(
      sink: hapticsOnlyFeedback(context.feedback),
      child: PopScope(
        canPop: !inLesson,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) unawaited(_confirmLeave());
        },
        child: AppScaffold(
          title: Text(l10n.classroomTitle),
          body: switch (state.phase) {
            ClassroomPhase.scanning => ClassroomJoinView(
              onLink: (link) => unawaited(_controller.start(link)),
            ),
            ClassroomPhase.connecting || ClassroomPhase.joining => LoadingView(
              message: l10n.classroomConnecting,
            ),
            ClassroomPhase.needSeat => ClassroomSeatView(
              onSeat: _controller.joinWithSeat,
            ),
            ClassroomPhase.pending => EmptyView(
              icon: AppIcons.timer,
              title: l10n.classroomPending(
                _controller.session?.pendingSeat ?? '',
              ),
              tone: AppTone.neutral,
            ),
            ClassroomPhase.rejected => _rejected(state.reason),
            ClassroomPhase.unreachable => ErrorView(
              message: l10n.classroomUnreachable,
              retryLabel: l10n.classroomRetry,
              onRetry: () => unawaited(_controller.retry()),
              secondaryLabel: l10n.classroomRescan,
              onSecondary: () => unawaited(_controller.rescan()),
            ),
            ClassroomPhase.joined => ClassroomLessonView(
              buzzResult: _buzzResult,
            ),
            ClassroomPhase.ended => _ended(state.suggestion),
          },
        ),
      ),
    );
  }

  Widget _rejected(cp.JoinRejectReason? reason) {
    final l10n = context.l10n;
    void rescan() => unawaited(_controller.rescan());
    void reenter() => unawaited(_controller.reenterSeat());
    void home() => unawaited(_home());
    final (message, actionLabel, action) = switch (reason) {
      cp.JoinRejectReason.tokenInvalid ||
      null => (l10n.classroomRejectedToken, l10n.classroomRescan, rescan),
      cp.JoinRejectReason.lessonEnded => (
        l10n.classroomRejectedEnded,
        l10n.classroomBackHome,
        home,
      ),
      cp.JoinRejectReason.seatTaken => (
        l10n.classroomRejectedSeatTaken,
        l10n.classroomReenterSeat,
        reenter,
      ),
      cp.JoinRejectReason.seatUnknown => (
        l10n.classroomRejectedSeatUnknown,
        l10n.classroomReenterSeat,
        reenter,
      ),
      cp.JoinRejectReason.teacherDeclined => (
        l10n.classroomRejectedDeclined,
        l10n.classroomReenterSeat,
        reenter,
      ),
      cp.JoinRejectReason.versionUnsupported => (
        l10n.classroomRejectedVersion,
        l10n.classroomBackHome,
        home,
      ),
      cp.JoinRejectReason.roomFull => (
        l10n.classroomRejectedFull,
        l10n.classroomBackHome,
        home,
      ),
    };
    return EmptyView(
      icon: AppIcons.alert,
      title: message,
      tone: AppTone.hint,
      actionLabel: actionLabel,
      onAction: action,
    );
  }

  Widget _ended(String? suggestion) {
    final l10n = context.l10n;
    if (suggestion == null) {
      return EmptyView(
        icon: AppIcons.done,
        title: l10n.classroomEnded,
        actionLabel: l10n.classroomBackHome,
        onAction: () => unawaited(_home()),
      );
    }
    final name = ref.watch(kpNameProvider)(suggestion);
    return EmptyView(
      icon: AppIcons.done,
      title: l10n.classroomEnded,
      message: l10n.classroomPracticeSuggest(name),
      actionLabel: l10n.classroomPracticeAction,
      onAction: () => unawaited(startKpPractice(context, ref, suggestion)),
      secondaryLabel: l10n.classroomBackHome,
      onSecondary: () => unawaited(_home()),
    );
  }
}
