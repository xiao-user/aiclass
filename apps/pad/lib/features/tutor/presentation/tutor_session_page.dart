import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router/app_routes.dart';
import '../../../design_system/design_system.dart';
import '../../../l10n/l10n.dart';
import '../../../shared/ink/scratchpad_layer.dart';
import '../data/tutor_providers.dart';
import 'session_scratch.dart';
import 'tutor_controller.dart';
import 'tutor_reactions.dart';
import 'widgets/end_tutor_dialog.dart';
import 'widgets/problem_panel.dart';
import 'widgets/tutor_dialogue.dart';
import 'widgets/tutor_phase_bar.dart';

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

    // 对话区底下的提示条和输入区（讲完了是结束卡）
    final bottom = TutorFooter(
      sessionId: widget.sessionId,
      onHome: () => context.go(AppRoutes.home),
      onNextProblem: () => context.go(AppRoutes.capture),
      // 竖屏 / 窄窗里输入区在弹层外面：发出去（含「给我提示」）就收起草稿纸，免得盖住 AI 的回复
      onSend: () {
        if (_scratchOpen) setState(() => _scratchOpen = false);
      },
    );

    // 竖屏 / 窄窗里草稿纸的悬浮按钮盖在对话区的左下角：列表底部留出它的位置
    final dialogueView = TutorDialogueList(
      sessionId: widget.sessionId,
      bottomPadding: wide ? AppSpacing.xxl : AppSizes.fabClearance,
    );

    Widget scratchpad({required Widget child}) => ScratchpadLayer(
      controller: _scratch.controller,
      open: _scratchOpen,
      onOpenChanged: (open) => setState(() => _scratchOpen = open),
      // 内容区自己的页边距（题目卡、对话区都留 16）
      margin: const EdgeInsets.all(AppSpacing.l),
      child: child,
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
          // 横屏：弹层盖住整个内容区（左题右对话，包括右栏底部的输入区）
          ? scratchpad(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(
                    width: MediaQuery.sizeOf(context).width * 0.45,
                    child: ProblemPanel(problem: session.problem),
                  ),
                  const AppDivider(vertical: true),
                  Expanded(
                    child: Column(
                      children: [
                        Expanded(child: dialogueView),
                        bottom,
                      ],
                    ),
                  ),
                ],
              ),
            )
          // 竖屏 / 窄窗：弹层盖住题目卡和对话区，提示条和输入区在它下面
          : Column(
              children: [
                Expanded(
                  child: scratchpad(
                    child: Column(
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
                                MediaQuery.sizeOf(context).height *
                                _portraitCardShare,
                            onToggle: () => setState(
                              () => _problemCollapsedByStudent =
                                  !problemCollapsed,
                            ),
                          ),
                        ),
                        Expanded(child: dialogueView),
                      ],
                    ),
                  ),
                ),
                bottom,
              ],
            ),
    );
  }
}
