import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router/app_routes.dart';
import '../../../core/analytics/analytics.dart';
import '../../../core/utils/ids.dart';
import '../../../design_system/design_system.dart';
import '../../../l10n/l10n.dart';
import '../../../shared/data/skill_catalog.dart';
import '../../../shared/domain/problem.dart';
import '../../../shared/ink/ink_controller.dart';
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
  const AskPage({super.key, this.initialQuestion});

  /// 从别的入口带着问题进来；为空时显示说明和示例。
  final String? initialQuestion;

  @override
  ConsumerState<AskPage> createState() => _AskPageState();
}

class _AskPageState extends ConsumerState<AskPage> {
  /// 当前会话：换一个问题就是新的会话，旧的对话不再保留。
  ({String sessionId, String question})? _start;
  late final InkController _ink = InkController();
  bool _scratchOpen = false;
  final _input = TextEditingController();
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    final question = widget.initialQuestion?.trim();
    if (question != null && question.isNotEmpty) {
      _start = (sessionId: newId(), question: question);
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
    final store = ref.read(tutorSessionRepositoryProvider);
    final analytics = ref.read(analyticsProvider);
    analytics.track('ask_handoff', {'kind': 'tutor'});
    final session = await store.create(problem);
    if (!mounted) return;
    unawaited(context.push(AppRoutes.tutor(session.id)));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final start = _start;
    final back = AppStudyHeaderButton(
      label: l10n.commonBack,
      icon: AppIcons.arrowBack,
      iconOnly: true,
      onPressed: _exit,
    );

    if (start == null) {
      return AppStudyLayout(
        backgroundColor: AppPalette.brand,
        title: Text(l10n.askTitle),
        leading: back,
        body: _Intro(input: _input, focus: _focus, onAsk: _ask),
      );
    }

    final provider = askControllerProvider(start);
    final vm = ref.watch(provider);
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
            message: l10n.errorMessage(vm.error!),
            actionLabel: l10n.commonRetry,
            onAction: ref.read(provider.notifier).retry,
          ),
        if (completed)
          Padding(
            padding: const EdgeInsets.all(AppSpacing.l),
            child: _NewQuestionBar(input: _input, focus: _focus, onAsk: _ask),
          )
        else
          TutorInputBar(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.l,
              AppSpacing.l,
              AppSpacing.l,
              0,
            ),
            awaiting: vm.responding
                ? const AwaitingInput()
                : session?.awaiting ?? const AwaitingInput(),
            hint: const HintState(available: false),
            responding: vm.responding,
            onStop: ref.read(provider.notifier).stop,
            showHint: false,
            quickReplies: [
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
      turns: session?.turns ?? const [],
      statusText: vm.statusText,
      activities: vm.activities,
      responding: vm.responding,
      bottomPadding: AppSizes.fabClearance,
    );

    return TutorBlockActions(
      onNextStep: _onNextStep,
      child: ScratchpadLayer(
        controller: _ink,
        open: _scratchOpen,
        onOpenChanged: (open) => setState(() => _scratchOpen = open),
        margin: const EdgeInsets.all(AppSpacing.l),
        child: AppStudyLayout(
          backgroundColor: AppPalette.brand,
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
          child: AppTutorSurface(
            blackOverlay: true,
            child: AppTextField(
              controller: input,
              focusNode: focus,
              textInputAction: TextInputAction.send,
              onSubmitted: onAsk,
              hint: l10n.askInputHint,
            ),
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
