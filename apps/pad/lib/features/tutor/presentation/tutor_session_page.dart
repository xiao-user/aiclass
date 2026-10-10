import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router/app_routes.dart';
import '../../../design_system/design_system.dart';
import '../../../l10n/l10n.dart';
import '../../../shared/ink/ink_controller.dart';
import '../../../shared/ink/scratchpad_card.dart';
import '../data/tutor_providers.dart';
import '../domain/tutor_block.dart';
import '../domain/tutor_protocol.dart';
import '../domain/tutor_repositories.dart';
import '../domain/tutor_session.dart';
import 'tutor_controller.dart';
import 'widgets/dialogue_view.dart';
import 'widgets/problem_panel.dart';
import 'widgets/session_complete_card.dart';
import 'widgets/tutor_input_bar.dart';
import 'widgets/tutor_phase_bar.dart';

/// 引导讲题页（docs/product/features/tutor.md）。
///
/// 横屏：左题目 + 草稿纸，右对话；竖屏 / 窄窗：题目在上可折叠，草稿纸从底部拉起。
class TutorSessionPage extends ConsumerStatefulWidget {
  const TutorSessionPage({super.key, required this.sessionId});

  final String sessionId;

  @override
  ConsumerState<TutorSessionPage> createState() => _TutorSessionPageState();
}

class _TutorSessionPageState extends ConsumerState<TutorSessionPage> {
  /// 竖屏 / 窄窗里，题目卡最多占窗口高度的多少。
  static const _portraitCardShare = 0.38;

  final _scratch = InkController();
  late final TutorSessionRepository _sessions = ref.read(
    tutorSessionRepositoryProvider,
  );
  Timer? _scratchSave;

  /// 学生手动展开 / 折叠题目卡的结果；为空时用默认值：窄窗默认折叠
  /// （docs/product/features/tutor.md），给对话区腾出地方。
  bool? _problemCollapsedByStudent;

  @override
  void initState() {
    super.initState();
    unawaited(_loadScratch());
  }

  Future<void> _loadScratch() async {
    final strokes = await _sessions.loadScratch(widget.sessionId);
    if (!mounted) return;
    _scratch
      ..load(strokes)
      ..onCommitted = () {
        _scratchSave?.cancel();
        _scratchSave = Timer(const Duration(milliseconds: 800), _saveScratch);
      };
  }

  void _saveScratch() =>
      unawaited(_sessions.saveScratch(widget.sessionId, _scratch.strokes));

  @override
  void dispose() {
    if (_scratchSave?.isActive ?? false) _saveScratch();
    _scratchSave?.cancel();
    _scratch.dispose();
    super.dispose();
  }

  void _exit() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(AppRoutes.home);
    }
  }

  Future<void> _confirmAbandon() async {
    final l10n = context.l10n;
    // 「继续讲」是主按钮：不拦着学生退出，但让"继续"更容易点到
    final ok = await showAppDialog<bool>(
      context: context,
      builder: (context) => AppDialog(
        title: l10n.tutorEndConfirmTitle,
        message: l10n.tutorEndConfirmMessage,
        actions: [
          AppButton.text(
            label: l10n.tutorEnd,
            onPressed: () => Navigator.pop(context, true),
          ),
          AppButton.primary(
            label: l10n.tutorKeepGoing,
            size: AppButtonSize.medium,
            onPressed: () => Navigator.pop(context, false),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await ref
        .read(tutorControllerProvider(widget.sessionId).notifier)
        .abandon();
    if (mounted) _exit();
  }

  void _openScratchpad() {
    unawaited(
      showAppSheet<void>(
        context: context,
        isScrollControlled: true,
        enableDrag: false,
        builder: (context) => SizedBox(
          height: MediaQuery.sizeOf(context).height * 0.85,
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.m),
            child: ScratchpadCard(
              controller: _scratch,
              onClose: () => Navigator.pop(context),
            ),
          ),
        ),
      ),
    );
  }

  /// 讲题里的回应：提示出现一声"叮"，学生作答得到反馈时对 / 错各有一声，讲完了一声"完成"。
  /// 讲题的对话、读题、草稿纸时是安静的，只有这几个时刻有声音。
  void _react(TutorViewState? previous, TutorViewState next) {
    final feedback = context.feedback;
    final before = previous?.session;
    final after = next.session;
    if (after == null) return;

    int count<T>(TutorSession? session) => session == null
        ? 0
        : session.turns.fold(
            0,
            (sum, turn) => sum + turn.blocks.whereType<T>().length,
          );

    if (count<HintBlock>(after) > count<HintBlock>(before)) {
      feedback.fire(FeedbackEvent.hint);
    }
    // 只在刚出现的反馈块上响（流式输出时同一块会不断更新，不能每次都响）
    final feedbackBefore = count<FeedbackBlock>(before);
    if (count<FeedbackBlock>(after) > feedbackBefore) {
      final latest = after.turns
          .expand((turn) => turn.blocks)
          .whereType<FeedbackBlock>()
          .last;
      switch (latest.tone) {
        case FeedbackTone.positive:
          feedback.fire(FeedbackEvent.correct);
        case FeedbackTone.corrective:
          feedback.fire(FeedbackEvent.wrong);
        case FeedbackTone.neutral:
          break;
      }
    }
    final finished = before?.outcome == null && after.outcome != null;
    if (finished && (after.outcome?.solved ?? false)) {
      feedback.fire(FeedbackEvent.complete);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final provider = tutorControllerProvider(widget.sessionId);
    final vm = ref.watch(provider);
    ref.listen(provider, _react);
    final controller = ref.read(provider.notifier);
    final session = vm.session;

    if (vm.loading) {
      return const AppScaffold(showHeader: false, body: LoadingView());
    }
    if (session == null) {
      return AppScaffold(
        body: ErrorView(
          message: l10n.errorMessage(vm.error ?? Exception()),
          retryLabel: l10n.tutorBackHome,
          onRetry: () => context.go(AppRoutes.home),
        ),
      );
    }

    final wide = context.windowSize.atLeastExpanded;
    final outcome = session.outcome;
    final problemCollapsed =
        _problemCollapsedByStudent ?? context.windowSize.isCompact;

    final dialogue = Column(
      children: [
        Expanded(
          child: DialogueView(turns: session.turns, statusText: vm.statusText),
        ),
        if (vm.error != null)
          AppCallout.banner(
            tone: AppTone.hint,
            icon: AppIcons.offline,
            message: l10n.errorMessage(vm.error!),
            actionLabel: l10n.commonRetry,
            onAction: controller.retry,
          ),
        if (vm.resumeInterrupted)
          AppCallout.banner(
            tone: AppTone.hint,
            icon: AppIcons.retry,
            message: l10n.tutorResumeInterrupted,
            actionLabel: l10n.commonRetry,
            onAction: controller.retry,
          ),
        if (vm.idleNudge)
          AppCallout.banner(
            tone: AppTone.hint,
            icon: AppIcons.wave,
            message: l10n.tutorIdleNudge,
          ),
        if (outcome != null)
          SessionCompleteCard(
            session: session,
            outcome: outcome,
            recordedMistake: vm.recordedMistake,
            onHome: () => context.go(AppRoutes.home),
            onNextProblem: () => context.go(AppRoutes.capture),
          )
        else
          TutorInputBar(
            // AI 回复期间先收起上一步的选项；回复被打断时，仍按上一步等待输入
            awaiting: vm.responding ? const AwaitingInput() : session.awaiting,
            hint: session.hint,
            responding: vm.responding,
            onOpenScratchpad: wide ? null : _openScratchpad,
            onSend: (input, display) =>
                controller.send(input, displayText: display),
          ),
      ],
    );

    return AppScaffold(
      // 顶栏的标题位置是步骤条：知道做到哪了、还剩几步
      title: TutorPhaseBar(phase: session.phase),
      leading: AppIconButton(
        tooltip: l10n.commonBack,
        onPressed: _exit,
        icon: AppIcons.arrowBack,
      ),
      actions: [
        if (vm.responding)
          AppButton.text(
            onPressed: controller.stop,
            icon: AppIcons.stop,
            label: l10n.tutorStop,
          ),
        if (outcome == null)
          AppButton.text(onPressed: _confirmAbandon, label: l10n.tutorEnd),
      ],
      body: wide
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  width: MediaQuery.sizeOf(context).width * 0.45,
                  child: ProblemPanel(
                    problem: session.problem,
                    scratch: _scratch,
                  ),
                ),
                const AppDivider(vertical: true),
                Expanded(child: dialogue),
              ],
            )
          : Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.l,
                    AppSpacing.s,
                    AppSpacing.l,
                    0,
                  ),
                  child: ProblemCard(
                    problem: session.problem,
                    collapsed: problemCollapsed,
                    // 带配图的长题展开后不能把对话区和输入区挤没：超出的在卡片里滚动
                    maxHeight:
                        MediaQuery.sizeOf(context).height * _portraitCardShare,
                    onToggle: () => setState(
                      () => _problemCollapsedByStudent = !problemCollapsed,
                    ),
                  ),
                ),
                Expanded(child: dialogue),
              ],
            ),
    );
  }
}
