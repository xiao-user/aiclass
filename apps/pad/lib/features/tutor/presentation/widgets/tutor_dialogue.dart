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

/// 讲题的对话区：一次讲题的全部回合，AI 在回复时末尾有状态行。
///
/// 讲题页和拍题讲题页共用。[header] 是列表最前面的一项（拍题讲题页的识别结果卡）。
/// [sessionId] 为空（拍题讲题页这道题的讲题还没开始）时只有 [header]，没有对话。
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

  /// 列表底部留多少空，见 [DialogueView.bottomPadding]。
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
    // 会话还在载入：识别结果卡先显示，对话随后到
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

/// 对话区底下的提示条和输入区（讲完了是结束卡）。
///
/// 讲题页和拍题讲题页共用。[endedPanel]：这次讲题已经被学生结束（`abandoned`）时，用它换掉
/// 输入区（拍题讲题页留在页面上，要告诉学生"这道题的讲题已结束"）；不传就还是输入区。
/// [onSend]：学生发出消息（含「给我提示」）之前调用，页面借此收起草稿纸。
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

  /// 结束浮层只取完成内容；普通页脚在讲完后不再重复显示结束卡。
  final bool completionOnly;
  final VoidCallback onHome;

  /// 结束卡的主按钮（默认"再拍一道"）。
  final VoidCallback onNextProblem;
  final String? nextLabel;
  final Widget? pendingNote;
  final String? homeLabel;
  final bool showHome;
  final IconData nextIcon;
  final Widget? endedPanel;
  final VoidCallback? onSend;

  /// 拍题右栏的紧凑输入区，独立讲题页沿用默认尺寸。
  final bool compactInput;
  final EdgeInsetsGeometry inputPadding;
  final double? inputMaxHeight;

  /// 输入框里的字由外层持有：草稿纸「识别」要往里放文字（[TutorInputBar.textController]）。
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
            // AI 回复期间先收起上一步的选项；回复被打断时，仍按上一步等待输入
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
