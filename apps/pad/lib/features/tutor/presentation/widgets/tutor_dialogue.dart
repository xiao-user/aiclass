import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/error/app_exception.dart';
import '../../../../design_system/design_system.dart';
import '../../../../l10n/l10n.dart';
import '../../domain/tutor_protocol.dart';
import '../tutor_controller.dart';
import 'dialogue_view.dart';
import 'session_complete_card.dart';
import 'tutor_input_bar.dart';

class TutorDialogueList extends ConsumerWidget {
  const TutorDialogueList({
    super.key,
    required this.sessionId,
    this.header,
    this.trailing,
    this.bottomPadding = AppSpacing.xxl,
    this.padding,
  });

  final String? sessionId;
  final Widget? header;
  final Widget? trailing;

  final double bottomPadding;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final id = sessionId;
    if (id == null) {
      return DialogueView(
        turns: const [],
        header: header,
        trailing: trailing,
        bottomPadding: bottomPadding,
        padding: padding,
      );
    }
    final vm = ref.watch(tutorControllerProvider(id));
    final session = vm.session;
    if (session == null) {
      return DialogueView(
        turns: const [],
        header: header,
        trailing: trailing,
        bottomPadding: bottomPadding,
        padding: padding,
      );
    }
    return DialogueView(
      turns: session.turns,
      statusText: vm.statusText,
      activities: vm.activities,
      responding: vm.responding,
      header: header,
      trailing: trailing,
      bottomPadding: bottomPadding,
      padding: padding,
    );
  }
}

class TutorFooter extends ConsumerWidget {
  const TutorFooter({
    super.key,
    required this.sessionId,
    required this.onHome,
    required this.onNextProblem,
    this.nextLabel,
    this.pendingNote,
    this.homeLabel,
    this.showHome = true,
    this.nextIcon = AppIcons.camera,
    this.endedPanel,
    this.onSend,
    this.compactInput = false,
    this.inputPadding = const EdgeInsets.all(AppSpacing.l),
    this.inputMaxHeight,
    this.textController,
    this.completionOnly = false,
  });

  final String sessionId;

  final bool completionOnly;
  final VoidCallback onHome;

  final VoidCallback onNextProblem;
  final String? nextLabel;
  final Widget? pendingNote;
  final String? homeLabel;
  final bool showHome;
  final IconData nextIcon;
  final Widget? endedPanel;
  final VoidCallback? onSend;

  final bool compactInput;
  final EdgeInsetsGeometry inputPadding;
  final double? inputMaxHeight;

  final TextEditingController? textController;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final provider = tutorControllerProvider(sessionId);
    final vm = ref.watch(provider);
    final session = vm.session;
    if (session == null) return const SizedBox.shrink();
    final controller = ref.read(provider.notifier);
    final outcome = session.outcome;
    final unavailable =
        vm.error is ServerException &&
        (vm.error! as ServerException).code == 'session_not_found';
    final padding = inputPadding.resolve(Directionality.of(context));
    final attributionHeight =
        context.scaled(AppFontSizes.tutorAttribution) +
        AppSpacing.s +
        padding.bottom;

    final attribution = Padding(
      padding: EdgeInsets.fromLTRB(
        padding.left,
        AppSpacing.s,
        padding.right,
        padding.bottom,
      ),
      child: Center(
        child: AppTutorAttribution(label: l10n.tutorAiGeneratedFooter),
      ),
    );
    if (completionOnly) {
      if (outcome == null) return const SizedBox.shrink();
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SessionCompleteCard(
            session: session,
            outcome: outcome,
            recordedMistake: vm.recordedMistake,
            onHome: onHome,
            onNextProblem: onNextProblem,
            nextLabel: nextLabel,
            pendingNote: pendingNote,
            homeLabel: homeLabel,
            showHome: showHome,
            nextIcon: nextIcon,
          ),
          attribution,
        ],
      );
    }
    if (outcome != null) return const SizedBox.shrink();

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (vm.error != null)
          AppCallout.banner(
            tone: AppTone.hint,
            icon: AppIcons.offline,
            message: unavailable
                ? l10n.historyUnavailable
                : l10n.errorMessage(vm.error!),
            actionLabel: unavailable ? l10n.commonBack : l10n.commonRetry,
            onAction: unavailable ? onHome : controller.retry,
          ),
        if (vm.resumeInterrupted && !unavailable)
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
        if (session.abandoned && endedPanel != null)
          endedPanel!
        else if (!unavailable)
          TutorInputBar(
            textController: textController,
            padding: padding.copyWith(bottom: 0),
            maxHeight: inputMaxHeight == null
                ? null
                : inputMaxHeight! - attributionHeight,
            compact: compactInput,
            inlineChoices: false,
            awaiting: vm.responding ? const AwaitingInput() : session.awaiting,
            hint: session.hint,
            responding: vm.responding,
            onStop: controller.stop,
            onSend: (input, display) {
              onSend?.call();
              controller.send(input, displayText: display);
            },
          ),
        attribution,
      ],
    );
  }
}
