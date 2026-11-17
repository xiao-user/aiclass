import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router/app_routes.dart';
import '../../../core/analytics/analytics.dart';
import '../../../design_system/design_system.dart';
import '../../../l10n/l10n.dart';
import '../../../shared/circle/circle_source.dart';
import '../../../shared/data/knowledge_catalog.dart';
import '../../../shared/data/settings_providers.dart';
import '../../../shared/data/skill_catalog.dart';
import '../../../shared/domain/enums.dart';
import '../../../shared/domain/problem.dart';
import '../../../shared/ink/ink_controller.dart';
import '../../../shared/ink/ink_reading.dart';
import '../../../shared/ink/scratchpad_layer.dart';
import '../../../shared/widgets/problem_view.dart';
import '../../graph/graph.dart';
import '../../learning/learning.dart';
import '../../tutor/tutor.dart';
import '../data/practice_providers.dart';
import '../domain/practice_hint_rules.dart';
import '../domain/practice_models.dart';
import '../domain/practice_repository.dart';
import 'practice_flow_controller.dart';
import 'practice_labels.dart';
import 'start_practice.dart';
import 'widgets/answer_area.dart';
import 'widgets/hint_cards.dart';
import 'widgets/result_view.dart';

/// 一组练习（全屏）：题目、作答、固定检查区与底部判分反馈，做完是小结。
class PracticeSessionPage extends ConsumerStatefulWidget {
  const PracticeSessionPage({super.key});

  @override
  ConsumerState<PracticeSessionPage> createState() =>
      _PracticeSessionPageState();
}

class _PracticeSessionPageState extends ConsumerState<PracticeSessionPage> {
  final _scratch = InkController();
  final _text = TextEditingController();
  final _focus = FocusNode();

  /// 草稿纸弹层开着没有：放在这里，旋转、窗口尺寸切换时不丢。
  bool _scratchOpen = false;
  bool _openingTutor = false;
  final _preparedTutorStages = <String>{};

  /// 这一页里报过「这道题有问题」的题：同一道题只报一次。
  final _reported = <String>{};

  @override
  void dispose() {
    _scratch.dispose();
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  PracticeFlowController get _flow => ref.read(practiceFlowProvider.notifier);

  /// 点 ×：已经做了题就确认一下（做完的会保留），一题没做直接走。
  Future<void> _close() async {
    final flow = ref.read(practiceFlowProvider);
    if (flow is FlowActive && flow.session.answers.isNotEmpty) {
      final l10n = context.l10n;
      final leave = await showAppConfirm(
        context: context,
        title: l10n.practiceExitTitle,
        message: l10n.practiceExitMessage,
        confirmLabel: l10n.practiceExitConfirm,
        cancelLabel: l10n.practiceExitStay,
      );
      if (!leave) return;
    }
    if (flow is FlowDone) {
      _flow.dismissResult();
    } else {
      await _flow.exit();
    }
  }

  void _onAnswerChanged(String raw, Problem problem) {
    final text = raw.trim();
    _flow.select(
      text.isEmpty
          ? null
          : PlayerAnswer(kind: answerKindOfText(text), value: text),
    );
  }

  /// 草稿纸「识别」：把草稿的最后一行放进作答框。输入框把程序改的字也当输入报出来
  /// （[_onAnswerChanged]），和键盘输入走同一条路，「检查」随之可点；
  /// 只是填进去让学生核对，点「检查」才判分（docs/product/features/tutor.md「草稿纸识别」）。
  void _readIntoAnswer(InkReading reading) {
    putText(_text, reading.result);
    showAppToast(
      context,
      context.l10n.inkReadToAnswer,
      icon: AppIcons.handwrite,
    );
  }

  Future<void> _submit() async {
    FocusManager.instance.primaryFocus?.unfocus();
    await _flow.submit();
    // 判分失败：提示一下，输入还在
    final flow = ref.read(practiceFlowProvider);
    if (flow is FlowActive && flow.error != null && mounted) {
      showAppToast(
        context,
        context.l10n.practiceCheckFailed,
        tone: AppTone.hint,
      );
    }
  }

  /// 「AI 带我做」：开一个讲题会话，讲完回来，这题按讲题的结果标成已做。
  Future<void> _askAi(FlowActive flow) async {
    if (_openingTutor) return;
    _openingTutor = true;
    final sessions = ref.read(tutorSessionRepositoryProvider);
    final controller = _flow;
    final buildContext = ref.read(tutorContextProvider);
    try {
      final teachingContext = await buildContext(flow.problem);
      if (!mounted) return;
      final draft = flow.draft;
      final created = await sessions.create(flow.problem);
      final session = created.copyWith(
        fromPractice: true,
        context: teachingContext.copyWith(
          practiceHintsUsed: flow.hintLevel,
          initialAttempt: draft == null || draft.value.trim().isEmpty
              ? null
              : TutorInitialAttempt(
                  kind: draft.kind.name,
                  value: draft.value,
                  reportedCorrect: flow.check?.correct,
                  hintsUsed: flow.hintLevel,
                ),
        ),
      );
      await sessions.save(session);
      // 练习里写的草稿带去讲题页：那里的草稿纸一打开就是这些笔迹，不用重写
      final strokes = _scratch.strokes;
      if (strokes.isNotEmpty) await sessions.saveScratch(session.id, strokes);
      if (!mounted) return;
      await context.push(AppRoutes.tutor(session.id));
      if (!mounted) return;
      final after = await sessions.get(session.id);
      if (!mounted) return;
      final outcome = after?.outcome;
      await controller.tutorReturned(
        problemId: flow.planned.id,
        completed: outcome != null,
        solved: outcome?.solved ?? false,
        maxHintLevel: outcome?.maxHintLevel ?? 0,
        wrongAttempts: outcome?.wrongAttempts ?? 0,
        evidenceEligible: outcome?.evidenceEligible ?? false,
        independenceEligible: outcome?.independenceEligible ?? false,
      );
    } finally {
      _openingTutor = false;
    }
  }

  /// 这一题还能再要一条提示吗：没超过家长允许的级别，也没有正在取的。
  bool _canAskHint(FlowActive flow) =>
      flow.phase == QuestionPhase.answering &&
      !flow.hintLoading &&
      flow.hints.length <
          PracticeHintRules.maxLevel(
            ref.read(parentSettingsProvider).hintStrictness,
          );

  void _prepareTutor(FlowActive flow) {
    final key = '${flow.session.id}:${flow.index}:${flow.phase.name}';
    if (!_preparedTutorStages.add(key)) return;
    ref.read(prepareTutorProvider)(flow.problem);
  }

  Future<void> _help(FlowActive flow) async {
    _prepareTutor(flow);
    final l10n = context.l10n;
    final canHint = _canAskHint(flow);
    final first = flow.hints.isEmpty;
    await showAppSheet<void>(
      context: context,
      builder: (sheet) => Padding(
        padding: AppInsets.dialog,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (canHint)
              AppListTile(
                leading: const Icon(AppIcons.hint),
                title: Text(
                  first ? l10n.practiceHintGive : l10n.practiceHintMore,
                ),
                subtitle: Text(
                  first ? l10n.practiceHintGiveDesc : l10n.practiceHintMoreDesc,
                ),
                onTap: () {
                  Navigator.pop(sheet);
                  unawaited(_flow.requestHint());
                },
              ),
            AppListTile(
              leading: const Icon(AppIcons.ai),
              title: Text(l10n.practiceAskAi),
              onTap: () {
                Navigator.pop(sheet);
                unawaited(_askAi(flow));
              },
            ),
            AppListTile(
              leading: const Icon(AppIcons.arrowForward),
              title: Text(l10n.practiceSkip),
              subtitle: Text(l10n.practiceSkipHint),
              onTap: () {
                Navigator.pop(sheet);
                unawaited(_flow.skip());
              },
            ),
          ],
        ),
      ),
    );
  }

  /// 「这道题有问题」：选一个理由报给网关（ai-protocol.md 4.11「举报」）。题库题、AI 题都能报。
  Future<void> _report(String problemId) async {
    final l10n = context.l10n;
    final reason = await showAppSheet<ProblemReportReason>(
      context: context,
      builder: (sheet) => Padding(
        padding: AppInsets.dialog,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              l10n.practiceReportTitle,
              style: context.textStyles.titleLarge,
            ),
            const SizedBox(height: AppSpacing.m),
            for (final option in ProblemReportReason.values)
              AppListTile(
                title: Text(l10n.practiceReportReasonLabel(option)),
                onTap: () => Navigator.of(sheet).pop(option),
              ),
          ],
        ),
      ),
    );
    if (reason == null || !mounted) return;
    final analytics = ref.read(analyticsProvider);
    try {
      await ref.read(practiceRepositoryProvider).report(problemId, reason);
      analytics.track('practice_report', {'reason': reason.wire});
      if (!mounted) return;
      setState(() => _reported.add(problemId));
      showAppToast(
        context,
        l10n.practiceReportThanks,
        tone: AppTone.success,
        icon: AppIcons.success,
      );
    } catch (error) {
      if (!mounted) return;
      showAppToast(context, l10n.errorMessage(error));
    }
  }

  Future<void> _showSolution(CheckResult check) {
    final l10n = context.l10n;
    return showAppSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (sheet) => Padding(
        padding: AppInsets.dialog,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              l10n.practiceSolutionTitle,
              style: context.textStyles.titleLarge,
            ),
            const SizedBox(height: AppSpacing.m),
            Flexible(
              child: SingleChildScrollView(
                child: MathText(
                  check.solution ?? check.answerLabel,
                  style: context.textStyles.bodyLarge,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// 连着答错之后：去补最弱的前置。
  Future<void> _fixFoundation(FlowActive flow) async {
    final snapshot = ref.read(learningSnapshotProvider).value;
    final kp = flow.planned.focusKp;
    final weak = snapshot?.graph.weakAncestor(kp, snapshot.mastery);
    final router = GoRouter.of(context);
    await _flow.exit();
    if (weak != null) unawaited(router.push(AppRoutes.practiceKp(weak)));
  }

  Future<void> _again() async {
    if (ref.read(practiceQuotaProvider).reached) return;
    final sets = await ref.read(recommendationsProvider.future);
    final next = sets
        .where(
          (s) =>
              s.kind == PracticeSetKind.mixed ||
              s.kind == PracticeSetKind.diagnostic,
        )
        .firstOrNull;
    if (next == null) {
      _flow.dismissResult();
      return;
    }
    unawaited(_flow.start(next));
  }

  Future<void> _practiceWeak(String kp) async {
    if (ref.read(practiceQuotaProvider).reached) return;
    final repository = ref.read(practiceRepositoryProvider);
    final catalogPromise = ref.read(knowledgeCatalogProvider.future);
    final router = GoRouter.of(context);
    final service = await ref.read(learningServiceProvider.future);
    final snapshot = await service.snapshot();
    final seen = await service.seenProblemIds();
    // 别的科目的章带上科目；没做过的题不够一组就去「正在出题」（替换这一页，不叠两层做题页）
    final subject = (await catalogPromise).subjectOf(kp);
    final sets = await repository.recommend(
      RecommendQuery.from(
        snapshot,
        seen: seen,
        subject: subject,
        kinds: const [PracticeSetKind.chapter],
        kp: kp,
        wrong: subject == Subject.math
            ? const []
            : await service.wrongProblemIds(subject: subject),
      ),
    );
    final plan = sets.firstOrNull;
    if (subject != Subject.math &&
        (plan?.problems.length ?? 0) < minGeneratedSet) {
      unawaited(router.pushReplacement(AppRoutes.practiceGenerating(kp)));
      return;
    }
    if (plan == null) return;
    unawaited(_flow.start(plan));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final flow = ref.watch(practiceFlowProvider);
    final nameOf = ref.watch(kpNameProvider);
    // 「练这个细则」的组：题卡上方和小结里写细则的名字
    final skills = ref.watch(skillCatalogProvider).value;
    final skillId = switch (flow) {
      final FlowActive active => active.session.plan.skill,
      FlowDone(:final result) => result.plan.skill,
      _ => null,
    };
    final skillName = skillId == null ? null : skills?.nameOf(skillId);

    ref.listen(practiceFlowProvider, (previous, next) {
      _react(previous, next);
      if (next is FlowActive) {
        // 换了一题：清空草稿纸和输入框
        final newQuestion =
            previous is! FlowActive || previous.index != next.index;
        if (newQuestion) {
          _scratch.clear();
          _text.clear();
          _preparedTutorStages.clear();
        }
        // 换题、或者刚检查完：草稿纸弹层收起来，别盖住下一题和对错的反馈
        final checked =
            previous is FlowActive &&
            previous.phase != QuestionPhase.feedback &&
            next.phase == QuestionPhase.feedback;
        if (checked && next.check?.correct == false) _prepareTutor(next);
        if ((newQuestion || checked) && _scratchOpen && mounted) {
          setState(() => _scratchOpen = false);
        }
      }
      // 退出（或关掉小结）：回到练习首页
      if (next is FlowIdle && mounted && context.canPop()) context.pop();
    });

    final Widget title;
    final List<Widget> actions;
    if (flow is FlowActive) {
      title = Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            maxWidth: AppSizes.practiceHeaderWidth,
          ),
          child: SegmentedProgress(
            trackColor: AppStudyColors.pending,
            currentColor: AppStudyColors.current,
            semanticsLabel: l10n.practiceProgress(flow.index + 1, flow.total),
            segments: [
              for (var i = 0; i < flow.total; i++) _segmentOf(flow, i),
            ],
          ),
        ),
      );
      actions = [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s),
          child: Center(
            child: Text(
              l10n.practiceProgress(flow.index + 1, flow.total),
              style: context.textStyles.labelLarge?.copyWith(
                color: HubPalette.onHub,
              ),
            ),
          ),
        ),
      ];
    } else {
      title = Text(
        flow is FlowDone ? l10n.practiceSessionComplete : l10n.practiceTitle,
      );
      actions = const [];
    }

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) unawaited(_close());
      },
      child: AppStudyLayout(
        title: title,
        leading: AppIconButton(
          tooltip: l10n.commonClose,
          icon: AppIcons.close,
          onPressed: _close,
        ),
        actions: actions,
        body: switch (flow) {
          FlowIdle() ||
          FlowLoading() => LoadingView(message: l10n.practiceLoading),
          FlowFailed(:final error) => ErrorView(
            message: l10n.errorMessage(error),
            retryLabel: l10n.commonRetry,
            onRetry: _flow.retry,
          ),
          final FlowActive active => _ActiveView(
            flow: active,
            skillName: skillName,
            knowledgeName: nameOf(active.planned.focusKp),
            scratch: _scratch,
            scratchOpen: _scratchOpen,
            onScratchOpenChanged: (open) => setState(() => _scratchOpen = open),
            onScratchRead: _readIntoAnswer,
            text: _text,
            focus: _focus,
            onSelect: (key) =>
                _flow.select(PlayerAnswer(kind: AnswerKind.choice, value: key)),
            onTextChanged: (raw) => _onAnswerChanged(raw, active.problem),
            onCheck: _submit,
            onHelp: () => _help(active),
            onCircleHelpReceived: () => _flow.recordCircleHelp(
              sessionId: active.session.id,
              index: active.index,
            ),
            onExplanationShown: () => _flow.recordExplanationHelp(
              sessionId: active.session.id,
              index: active.index,
            ),
            // 看过 L1、家长也允许 L2 时，提示卡片下面有「再给一点提示」
            onMoreHint: _canAskHint(active) && active.hints.isNotEmpty
                ? _flow.requestHint
                : null,
            onNext: _flow.next,
            onAskAi: () => _askAi(active),
            onSolution: () => _showSolution(active.check!),
            onFixFoundation: () => _fixFoundation(active),
            onReport: () => _report(active.planned.id),
            reported: _reported.contains(active.planned.id),
          ),
          FlowDone(:final result) => PracticeResultView(
            result: result,
            nameOf: nameOf,
            skillName: skillName,
            quotaLimit: ref.watch(practiceQuotaProvider).reached
                ? ref.watch(practiceQuotaProvider).limit
                : null,
            onAgain: _again,
            onGraph: () {
              final router = GoRouter.of(context);
              ref
                  .read(graphReturnFocusProvider.notifier)
                  .focus(result.changes.where((c) => c.notable).firstOrNull);
              _flow.dismissResult();
              router.go(AppRoutes.graph);
            },
            onPracticeWeak: () => _practiceWeak(result.weakKp!),
            onDone: _flow.dismissResult,
          ),
        },
      ),
    );
  }

  /// 作答、做完的回应：声音和触感都从这里出（只在这几个时刻，读题和草稿纸是安静的）。
  void _react(PracticeFlow? previous, PracticeFlow next) {
    final feedback = context.feedback;
    if (next is FlowActive) {
      if (previous is! FlowActive) feedback.fire(FeedbackEvent.start);
      // 提示出现："叮"一声（读题和思考时仍然安静）
      if (previous is FlowActive && next.hints.length > previous.hints.length) {
        feedback.fire(FeedbackEvent.hint);
      }
      final failed = next.hintError;
      if (failed != null &&
          !identical(
            failed,
            previous is FlowActive ? previous.hintError : null,
          )) {
        showAppToast(
          context,
          context.l10n.practiceHintFailed,
          tone: AppTone.hint,
        );
      }
      final wasFeedback =
          previous is FlowActive && previous.phase == QuestionPhase.feedback;
      final check = next.check;
      if (next.phase == QuestionPhase.feedback &&
          !wasFeedback &&
          check != null) {
        feedback.fire(
          check.correct ? FeedbackEvent.correct : FeedbackEvent.wrong,
        );
      }
    } else if (next is FlowDone && previous is! FlowDone) {
      // 有知识点真正掌握（通过了 30 天那一级）才是里程碑；一般做完一组是"完成"
      final mastered = next.result.changes.any(
        (c) => c.statusChanged && c.statusAfter == KpStatus.mastered,
      );
      feedback.fire(mastered ? FeedbackEvent.mastery : FeedbackEvent.complete);
    }
  }

  SegmentState _segmentOf(FlowActive flow, int i) {
    final answers = flow.session.answers;
    if (i < answers.length) {
      return switch (answers[i].outcome) {
        PracticeOutcome.independent => SegmentState.success,
        PracticeOutcome.helped ||
        PracticeOutcome.tutored => SegmentState.helped,
        PracticeOutcome.wrong => SegmentState.corrective,
        PracticeOutcome.skipped => SegmentState.skipped,
      };
    }
    return i == flow.index ? SegmentState.current : SegmentState.pending;
  }
}

class _ActiveView extends StatelessWidget {
  const _ActiveView({
    required this.flow,
    required this.skillName,
    required this.knowledgeName,
    required this.scratch,
    required this.scratchOpen,
    required this.onScratchOpenChanged,
    required this.onScratchRead,
    required this.text,
    required this.focus,
    required this.onSelect,
    required this.onTextChanged,
    required this.onCheck,
    required this.onHelp,
    required this.onCircleHelpReceived,
    required this.onExplanationShown,
    required this.onMoreHint,
    required this.onNext,
    required this.onAskAi,
    required this.onSolution,
    required this.onFixFoundation,
    required this.onReport,
    required this.reported,
  });

  final FlowActive flow;

  /// 「练这个细则」的组里细则的名字；别的组是 null。
  final String? skillName;
  final String knowledgeName;
  final InkController scratch;
  final bool scratchOpen;
  final ValueChanged<bool> onScratchOpenChanged;

  /// 草稿纸「识别」出文字后放进作答框；选择题没有作答框、判分后作答框锁定，那时不出现「识别」。
  final ValueChanged<InkReading> onScratchRead;
  final TextEditingController text;
  final FocusNode focus;
  final ValueChanged<String> onSelect;
  final ValueChanged<String> onTextChanged;
  final VoidCallback onCheck;
  final VoidCallback onHelp;
  final VoidCallback onCircleHelpReceived;
  final VoidCallback onExplanationShown;
  final VoidCallback? onMoreHint;
  final VoidCallback onNext;
  final VoidCallback onAskAi;
  final VoidCallback onSolution;
  final VoidCallback onFixFoundation;
  final VoidCallback onReport;
  final bool reported;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final problem = flow.problem;
    final wide = context.windowSize.atLeastExpanded;
    final feedback = flow.phase == QuestionPhase.feedback;
    final locked = flow.phase != QuestionPhase.answering;
    final isChoice =
        problem.type == ProblemType.choice && problem.options.isNotEmpty;

    final problemCard = Padding(
      padding: const EdgeInsets.all(AppSpacing.l),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          minHeight: context.scaled(
            context.windowSize.isCompact
                ? AppSizes.practiceQuestionCompactHeight
                : AppSizes.practiceQuestionMinHeight,
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Wrap(
              spacing: AppSpacing.s,
              runSpacing: AppSpacing.s,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                TagChip(label: l10n.problemTypeLabel(problem.type)),
                if (problem.origin == ProblemOrigin.ai)
                  AiBadge(label: l10n.aiGeneratedLabel),
                Text(
                  knowledgeName,
                  style: context.textStyles.bodyMedium?.copyWith(
                    color: context.colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.xl),
            ProblemView(
              problem: problem,
              showOptions: false,
              style: problem.stem.length < 160
                  ? context.textStyles.titleLarge?.copyWith(height: 1.6)
                  : context.textStyles.bodyLarge,
            ),
            const SizedBox(height: AppSpacing.m),
            ProblemExplainButton(
              key: ValueKey('explain:${flow.session.id}:${flow.index}'),
              problem: problem,
              enabled: flow.phase != QuestionPhase.checking,
              onShown: onExplanationShown,
            ),
          ],
        ),
      ),
    );
    // 这一组在练哪个细则（整组做完之前一直在，不占顶栏）
    final skillLabel = skillName == null
        ? null
        : Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.m),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: TagChip(
                label: l10n.practiceSkillNow(skillName!),
                icon: AppIcons.knowledge,
                tone: AppTone.brand,
              ),
            ),
          );
    // 题目下面：这一题要过的提示（没有提示时什么也不占）
    final hints = flow.hints.isEmpty && !flow.hintLoading
        ? null
        : PracticeHintStack(
            hints: flow.hints,
            loading: flow.hintLoading,
            onMore: onMoreHint,
          );

    final answer = isChoice
        ? ChoiceAnswerArea(
            problem: problem,
            selected: flow.draft?.value,
            onSelect: onSelect,
            check: flow.check,
            locked: locked,
          )
        : TextAnswerArea(
            controller: text,
            focusNode: focus,
            onChanged: onTextChanged,
            onSubmit: flow.canSubmit ? onCheck : () {},
            locked: locked,
          );

    final check = flow.check;
    final actions = AppCard(
      key: const ValueKey('practice-check-panel'),
      child: Wrap(
        spacing: AppSpacing.m,
        runSpacing: AppSpacing.s,
        alignment: WrapAlignment.end,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          AppButton.text(
            label: l10n.practiceNotSure,
            icon: AppIcons.help,
            onPressed: locked ? null : onHelp,
          ),
          AppButton.primary(
            label: l10n.practiceCheck,
            icon: AppIcons.check,
            loading: flow.phase == QuestionPhase.checking,
            onPressed: flow.canSubmit ? onCheck : null,
          ),
        ],
      ),
    );

    // 内容区的页边距：草稿纸的悬浮按钮和弹层也按它摆，弹层正好盖住题卡 + 作答区
    const margin = EdgeInsets.all(AppSpacing.l);
    final questionColumn = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [?skillLabel, problemCard, ?hints],
    );
    final answerColumn = Align(
      alignment: AlignmentDirectional.topStart,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: isChoice ? double.infinity : AppSizes.practiceAnswerWidth,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              feedback
                  ? l10n.practiceAnswerLocked
                  : isChoice
                  ? l10n.practiceSelectAnswer
                  : l10n.practiceNeedAnswer,
              style: context.textStyles.titleMedium?.copyWith(
                color: context.colors.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: AppSpacing.m),
            answer,
          ],
        ),
      ),
    );
    // 题目是一个块（取所在层的下一层）；里面自己带内边距
    final questionPane = AppCard(
      padding: EdgeInsets.zero,
      child: questionColumn,
    );
    final Widget content = wide
        ? Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                flex: 4,
                child: AppCard(
                  padding: EdgeInsets.zero,
                  child: SingleChildScrollView(
                    key: ValueKey(
                      'practice-question-${flow.index}-${problem.id}',
                    ),
                    padding: const EdgeInsets.only(
                      bottom: AppSizes.fabClearance,
                    ),
                    child: questionColumn,
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.l),
              Expanded(
                flex: 5,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: SingleChildScrollView(
                        key: ValueKey(
                          'practice-answer-${flow.index}-${problem.id}',
                        ),
                        child: answerColumn,
                      ),
                    ),
                    if (!feedback) ...[
                      const SizedBox(height: AppSpacing.l),
                      actions,
                    ],
                  ],
                ),
              ),
            ],
          )
        : Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: SingleChildScrollView(
                  key: ValueKey('practice-content-${flow.index}-${problem.id}'),
                  padding: const EdgeInsets.only(bottom: AppSizes.fabClearance),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      questionPane,
                      const SizedBox(height: AppSpacing.l),
                      answerColumn,
                    ],
                  ),
                ),
              ),
            ],
          );

    return CircleSource(
      content: CircleContent(
        id: 'practice:${flow.session.id}:${flow.index}',
        onHelpReceived: onCircleHelpReceived,
        text:
            '${problem.stem}\n${problem.options.map((o) => '${o.key}. ${o.text}').join('\n')}',
      ),
      child: LayoutBuilder(
        builder: (context, constraints) => Column(
          children: [
            Expanded(
              child: ScratchpadLayer(
                controller: scratch,
                open: scratchOpen,
                onOpenChanged: onScratchOpenChanged,
                margin: margin,
                onRead: isChoice || locked ? null : onScratchRead,
                child: Padding(padding: margin, child: content),
              ),
            ),
            if (!wide && !feedback)
              Padding(
                padding: const EdgeInsets.only(
                  left: AppSpacing.l,
                  right: AppSpacing.l,
                  bottom: AppSpacing.l,
                ),
                child: actions,
              ),
            if (feedback && check != null)
              ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: constraints.maxHeight * 0.5,
                ),
                child: SingleChildScrollView(
                  child: _FeedbackBar(
                    key: ValueKey('feedback:${flow.index}:${problem.id}'),
                    flow: flow,
                    check: check,
                    onNext: onNext,
                    onAskAi: onAskAi,
                    onSolution: onSolution,
                    onFixFoundation: onFixFoundation,
                    onReport: onReport,
                    reported: reported,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _FeedbackBar extends StatelessWidget {
  const _FeedbackBar({
    super.key,
    required this.flow,
    required this.check,
    required this.onNext,
    required this.onAskAi,
    required this.onSolution,
    required this.onFixFoundation,
    required this.onReport,
    required this.reported,
  });

  final FlowActive flow;
  final CheckResult check;
  final VoidCallback onNext;
  final VoidCallback onAskAi;
  final VoidCallback onSolution;
  final VoidCallback onFixFoundation;

  /// 「这道题有问题」：学生最容易在看到答案时发现答案键错，所以放在判分以后。
  final VoidCallback onReport;
  final bool reported;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final compact = context.windowSize.isCompact;
    final last = flow.session.isComplete;
    final next = AppButton.primary(
      label: last ? l10n.practiceSeeSummary : l10n.practiceContinue,
      onPressed: onNext,
      icon: AppIcons.arrowForward,
    );

    final report = AppButton.text(
      label: reported ? l10n.practiceReportDone : l10n.practiceReportProblem,
      onPressed: reported ? null : onReport,
    );

    if (check.correct) {
      return AppFeedbackBar(
        maxWidth: double.infinity,
        tone: AppTone.success,
        icon: AppIcons.success,
        title: l10n.practiceCorrectTitle,
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              flow.hintLevel > 0
                  ? l10n.practiceCorrectWithHintBody
                  : l10n.practiceCorrectBody,
            ),
            report,
          ],
        ),
        actions: [next],
      );
    }

    final added = flow.session.answers.lastOrNull?.addedToMistakes ?? false;
    return AppFeedbackBar(
      maxWidth: double.infinity,
      tone: AppTone.corrective,
      icon: AppIcons.corrective,
      title: l10n.practiceWrongTitle,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text('${l10n.practiceCorrectAnswer}：'),
              MathText(
                check.answerLabel,
                style: context.textStyles.titleMedium,
              ),
            ],
          ),
          if (flow.struggling) ...[
            const SizedBox(height: AppSpacing.s),
            Text(
              '${l10n.practiceStruggleTitle}。${l10n.practiceStruggleMessage}',
            ),
          ] else if (added) ...[
            const SizedBox(height: AppSpacing.xs),
            Text(
              compact
                  ? l10n.practiceSavedMistakeShort
                  : l10n.practiceAddedToMistakes,
              style: context.textStyles.bodyMedium?.copyWith(
                color: context.colors.onSurfaceVariant,
              ),
            ),
          ],
          if (compact && check.solution != null && !flow.struggling)
            AppButton.text(
              label: l10n.practiceViewSolution,
              onPressed: onSolution,
            ),
          report,
        ],
      ),
      actions: [
        if (flow.struggling)
          AppButton.outline(
            label: l10n.practiceStruggleAction,
            onPressed: onFixFoundation,
          )
        else ...[
          if (!compact && check.solution != null)
            AppButton.text(
              label: l10n.practiceViewSolution,
              onPressed: onSolution,
            ),
          AppButton.secondary(
            label: compact ? l10n.practiceAskAiCompact : l10n.practiceAskAi,
            icon: AppIcons.ai,
            onPressed: onAskAi,
          ),
        ],
        next,
      ],
    );
  }
}
