import 'dart:async';

import 'package:classroom_protocol/classroom_protocol.dart' as cp;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router/app_routes.dart';
import '../../../core/network/api_client.dart';
import '../../../design_system/design_system.dart';
import '../../../l10n/l10n.dart';
import '../../../shared/data/profile_repository.dart';
import '../../learning/learning.dart';
import '../../practice/practice.dart';
import '../../settings/settings.dart';
import '../data/classroom_discovery.dart';
import 'classroom_controller.dart';
import 'classroom_stage.dart';
import 'widgets/join_views.dart';
import 'widgets/lesson_view.dart';

class ClassroomPage extends ConsumerStatefulWidget {
  const ClassroomPage({super.key});

  @override
  ConsumerState<ClassroomPage> createState() => _ClassroomPageState();
}

class _ClassroomPageState extends ConsumerState<ClassroomPage> {
  late final AppLifecycleListener _lifecycle;
  final _codeController = TextEditingController();
  String? _codeError;
  bool _resolvingCode = false;
  cp.BuzzResult? _buzzResult;
  Timer? _buzzTimer;
  bool _useLink = false;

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
    _codeController.dispose();
    _buzzTimer?.cancel();
    super.dispose();
  }

  Future<void> _joinByCode() async {
    final code = _codeController.text.replaceAll(RegExp(r'\s+'), '');
    if (!RegExp(r'^\d{6}$').hasMatch(code) || _resolvingCode) {
      setState(() => _codeError = '请输入大屏上的 6 位数字口令');
      return;
    }
    setState(() {
      _resolvingCode = true;
      _codeError = null;
    });
    try {
      final dio = ref.read(dioProvider);
      final response = await dio.post<Map<String, dynamic>>(
        '/v2/rooms/resolve-code',
        data: {'code': code},
      );
      final data = response.data;
      final rawLink = data?['joinLink'] as String?;
      final parsed = rawLink == null ? null : cp.JoinLink.parse(rawLink);
      if (parsed != null && mounted) {
        unawaited(_controller.start(parsed));
        return;
      }
      if (mounted) {
        final roomTitle = data?['title'] as String? ?? '云课堂';
        showAppToast(
          context,
          '已找到「$roomTitle」，请使用扫码或账号登录进入',
          tone: AppTone.brand,
        );
      }
    } on Object {
      if (mounted) setState(() => _codeError = '未找到该口令对应的课堂，请核对后重试');
    } finally {
      if (mounted) setState(() => _resolvingCode = false);
    }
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
        child: state.phase == ClassroomPhase.joined
            ? AppStudyLayout(
                title: Text(l10n.classroomTitle),
                leading: AppIconButton(
                  tooltip: l10n.commonClose,
                  icon: AppIcons.close,
                  onPressed: () => unawaited(_confirmLeave()),
                ),
                body: ClassroomLessonView(buzzResult: _buzzResult),
              )
            : AppScaffold(
                title: Text(l10n.classroomTitle),
                body: switch (state.phase) {
                  ClassroomPhase.scanning => _discovery(),
                  ClassroomPhase.connecting || ClassroomPhase.joining =>
                    LoadingView(message: l10n.classroomConnecting),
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

  Widget _discovery() {
    final l10n = context.l10n;
    if (_useLink) {
      return ClassroomJoinView(
        onLink: (link) => unawaited(_controller.start(link)),
      );
    }
    final profile = ref.watch(currentProfileProvider);
    final found = ref.watch(classroomDiscoveryProvider);
    final complete =
        profile != null &&
        profile.schoolName.trim().isNotEmpty &&
        profile.className.trim().isNotEmpty;
    return SingleChildScrollView(
      child: PageBody(
        maxWidth: AppSizes.practiceAnswerWidth,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('6 位课堂口令入班', style: context.textStyles.titleLarge),
            const SizedBox(height: AppSpacing.m),
            AppTextField(
              controller: _codeController,
              hint: '输入大屏上的 6 位数字口令',
              errorText: _codeError,
              maxLength: 7,
              keyboardType: TextInputType.number,
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[0-9 ]')),
              ],
              textInputAction: TextInputAction.go,
              onChanged: (_) => setState(() => _codeError = null),
              onSubmitted: (_) => unawaited(_joinByCode()),
            ),
            const SizedBox(height: AppSpacing.m),
            AppButton.primary(
              label: '口令进入课堂',
              loading: _resolvingCode,
              onPressed: _codeController.text.replaceAll(' ', '').length == 6
                  ? () => unawaited(_joinByCode())
                  : null,
            ),
            const SizedBox(height: AppSpacing.xxl),
            if (complete) ...[
              Text(
                '${profile.schoolName} · ${l10n.gradeLabel(profile.grade)} · ${profile.className}',
                style: context.textStyles.titleLarge,
              ),
              const SizedBox(height: AppSpacing.l),
              if (found.hasError) Text(l10n.errorMessage(found.error!)),
              if (!found.hasError && (found.value?.rooms.isEmpty ?? true))
                Text(
                  l10n.classroomDiscoverWaiting,
                  style: context.textStyles.bodyLarge,
                ),
              for (final (index, link)
                  in (found.value?.rooms ?? <cp.JoinLink>[]).indexed) ...[
                AppButton.primary(
                  label: found.value!.rooms.length == 1
                      ? l10n.classroomJoinAction
                      : '${l10n.classroomJoinAction} ${index + 1}',
                  onPressed: () => unawaited(
                    _controller.start(link, seat: found.value!.seat),
                  ),
                ),
                const SizedBox(height: AppSpacing.m),
              ],
            ],
            AppButton.secondary(
              label: l10n.classroomProfile,
              onPressed: () => unawaited(showEditProfileDialog(context, ref)),
            ),
            const SizedBox(height: AppSpacing.m),
            AppButton.text(
              label: l10n.classroomFind,
              onPressed: () => ref.invalidate(classroomDiscoveryProvider),
            ),
            AppButton.text(
              label: l10n.classroomUseLink,
              onPressed: () => setState(() => _useLink = true),
            ),
          ],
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
