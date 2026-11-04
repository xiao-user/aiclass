import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router/app_routes.dart';
import '../../../design_system/design_system.dart';
import '../../../l10n/l10n.dart';
import '../../../shared/ink/ink_reading.dart';
import '../../../shared/ink/scratchpad_layer.dart';
import '../data/tutor_providers.dart';
import 'session_scratch.dart';
import 'tutor_controller.dart';
import 'tutor_reactions.dart';
import 'widgets/end_tutor_dialog.dart';
import 'widgets/problem_panel.dart';
import 'widgets/tutor_completion_overlay.dart';
import 'widgets/tutor_dialogue.dart';
import 'widgets/tutor_phase_bar.dart';
import 'widgets/tutor_preparing_view.dart';
import 'widgets/tutor_response_overlay.dart';

/// 引导讲题页（docs/product/features/tutor.md）。
///
/// 横屏：左题目，右对话；竖屏 / 窄窗：题目在上可折叠。草稿纸在所有尺寸下都是内容区左下角的悬浮按钮 +
/// 点开的近全屏半透明弹层（[ScratchpadLayer]）：横屏盖住整个内容区，竖屏 / 窄窗盖住题目卡和对话区，
/// 输入区留在弹层外面。
class TutorSessionPage extends ConsumerStatefulWidget {
  const TutorSessionPage({super.key, required this.sessionId});

  final String sessionId;

  @override
  ConsumerState<TutorSessionPage> createState() => _TutorSessionPageState();
}

class _TutorSessionPageState extends ConsumerState<TutorSessionPage> {
  /// 竖屏 / 窄窗里，题目卡最多占窗口高度的多少。
  static const _portraitCardShare = 0.38;

  late final SessionScratch _scratch;

  /// 学生手动展开 / 折叠题目卡的结果；为空时用默认值：窄窗默认折叠
  /// （docs/product/features/tutor.md），给对话区腾出地方。
  bool? _problemCollapsedByStudent;

  /// 草稿纸弹层开着没有：放在这里，旋转、窗口尺寸切换（页面结构跟着变）时不丢。
  bool _scratchOpen = false;

  @override
  void initState() {
    super.initState();
    _scratch = SessionScratch(
      ref.read(tutorSessionRepositoryProvider),
      widget.sessionId,
    );
  }

  @override
  void dispose() {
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
    if (!await confirmEndTutor(context)) return;
    await ref
        .read(tutorControllerProvider(widget.sessionId).notifier)
        .abandon();
    if (mounted) _exit();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final provider = tutorControllerProvider(widget.sessionId);
    final vm = ref.watch(provider);
    ref.listen(provider, (p, n) => reactToTutorChange(context, p, n));
    final session = vm.session;

    if (vm.loading) {
      return AppStudyLayout(
        backgroundColor: AppPalette.brand,
        title: Text(l10n.tutorTitle),
        leading: AppStudyHeaderButton(
          label: l10n.commonBack,
          icon: AppIcons.arrowBack,
          iconOnly: true,
          onPressed: _exit,
        ),
        body: const LoadingView(),
      );
    }
    if (session == null) {
      return AppStudyLayout(
        backgroundColor: AppPalette.brand,
        title: Text(l10n.tutorTitle),
        leading: AppStudyHeaderButton(
          label: l10n.commonBack,
          icon: AppIcons.arrowBack,
          iconOnly: true,
          onPressed: _exit,
        ),
        body: ErrorView(
          message: l10n.errorMessage(vm.error ?? Exception()),
          retryLabel: l10n.commonBack,
          onRetry: _exit,
        ),
      );
    }

    final wide = context.windowSize.atLeastExpanded;
    final outcome = session.outcome;
    final problemCollapsed =
        _problemCollapsedByStudent ?? context.windowSize.isCompact;

    // 对话区底下的提示条和输入区（讲完了是结束卡）
    Widget footer({double? maxHeight, bool completionOnly = false}) =>
        TutorFooter(
          sessionId: widget.sessionId,
          completionOnly: completionOnly,
          textController: _scratch.draft,
          inputMaxHeight: maxHeight,
          inputPadding: wide
              ? const EdgeInsets.only(top: AppSpacing.l)
              : const EdgeInsets.all(AppSpacing.l),
          onHome: session.fromPractice
              ? _exit
              : () => context.go(AppRoutes.home),
          onNextProblem: session.fromPractice
              ? _exit
              : () => context.go(AppRoutes.capture),
          nextLabel: session.fromPractice ? l10n.tutorContinuePractice : null,
          nextIcon: session.fromPractice ? AppIcons.arrowBack : AppIcons.camera,
          showHome: !session.fromPractice,
          // 竖屏 / 窄窗里输入区在弹层外面：发出去（含「给我提示」）就收起草稿纸，免得盖住 AI 的回复
          onSend: () {
            if (_scratchOpen) setState(() => _scratchOpen = false);
          },
        );

    // 竖屏 / 窄窗里草稿纸的悬浮按钮盖在对话区的左下角：列表底部留出它的位置
    final dialogueView = TutorDialogueList(
      sessionId: widget.sessionId,
      padding: EdgeInsets.only(
        bottom: wide ? AppSpacing.xxl : AppSizes.fabClearance,
      ),
    );

    Widget scratchpad({required Widget child}) => ScratchpadLayer(
      controller: _scratch.controller,
      open: _scratchOpen,
      onOpenChanged: (open) => setState(() => _scratchOpen = open),
      // 内容区自己的页边距（题目卡、对话区都留 16）
      margin: EdgeInsets.fromLTRB(
        AppSpacing.l,
        AppSpacing.l,
        AppSpacing.l,
        AppSpacing.l +
            (outcome != null && !_scratchOpen
                ? AppSizes.minTouchTarget + AppSpacing.s
                : 0),
      ),
      // 讲完以后没有输入区，草稿也就没处放
      onRead: outcome == null
          ? (reading) => readIntoInput(context, _scratch.draft, reading)
          : null,
      // 草稿里写的是另一道题：带着笔迹去「手写提问」，在那里点识别（讲完以后也能用）
      onAsk: (strokes) => context.push(AppRoutes.handwrite, extra: strokes),
      child: child,
    );

    Widget portraitWorkspace(BoxConstraints bounds) {
      final gap = AppSpacing.l.clamp(0.0, bounds.maxHeight);
      final limit = (bounds.maxHeight - AppSizes.fabClearance - gap).clamp(
        0.0,
        MediaQuery.sizeOf(context).height * _portraitCardShare,
      );
      final card = ProblemCard(
        problem: session.problem,
        sessionId: widget.sessionId,
        explainEnabled: !vm.responding && !session.abandoned,
        collapsed: problemCollapsed,
        maxHeight: limit < context.scaled(AppSizes.buttonLarge) + AppSpacing.xl
            ? null
            : limit,
        onToggle: () =>
            setState(() => _problemCollapsedByStudent = !problemCollapsed),
      );
      return Column(
        children: [
          if (limit > 0)
            ConstrainedBox(
              constraints: BoxConstraints(maxHeight: limit),
              child:
                  limit < context.scaled(AppSizes.buttonLarge) + AppSpacing.xl
                  ? SingleChildScrollView(child: card)
                  : card,
            ),
          SizedBox(height: gap),
          Expanded(child: dialogueView),
        ],
      );
    }

    final page = TutorResponseOverlay(
      sessionId: widget.sessionId,
      onSend: () {
        if (_scratchOpen) setState(() => _scratchOpen = false);
      },
      child: AppStudyLayout(
        backgroundColor: AppPalette.brand,
        // 顶栏的标题位置是步骤条：知道做到哪了、还剩几步
        title: TutorPhaseBar(
          phase: session.phase,
          progress: session.progress,
          studyHeader: true,
        ),
        leading: AppStudyHeaderButton(
          label: l10n.commonBack,
          iconOnly: true,
          onPressed: _exit,
          icon: AppIcons.arrowBack,
        ),
        actions: [
          if (outcome == null)
            AppStudyHeaderButton(
              onPressed: _confirmAbandon,
              label: l10n.tutorEnd,
            ),
        ],
        body: LayoutBuilder(
          builder: (context, constraints) => wide
              // 横屏：弹层盖住整个内容区（左题右对话，包括右栏底部的输入区）
              ? scratchpad(
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpacing.l),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(
                          flex: 4,
                          child: ProblemPanel(
                            problem: session.problem,
                            sessionId: widget.sessionId,
                            explainEnabled:
                                !vm.responding && !session.abandoned,
                          ),
                        ),
                        const SizedBox(width: AppSpacing.l),
                        Expanded(
                          flex: 5,
                          child: Column(
                            children: [
                              Expanded(child: dialogueView),
                              footer(),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              // 竖屏 / 窄窗：弹层盖住题目卡和对话区，提示条和输入区在它下面
              : Column(
                  children: [
                    Expanded(
                      child: scratchpad(
                        child: Padding(
                          padding: const EdgeInsets.all(AppSpacing.l),
                          child: LayoutBuilder(
                            builder: (context, bounds) =>
                                portraitWorkspace(bounds),
                          ),
                        ),
                      ),
                    ),
                    footer(
                      maxHeight:
                          constraints.maxHeight *
                          (context.windowSize.isCompact ? 0.45 : 0.55),
                    ),
                  ],
                ),
        ),
      ),
    );

    // 新开的讲题：第一段讲解还没到，盖一页全屏的 AI 过程页（恢复旧会话不会有：那时没有在等回复）
    final preparing = vm.responding && vm.error == null && !session.hasReply;
    return Stack(
      fit: StackFit.expand,
      children: [
        ExcludeSemantics(
          excluding: preparing,
          child: TutorCompletionOverlay(
            sessionId: widget.sessionId,
            held: _scratchOpen,
            completion: footer(completionOnly: true),
            child: page,
          ),
        ),
        TutorPreparingOverlay(
          active: preparing,
          problem: session.problem,
          activities: vm.activities,
          statusText: vm.statusText,
          onBack: _exit,
        ),
      ],
    );
  }
}
