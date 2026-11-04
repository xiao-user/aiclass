import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router/app_routes.dart';
import '../../../core/analytics/analytics.dart';
import '../../../core/error/app_exception.dart';
import '../../../core/utils/ids.dart';
import '../../../design_system/design_system.dart';
import '../../../l10n/l10n.dart';
import '../../../shared/data/skill_catalog.dart';
import '../../../shared/domain/problem.dart';
import '../../../shared/history/conversation_store.dart';
import '../../../shared/ink/ink_controller.dart';
import '../../../shared/ink/ink_reading.dart';
import '../../../shared/ink/scratchpad_layer.dart';
import '../../mistakes/mistakes.dart';
import '../../practice/practice.dart' hide NextStepBlock;
import '../../tutor/domain/tutor_block.dart';
import '../../tutor/domain/tutor_protocol.dart';
import '../../tutor/tutor.dart';
import 'ask_controller.dart';

/// 答疑页（功能区，`/home/ask`；docs/product/features/ask.md）。
///
/// 学生主动提问，不针对正在讲的某一道题。对话区、输入区和作答模块复用讲题；
/// 「下一步」卡片上的按钮接到练习、错题本、讲题和拍题。
class AskPage extends ConsumerStatefulWidget {
  const AskPage({
    super.key,
    this.initialQuestion,
    this.sessionId,
    this.preview,
    this.onClose,
    this.panelTitle,
    this.onReselect,
    this.onNextStep,
    this.onResponseShown,
    this.responseVisible = true,
    this.onDragBy,
  });

  /// 从别的入口带着问题进来；为空时显示说明和示例。
  final String? initialQuestion;
  final String? sessionId;
  final Widget? preview;
  final VoidCallback? onClose;

  /// 嵌入业务页面时的面板标题；为空时沿用圈选答疑标题与控件顺序。
  final String? panelTitle;
  final VoidCallback? onReselect;
  final ValueChanged<NextStepBlock>? onNextStep;

  /// 非空 AI 内容已进入显示帧；不代表判分或学生已经掌握。
  final VoidCallback? onResponseShown;
  final bool responseVisible;
  final ValueChanged<Offset>? onDragBy;

  @override
  ConsumerState<AskPage> createState() => _AskPageState();
}

class _AskPageState extends ConsumerState<AskPage> {
  /// 当前会话：换一个问题创建新会话，旧的对话留在统一历史中。
  ({String sessionId, String question})? _start;
  late final InkController _ink = InkController();
  bool _scratchOpen = false;
  final _input = TextEditingController();
  final _focus = FocusNode();
  bool _responseShown = false;

  @override
  void initState() {
    super.initState();
    final question = widget.initialQuestion?.trim();
    if (question != null && question.isNotEmpty) {
      _start = (sessionId: widget.sessionId ?? newId(), question: question);
    }
  }

  @override
  void dispose() {
    _ink.dispose();
    _input.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _exit() {
    if (widget.onClose != null) {
      widget.onClose!();
      return;
    }
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(AppRoutes.home);
    }
  }

  void _ask(String question) {
    final text = question.trim();
    if (text.isEmpty) return;
    setState(() {
      _start = (sessionId: newId(), question: text);
      _scratchOpen = false;
    });
    _input.clear();
    // ask_start 由 AskController 在会话真正开始时记一次（这里再记会重复）。
  }

  /// 内容块上的「下一步」：去练、看错题、开始讲题、拍题。
  void _onNextStep(NextStepBlock block) {
    if (widget.onNextStep != null) {
      widget.onNextStep!(block);
      return;
    }
    final analytics = ref.read(analyticsProvider);
    analytics.track('ask_next_step_tap', {'action': block.action.name});
    switch (block.action) {
      case NextStepAction.practiceKp:
        final kp = block.knowledgePointId;
        if (kp == null) return;
        final skill = block.skillId;
        unawaited(() async {
          final catalog = await ref.read(skillCatalogProvider.future);
          final found = skill == null ? null : catalog.byId(skill);
          if (!mounted) return;
          if (found != null) {
            await startSkillPractice(context, ref, found);
          } else {
            await startKpPractice(context, ref, kp);
          }
        }());
      case NextStepAction.openMistakes:
        final kp = block.knowledgePointId;
        if (kp == null) return;
        openMistakesFor(context, ref, kp);
      case NextStepAction.startTutor:
        final problem = block.problem;
        if (problem == null) return;
        unawaited(_startTutor(problem));
      case NextStepAction.capture:
        analytics.track('ask_handoff', {'kind': 'capture'});
        context.push(AppRoutes.capture);
      case NextStepAction.unknown:
        break;
    }
  }

  Future<void> _startTutor(Problem problem) async {
    final parentId = _start?.sessionId;
    final archive = ref.read(conversationStoreProvider);
    final store = ref.read(tutorSessionRepositoryProvider);
    final analytics = ref.read(analyticsProvider);
    analytics.track('ask_handoff', {'kind': 'tutor'});
    final session = await store.create(problem);
    if (parentId != null) await archive.link(parentId, session.id);
    if (!mounted) return;
    unawaited(context.push(AppRoutes.tutor(session.id)));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final start = _start;
    final back = AppIconButton(
      tooltip: l10n.commonBack,
      icon: AppIcons.arrowBack,
      onPressed: _exit,
    );

    if (start == null) {
      return AppScaffold(
        title: Text(l10n.askTitle),
        leading: back,
        body: _Intro(input: _input, focus: _focus, onAsk: _ask),
      );
    }

    final provider = askControllerProvider(start);
    final vm = ref.watch(provider);
    _reportResponse(vm);
    ref.listen(provider, _react);
    final session = vm.session;
    final completed = session?.phase == TutorPhase.completed;

    Widget footer() => Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (vm.error != null)
          AppCallout.banner(
            tone: AppTone.hint,
            icon: AppIcons.offline,
            message:
                vm.error is ServerException &&
                    (vm.error! as ServerException).code == 'session_not_found'
                ? l10n.historyUnavailable
                : l10n.errorMessage(vm.error!),
            actionLabel:
                vm.error is ServerException &&
                    (vm.error! as ServerException).code == 'session_not_found'
                ? l10n.commonBack
                : l10n.commonRetry,
            onAction:
                vm.error is ServerException &&
                    (vm.error! as ServerException).code == 'session_not_found'
                ? _exit
                : ref.read(provider.notifier).retry,
          ),
        TutorInputBar(
          key: const ValueKey('ask-composer'),
          textController: _input,
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.l,
            AppSpacing.l,
            AppSpacing.l,
            0,
          ),
          awaiting: completed
              ? AwaitingInput(placeholder: l10n.askInputHint)
              : vm.responding
              ? const AwaitingInput()
              : session?.awaiting ?? const AwaitingInput(),
          hint: const HintState(available: false),
          responding: vm.responding,
          onStop: ref.read(provider.notifier).stop,
          showHint: false,
          // 业务内嵌面板在键盘打开时优先留给输入；快捷回复在收起键盘后恢复。
          quickReplies:
              completed ||
                  (widget.panelTitle != null &&
                      MediaQuery.viewInsetsOf(context).bottom > 0)
              ? const []
              : [
                  TutorQuickReply(
                    label: l10n.askQuickDontUnderstand,
                    input: const StudentInput.command(
                      command: TutorCommand.dontUnderstand,
                    ),
                  ),
                  TutorQuickReply(
                    label: l10n.askQuickRephrase,
                    input: const StudentInput.command(
                      command: TutorCommand.rephrase,
                    ),
                  ),
                  TutorQuickReply(
                    label: l10n.askQuickUnderstood,
                    input: StudentInput.text(text: l10n.askQuickUnderstood),
                  ),
                ],
          onSend: (input, display) {
            if (completed) {
              _ask(display);
              return;
            }
            if (_scratchOpen) setState(() => _scratchOpen = false);
            ref.read(provider.notifier).send(input, displayText: display);
          },
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.l,
            AppSpacing.s,
            AppSpacing.l,
            AppSpacing.l,
          ),
          child: Center(
            child: AppTutorAttribution(label: l10n.tutorAiGeneratedFooter),
          ),
        ),
      ],
    );

    final dialogue = DialogueView(
      header: widget.sessionId == null || start.sessionId == widget.sessionId
          ? widget.preview
          : null,
      turns: session?.turns ?? const [],
      statusText: vm.statusText,
      activities: vm.activities,
      responding: vm.responding,
      bottomPadding: widget.onClose == null
          ? AppSizes.fabClearance
          : AppSpacing.xxl,
    );

    if (widget.onClose != null) {
      return TutorBlockActions(
        onNextStep: _onNextStep,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(AppSpacing.m),
              child: Row(
                children: [
                  if (widget.panelTitle != null)
                    AppIconButton(
                      tooltip: l10n.commonClose,
                      icon: AppIcons.close,
                      onPressed: _exit,
                    ),
                  Expanded(child: _dragTitle(context)),
                  if (widget.onReselect != null)
                    AppButton.text(
                      label: l10n.circleReselect,
                      onPressed: widget.onReselect,
                    ),
                  if (widget.panelTitle == null)
                    AppIconButton(
                      tooltip: l10n.commonClose,
                      icon: AppIcons.close,
                      onPressed: _exit,
                    ),
                ],
              ),
            ),
            Expanded(child: dialogue),
            footer(),
          ],
        ),
      );
    }

    return TutorBlockActions(
      onNextStep: _onNextStep,
      child: ScratchpadLayer(
        controller: _ink,
        open: _scratchOpen,
        onOpenChanged: (open) => setState(() => _scratchOpen = open),
        margin: const EdgeInsets.all(AppSpacing.l),
        // 识别出来的字放进底部输入框（对话结束后它是「问新问题」的框）
        onRead: (reading) => readIntoInput(context, _input, reading),
        child: AppScaffold(
          title: Text(l10n.askTitle),
          leading: back,
          actions: [
            AppButton.text(
              onPressed: () => setState(() {
                _start = null;
                _scratchOpen = false;
              }),
              label: l10n.askNewQuestion,
            ),
          ],
          body: Column(
            children: [
              Expanded(
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                      maxWidth: AppSizes.contentMedium,
                    ),
                    child: dialogue,
                  ),
                ),
              ),
              Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    maxWidth: AppSizes.contentMedium,
                  ),
                  child: footer(),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// 小题的反馈卡响（答对 / 需要纠正，和讲题一样）；追问的选项、讲解是安静的。
  void _react(AskViewState? previous, AskViewState next) {
    _reportResponse(next);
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
    if (count<FeedbackBlock>(after) > count<FeedbackBlock>(before)) {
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
    // 新出现的「下一步」卡片
    final cards = after.turns
        .expand((t) => t.blocks)
        .whereType<NextStepBlock>();
    final beforeCards = before == null
        ? 0
        : before.turns
              .expand((t) => t.blocks)
              .whereType<NextStepBlock>()
              .length;
    if (cards.length > beforeCards) {
      ref.read(analyticsProvider).track('ask_next_step', {
        'action': cards.last.action.name,
      });
    }
  }

  void _reportResponse(AskViewState state) {
    if (_responseShown ||
        !widget.responseVisible ||
        widget.onResponseShown == null ||
        !state.hasResponseContent) {
      return;
    }
    final start = _start;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted ||
          _responseShown ||
          !widget.responseVisible ||
          start == null ||
          _start != start) {
        return;
      }
      if (!ref.read(askControllerProvider(start)).hasResponseContent) return;
      _responseShown = true;
      widget.onResponseShown?.call();
    });
  }

  Widget _dragTitle(BuildContext context) {
    final title = Text(
      widget.panelTitle ?? context.l10n.circleAskTitle,
      style: context.textStyles.titleMedium,
    );
    if (widget.onDragBy == null) return title;
    return Focus(
      onKeyEvent: (node, event) {
        if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
          return KeyEventResult.ignored;
        }
        final delta = switch (event.logicalKey) {
          LogicalKeyboardKey.arrowLeft => const Offset(-AppSpacing.l, 0),
          LogicalKeyboardKey.arrowRight => const Offset(AppSpacing.l, 0),
          LogicalKeyboardKey.arrowUp => const Offset(0, -AppSpacing.l),
          LogicalKeyboardKey.arrowDown => const Offset(0, AppSpacing.l),
          _ => null,
        };
        if (delta == null) return KeyEventResult.ignored;
        widget.onDragBy!(delta);
        return KeyEventResult.handled;
      },
      child: Semantics(
        label: context.l10n.circlePanelMove,
        child: MouseRegion(
          cursor: SystemMouseCursors.move,
          child: GestureDetector(
            dragStartBehavior: DragStartBehavior.down,
            key: const ValueKey('circle-panel-drag'),
            behavior: HitTestBehavior.opaque,
            onPanUpdate: (details) => widget.onDragBy!(details.delta),
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                minHeight: AppSizes.minTouchTarget,
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: AppSpacing.s),
                child: title,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 刚进来：一句说明、三个示例，输入框在下面。
class _Intro extends StatelessWidget {
  const _Intro({required this.input, required this.focus, required this.onAsk});

  final TextEditingController input;
  final FocusNode focus;
  final ValueChanged<String> onAsk;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.xl),
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            maxWidth: AppSizes.preparingMaxWidth,
          ),
          child: AppCard(
            padding: const EdgeInsets.all(AppSpacing.xl),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  l10n.askIntro,
                  textAlign: TextAlign.center,
                  style: context.textStyles.bodyLarge,
                ),
                const SizedBox(height: AppSpacing.xl),
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: AppSpacing.s,
                  runSpacing: AppSpacing.s,
                  children: [
                    for (final question in [
                      l10n.askExampleNegative,
                      l10n.askExampleFormula,
                      l10n.askExampleMethod,
                    ])
                      AppChip(
                        label: question,
                        icon: AppIcons.help,
                        onPressed: () => onAsk(question),
                      ),
                  ],
                ),
                const SizedBox(height: AppSpacing.xl),
                _NewQuestionBar(input: input, focus: focus, onAsk: onAsk),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 输入框 + 发送（刚进来，和会话收住之后用）。
class _NewQuestionBar extends StatelessWidget {
  const _NewQuestionBar({
    required this.input,
    required this.focus,
    required this.onAsk,
  });

  final TextEditingController input;
  final FocusNode focus;
  final ValueChanged<String> onAsk;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Row(
      children: [
        Expanded(
          child: AppTextField(
            controller: input,
            focusNode: focus,
            textInputAction: TextInputAction.send,
            onSubmitted: onAsk,
            hint: l10n.askInputHint,
          ),
        ),
        const SizedBox(width: AppSpacing.m),
        AppTutorComposerButton(
          tooltip: l10n.tutorSend,
          onPressed: () => onAsk(input.text),
          icon: AppIcons.send,
          primary: true,
        ),
      ],
    );
  }
}
