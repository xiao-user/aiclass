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

class TutorSessionPage extends ConsumerStatefulWidget {
  const TutorSessionPage({super.key, required this.sessionId});

  final String sessionId;

  @override
  ConsumerState<TutorSessionPage> createState() => _TutorSessionPageState();
}

class _TutorSessionPageState extends ConsumerState<TutorSessionPage> {
  static const _portraitCardShare = 0.38;

  late final SessionScratch _scratch;

  bool? _problemCollapsedByStudent;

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
          onSend: () {
            if (_scratchOpen) setState(() => _scratchOpen = false);
          },
        );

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
      margin: EdgeInsets.fromLTRB(
        AppSpacing.l,
        AppSpacing.l,
        AppSpacing.l,
        AppSpacing.l +
            (outcome != null && !_scratchOpen
                ? AppSizes.minTouchTarget + AppSpacing.s
                : 0),
      ),
      onRead: outcome == null
          ? (reading) => readIntoInput(context, _scratch.draft, reading)
          : null,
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
