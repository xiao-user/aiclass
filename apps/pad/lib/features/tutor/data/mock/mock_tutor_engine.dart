import 'dart:async';
import 'dart:math' as math;

import '../../../../core/utils/clock.dart';
import '../../../../shared/domain/problem.dart';
import '../../domain/hint_policy.dart';
import '../../domain/open_answer_judgment.dart';
import '../../domain/tutor_block.dart';
import '../../domain/tutor_protocol.dart';
import '../../domain/tutor_session.dart';
import 'answer_matcher.dart';
import 'tutor_script.dart';

/// 模拟流式输出的节奏。测试中使用 [MockTiming.instant]。
class MockTiming {
  const MockTiming({
    this.thinking = const Duration(milliseconds: 650),
    this.tick = const Duration(milliseconds: 28),
    this.charsPerTick = 3,
    this.blockGap = const Duration(milliseconds: 180),
  });

  static const instant = MockTiming(
    thinking: Duration.zero,
    tick: Duration.zero,
    charsPerTick: 1000,
    blockGap: Duration.zero,
  );

  final Duration thinking;
  final Duration tick;
  final int charsPerTick;
  final Duration blockGap;
}

/// 一轮回复的计划：先同步算出要说什么（并推进状态），再按节奏流式发出。
///
/// 这样恢复会话时可以只"重放"学生输入来还原状态，而不必真的等待输出。
class TurnPlan {
  const TurnPlan({
    required this.turnId,
    required this.blocks,
    required this.phase,
    required this.awaiting,
    required this.hint,
    required this.status,
    required this.progress,
    this.outcome,
  });

  final String turnId;
  final List<TutorBlock> blocks;
  final TutorPhase phase;
  final AwaitingInput awaiting;
  final HintState hint;
  final String status;
  final TutorProgress progress;
  final SessionOutcome? outcome;
}

/// 按脚本模拟"只引导、不给答案"的 AI 老师，行为与网关约定一致：
/// 提示阶梯按 [HintPolicy] 解锁；学生要答案时拒绝并给下一级提示；
/// 常见错误给针对性反馈；讲完给方法总结和变式题。
class MockTutorEngine {
  MockTutorEngine({
    required this.sessionId,
    required this.problem,
    required this.script,
    required this.policy,
    required this.clock,
    this.timing = const MockTiming(),
  }) : _stepStartedAt = clock.now();

  final String sessionId;
  final Problem problem;
  final TutorScript script;
  final HintPolicy policy;
  final Clock clock;
  final MockTiming timing;

  int _stepIndex = 0;
  bool _inVariant = false;
  bool _completed = false;
  int _turnCounter = 0;
  int _blockCounter = 0;

  /// 不算帮助的老师的话（[_say]）：建块前按 Map 对象记，建块后按块 id 记，记帮助时跳过。
  final _quiet = Expando<bool>();
  final _quietIds = <String>{};

  int _attemptsInStep = 0;
  int _attemptsSinceHint = 0;
  int _hintLevel = 0;
  DateTime? _lastHintAt;
  DateTime _stepStartedAt;

  int _hintsUsed = 0;
  int _maxHintLevel = 0;
  int _wrongAttempts = 0;
  int _variantAttempts = 0;
  int _variantHintLevel = 0;
  bool? _variantCorrect;
  bool? _variantAnswerCorrect;
  int _variantHintsUsed = 0;
  bool _mainSolved = false;

  /// 解出原题时拼的那句收尾的话（方法卡前的文字块 + 结果的 recap，同一句）。
  String? _recap;
  bool _adaptiveTeaching = false;
  bool _helpKnown = true;
  final _sentHelp =
      <String, ({bool variant, int level, int step, bool hintRequest})>{};
  int _initialHelp = 0;

  void markHelpUnknown() => _helpKnown = false;

  void _retainSentHelp() {
    final main = _sentHelp.values.where((e) => !e.variant);
    final variant = _sentHelp.values.where((e) => e.variant);
    _hintsUsed = math.max(_hintsUsed, _initialHelp + main.length);
    _variantHintsUsed = math.max(_variantHintsUsed, variant.length);
    for (final e in _sentHelp.values) {
      if (e.variant) {
        _variantHintLevel = math.max(_variantHintLevel, e.level);
      } else {
        _maxHintLevel = math.max(_maxHintLevel, e.level);
      }
      if (e.hintRequest && e.variant == _inVariant && e.step == _stepIndex) {
        _hintLevel = math.max(_hintLevel, e.level);
      }
    }
  }

  /// 卡住了怎么办（与网关一致，docs/product/features/tutor.md）：连续答错几次（答对清零）、
  /// 上次询问时累计答错几次、现在摆着的是不是那道询问、完整讲解是不是已经给过。
  int _consecutiveWrong = 0;
  int _wrongAtCheckIn = 0;
  bool _checkInPending = false;
  bool _fullSolutionShown = false;

  /// 做对过的脚本步骤（按先后）；讲题进度只看它，不看当前在哪个阶段。
  List<String> _passed = const [];

  /// 错答命中过的误解（误解库的编号，按先后，可重复）；结束时的诊断从这里来。
  List<String> _misconceptionHits = const [];

  /// 学生做对了几个脚本步骤（与网关一致，ai-protocol.md 4.3）；原题做对就是全部，哪怕中间没逐步做。
  TutorProgress get progress {
    final total = math.max(script.steps.length, 1);
    if (_mainSolved) return TutorProgress(done: total, total: total);
    final done = script.steps.where((s) => _passed.contains(s.id)).length;
    return TutorProgress(done: done, total: total);
  }

  ScriptStep get _step =>
      _inVariant ? script.variant!.step : script.steps[_stepIndex];

  /// 模拟模式只能选择已有审核资源；不声称运行模型策略或生成新题。
  void configureTeaching(TutorContext context) {
    _adaptiveTeaching = context.teachingPolicyVersion > 0;
    if (!_adaptiveTeaching || !script.canSolve) return;
    final attempt = context.initialAttempt;
    _hintsUsed = math.max(context.practiceHintsUsed, attempt?.hintsUsed ?? 0);
    _maxHintLevel = _hintsUsed;
    _initialHelp = _hintsUsed;
    StudentInput? input;
    if (attempt != null) {
      input = switch (attempt.kind) {
        'choice' => StudentInput.choice(key: attempt.value),
        'number' => StudentInput.number(value: attempt.value),
        _ => StudentInput.text(text: attempt.value),
      };
      final last = script.steps.last;
      final accept = last.accept;
      if (accept.canEvaluate(input) &&
          accept is! AnyAnswer &&
          accept is! TextAnswer) {
        if (accept.matches(input)) {
          _stepIndex = script.steps.length - 1;
          return;
        }
        if (attempt.reportedCorrect != null) {
          _wrongAttempts = 1;
          _consecutiveWrong = 1;
        }
        // 与网关一致：练习里的错答按原题最终一问的常见错误找误解
        _noteMisconception(_mistakeFor(last, input));
      }
    }
    if (input != null) {
      final matching = script.steps.indexWhere(
        (step) => step.mistakes.any((m) => m.match.matches(input!)),
      );
      if (matching >= 0) {
        _stepIndex = matching;
        return;
      }
    }
    final first = script.steps.indexWhere(
      (step) => step.phase != TutorPhase.understand,
    );
    if (first >= 0) _stepIndex = first;
  }

  TurnPlan planStart() =>
      _plan(status: '正在看题…', blocks: [...script.intro, ..._step.ask]);

  TurnPlan plan(StudentInput input, {OpenAnswerJudgment? judgment}) {
    // 看板书不是讲题里的一次输入：不改任何教学状态，也不受“询问中”“已完成”的影响
    if (input case CommandInput(command: TutorCommand.showExplanation)) {
      return _onShowExplanation();
    }
    if (_completed) {
      // 结束之后再收到输入：阶段保持"已完成"，没有新的结果（与网关一致）。
      return _plan(
        status: '正在思考…',
        blocks: [_say('这道题已经讲完啦。可以回到首页，再拍一道题试试。')],
        phase: TutorPhase.completed,
      );
    }
    if (_checkInPending) {
      final offered = _checkInChoices().map((c) => c.key);
      if (input case ChoiceInput(:final key) when offered.contains(key)) {
        return _onCheckIn(key);
      }
      _checkInPending = false; // 没选询问的选项而是继续做：当作「我再试试」，这个输入照常处理
    }
    return switch (input) {
      HintRequestInput() => _onHintRequest(),
      CommandInput(:final command) => _onCommand(command),
      TextInput(:final text) when _asksForAnswer(text) => _onAnswerRequested(),
      NumberInput(:final value) when _asksForAnswer(value) =>
        _onAnswerRequested(),
      _ => _onAnswer(input, judgment),
    };
  }

  Stream<TutorEvent> stream(TurnPlan plan) async* {
    final activity = TutorActivity(
      id: '${plan.turnId}-local',
      skill: 'tutor.local',
      operation: 'prepare',
      state: 'running',
    );
    yield TutorEvent.status(
      turnId: plan.turnId,
      text: plan.status,
      activity: activity,
    );
    yield TutorEvent.turnStarted(
      turnId: plan.turnId,
      phase: plan.phase,
      status: plan.status,
    );
    await _wait(timing.thinking);
    yield TutorEvent.status(
      turnId: plan.turnId,
      text: '',
      activity: activity.copyWith(state: 'completed'),
    );
    for (final block in plan.blocks) {
      final level = block is HintBlock
          ? block.level
          : block is BeatBlock && !_completed
          ? 4
          : block is FeedbackBlock && block.tone == FeedbackTone.corrective ||
                block is TextBlock &&
                    !_quietIds.contains(block.id) &&
                    plan.turnId != '$sessionId-t1' &&
                    !_mainSolved &&
                    !_completed
          ? 1
          : 0;
      if (level > 0) {
        _sentHelp.putIfAbsent(
          block.id,
          () => (
            variant: _inVariant,
            level: level,
            step: _stepIndex,
            hintRequest: block is HintBlock,
          ),
        );
        _retainSentHelp();
      }
      final text = _streamableText(block);
      if (text == null) {
        await _wait(timing.blockGap);
        yield TutorEvent.blockCompleted(turnId: plan.turnId, block: block);
        continue;
      }
      yield TutorEvent.blockStarted(
        turnId: plan.turnId,
        blockId: block.id,
        blockType: switch (block) {
          QuestionBlock() => 'question',
          HintBlock() => 'hint',
          FeedbackBlock() => 'feedback',
          _ => 'text',
        },
        level: block is HintBlock ? block.level : null,
        tone: block is FeedbackBlock ? block.tone : null,
      );
      for (var i = 0; i < text.length; i += timing.charsPerTick) {
        await _wait(timing.tick);
        yield TutorEvent.blockDelta(
          turnId: plan.turnId,
          blockId: block.id,
          delta: text.substring(
            i,
            math.min(i + timing.charsPerTick, text.length),
          ),
        );
      }
      yield TutorEvent.blockCompleted(turnId: plan.turnId, block: block);
    }
    yield TutorEvent.turnCompleted(
      turnId: plan.turnId,
      phase: plan.phase,
      awaiting: plan.awaiting,
      hint: plan.hint,
      progress: plan.progress,
      outcome: plan.outcome,
    );
  }

  // ---------------------------------------------------------------- 各类输入

  TurnPlan _onAnswer(StudentInput input, OpenAnswerJudgment? judgment) {
    final step = _step;
    if (_inVariant && script.variantAnswerStatus != 'verified') {
      _variantCorrect = null;
      _variantAnswerCorrect = null;
      return _complete([_say('这道同类题的答案还不能确认，这次先不判分，之后请老师核对。')]);
    }
    if (script.canSolve &&
        !_inVariant &&
        step.phase == TutorPhase.answer &&
        script.answerStatus != 'verified') {
      return _plan(
        status: '正在核对…',
        blocks: [_say('这道题的答案还不能确认，可以先讨论思路；最终结果建议请老师核对。')],
      );
    }
    if (step.accept is! AnyAnswer && step.accept is! TextAnswer) {
      judgment = null;
    }
    if (script.canSolve && step.accept is AnyAnswer && judgment == null) {
      judgment = const OpenAnswerJudgment(
        OpenAnswerVerdict.uncertain,
        feedback: '模拟模式不能确认这一步的自由回答，请用示例题的选项或数字继续。',
      );
    }
    if (judgment != null) {
      if (judgment.confidence < 0.7 ||
          judgment.verdict == OpenAnswerVerdict.uncertain ||
          judgment.verdict == OpenAnswerVerdict.offTopic) {
        return _plan(
          status: '正在看你的回答…',
          blocks: [
            _say(
              judgment.feedback.isEmpty
                  ? '还不能确认这一步，请再说说你的想法。'
                  : judgment.feedback,
            ),
          ],
        );
      }
      // 读出来的判定（相当于网关里 Agent 读学生的话）：不标对错，只回应
      if (judgment.verdict == OpenAnswerVerdict.correct) {
        return _onCorrect(asserted: false);
      }
    }
    if (!step.accept.canEvaluate(input)) {
      return _plan(
        status: '正在看你的回答…',
        blocks: [
          _say(switch (step.awaiting.kind) {
            AwaitingKind.number => '我没太看懂。这一步只需要输入一个数，比如 96 或 3/4。',
            AwaitingKind.choice => '点下面的一个选项来回答就可以。',
            _ => '可以再说具体一点吗？',
          }),
        ],
      );
    }
    if (judgment == null && step.accept.matches(input)) return _onCorrect();

    _attemptsInStep++;
    _attemptsSinceHint++;
    if (_inVariant) {
      _variantAttempts++;
    } else {
      _wrongAttempts++;
      _consecutiveWrong++;
    }

    final targeted = _mistakeFor(step, input);
    _noteMisconception(targeted);
    // 和网关一样：程序判出的错标在作答上（读出来的判定不标），针对这个错法的话是老师的话
    final blocks = <Object>[
      if (judgment == null) _verdict(AnswerVerdict.incorrect),
      if (judgment != null && judgment.feedback.isNotEmpty)
        _correction(judgment.feedback)
      else if (targeted != null)
        _correction(targeted.feedback)
      else if (step.onWrong.isNotEmpty)
        ..._spoken(step.onWrong, corrective: true)
      else
        _correction('还差一点，再检查一下这一步。'),
    ];

    if (_inVariant && _variantAttempts >= 2) {
      _variantCorrect = false;
      _variantAnswerCorrect = false;
      return _complete([
        ...blocks,
        ...script.variant!.solution,
        _say('没关系，先看看这道同类题的讲解，之后再独立试一次。'),
      ]);
    }
    if (!_inVariant && _stuck) return _askCheckIn(blocks);
    if (_attemptsInStep >= 2 && _hintLevel == 0) {
      blocks.add(_say('卡住了也没关系，可以点下面的「给我提示」。'));
    }
    return _plan(status: '正在检查你的这一步…', blocks: blocks);
  }

  // ---------------------------------------------------------------- 卡住了怎么办

  static const _stuckLimit = 5;
  static const _retry = 'retry';
  static const _explain = 'explain';
  static const _stop = 'stop';

  /// 连续答错到了上限，而且距上次询问又答错了这么多次：停下来问他。
  bool get _stuck =>
      _consecutiveWrong >= _stuckLimit &&
      _wrongAttempts - _wrongAtCheckIn >= _stuckLimit;

  /// 完整讲解（第 4 级提示）进选项的条件：连续答错数达到家长设的"先试几次"，没给过。
  bool get _canExplain =>
      !_fullSolutionShown &&
      _consecutiveWrong >= policy.attemptsRequiredForFullSolution;

  List<InputChoice> _checkInChoices() => [
    const InputChoice(key: _retry, text: '我再试试'),
    if (_canExplain) const InputChoice(key: _explain, text: '看这道题的完整讲解'),
    const InputChoice(key: _stop, text: '今天先到这里'),
  ];

  TurnPlan _askCheckIn(List<Object> prelude) {
    _checkInPending = true;
    _wrongAtCheckIn = _wrongAttempts;
    return _plan(
      status: '正在思考…',
      blocks: [
        ...prelude,
        {'type': 'text', 'markdown': '连着几次都没对，这道题确实不好做，别着急，我们先停一下。'},
        {'type': 'question', 'markdown': '你想怎么办？'},
      ],
      awaiting: AwaitingInput(
        kind: AwaitingKind.choice,
        choices: _checkInChoices(),
      ),
    );
  }

  TurnPlan _onCheckIn(String key) {
    _checkInPending = false;
    switch (key) {
      case _stop:
        final summary = script.summary;
        return _complete([
          _say('好的，今天先到这里。这道题的答案和方法放在下面，过几天再回来看，会比今天顺。'),
          if (summary.finalAnswer != null)
            {'type': 'text', 'markdown': '这道题的答案：${summary.finalAnswer}'},
          ...summary.extra,
          {'type': 'summary', 'title': summary.title, 'points': summary.points},
        ]);
      case _explain:
        // 直接给原题最终核对的完整讲解（第 4 级提示），回到最终核对，答案仍要他自己写
        _stepIndex = script.steps.length - 1;
        _resetStep();
        _hintLevel = HintPolicy.maxLevel;
        _lastHintAt = clock.now();
        _hintsUsed++;
        _maxHintLevel = HintPolicy.maxLevel;
        _fullSolutionShown = true;
        final hints = _step.hints;
        return _plan(
          status: '正在准备讲解…',
          blocks: [
            _say('好的，这道题的完整讲解放在下面。看完以后，请你把答案自己写出来：'),
            {
              'type': 'hint',
              'level': HintPolicy.maxLevel,
              'markdown': hints.isEmpty
                  ? '想一想这一步和题目里哪个条件有关。'
                  : hints[math.min(HintPolicy.maxLevel, hints.length) - 1],
            },
            ..._step.ask,
          ],
        );
      default:
        return _onCommand(TutorCommand.rephrase);
    }
  }

  /// [asserted]：程序判出来的（标对勾、放声音）；读出来的判定（开放回答）不标，只回应。
  TurnPlan _onCorrect({bool asserted = true}) {
    final step = _step;
    // 和网关一样：对勾标在作答上，回应答对的话是老师的话，不算帮助
    final blocks = <Object>[
      if (asserted) _verdict(AnswerVerdict.correct),
      if (step.onCorrect.isNotEmpty)
        ..._spoken(step.onCorrect, corrective: false)
      else if (!_inVariant)
        _say('对了！'),
    ];

    if (_inVariant) {
      _variantCorrect = _variantHintLevel < 3;
      _variantAnswerCorrect = true;
      return _complete([...blocks, _say('同类题也做对了！')]);
    }
    _consecutiveWrong = 0;
    if (!_passed.contains(step.id)) _passed = [..._passed, step.id];
    if (_stepIndex < script.steps.length - 1) {
      _stepIndex++;
      _resetStep();
      return _plan(status: '正在检查你的这一步…', blocks: [...blocks, ..._step.ask]);
    }

    _mainSolved = script.canSolve && step.phase == TutorPhase.answer;
    // 和网关一样：收尾的话在方法卡前面，同一句随结果进错题本（ai-protocol.md 4.7 recap）
    _recap = _mainSolved ? _closingWords() : null;
    blocks
      ..addAll([
        if (_recap case final recap?) {'type': 'text', 'markdown': recap},
      ])
      ..addAll(script.summary.extra)
      ..add({
        'type': 'summary',
        'title': script.summary.title,
        'points': script.summary.points,
      });
    final variant = script.variant;
    if (variant == null) return _complete(blocks);

    _inVariant = true;
    _resetStep();
    return _plan(
      status: '正在准备同类题…',
      blocks: [
        ...blocks,
        {'type': 'variant', 'problem': variant.problem.toJson()},
        ...variant.step.ask,
      ],
    );
  }

  TurnPlan _onHintRequest() {
    final state = _hintState();
    if (!state.available) {
      return _plan(status: '正在思考…', blocks: [_say(_lockedMessage(state))]);
    }
    _hintLevel = state.nextLevel;
    _attemptsSinceHint = 0;
    _lastHintAt = clock.now();
    if (_inVariant) {
      _variantHintsUsed++;
      _variantHintLevel = math.max(_variantHintLevel, _hintLevel);
    } else {
      _hintsUsed++;
      _maxHintLevel = math.max(_maxHintLevel, _hintLevel);
    }
    final hints = _step.hints;
    final text = hints.isEmpty
        ? '想一想这一步和题目里哪个条件有关。'
        : hints[math.min(_hintLevel, hints.length) - 1];
    return _plan(
      status: '正在准备提示…',
      blocks: [
        {'type': 'hint', 'level': _hintLevel, 'markdown': text},
      ],
    );
  }

  TurnPlan _onAnswerRequested() {
    final state = _hintState();
    const refusal = '我不会直接告诉你答案——自己做出来的，才真正记得住。';
    if (!state.available) {
      return _plan(
        status: '正在思考…',
        blocks: [_say('$refusal${_lockedMessage(state)}')],
      );
    }
    final hintPlan = _onHintRequest();
    return _plan(
      status: hintPlan.status,
      blocks: [_say('$refusal先给你一个提示：'), ...hintPlan.blocks],
      turnId: hintPlan.turnId,
    );
  }

  TurnPlan _onCommand(TutorCommand command) {
    switch (command) {
      case TutorCommand.dontUnderstand:
      case TutorCommand.rephrase:
        if (_step.rephrase.isNotEmpty) {
          return _plan(status: '换个说法…', blocks: _step.rephrase);
        }
        return _hintState().available
            ? _onHintRequest()
            : _plan(
                status: '换个说法…',
                blocks: [
                  _say(
                    _step.hints.isEmpty
                        ? '我们再读一遍题目，找找关键条件。'
                        : '换个角度想：${_step.hints.first}',
                  ),
                ],
              );
      case TutorCommand.iSolvedIt:
        if (!_inVariant && _stepIndex < script.steps.length - 1) {
          _stepIndex = script.steps.length - 1;
          _resetStep();
        }
        return _plan(
          status: '好的…',
          blocks: [_say('太好了！直接把你的最终答案告诉我，我来帮你检查。'), ..._step.ask],
        );
      case TutorCommand.skipVariant:
        if (!_inVariant) return _plan(status: '好的…', blocks: const []);
        _variantCorrect = null;
        return _complete([_say('好的，今天先到这里。这道同类题之后再练。')]);
      case TutorCommand.showExplanation:
        return _onShowExplanation();
    }
  }

  /// 可从题目直接看板书，不把观看行为算作作答或完成。
  /// 模拟服务没有模型：脚本里写了板就照着放，没写就用和网关降级一样的朴素板。
  TurnPlan _onShowExplanation() {
    const status = '正在备课板书…';
    final beats = script.explanation ?? _explanationBeats();
    return _plan(
      status: status,
      blocks: beats.isEmpty
          ? [_feedback(FeedbackTone.neutral, '这道题的完整讲解暂时没准备好。')]
          : [
              for (final beat in beats) {'type': 'beat', ...beat},
            ],
      phase: _completed ? TutorPhase.completed : null,
    );
  }

  /// 降级的板（和网关 `fallback_beats` 一样）：每一问一张解题卡，完整解答按句拆成拍，最后是结论。
  List<Map<String, dynamic>> _explanationBeats() {
    if (!script.canSolve) return const [];
    // 自适应教学补的核对问（verify-original）是 answer 阶段，但没有解答可讲，不进板
    final finals = script.steps.where(
      (s) => s.phase == TutorPhase.answer && s.id != 'verify-original',
    );
    if (finals.isEmpty) return const [];
    final beats = <Map<String, dynamic>>[];
    var number = 0;
    for (final step in [
      ...script.steps.where((s) => s.phase != TutorPhase.answer),
      ...finals,
    ]) {
      final solution = step.hints.isNotEmpty
          ? step.hints.last
          : _textOf(step.onCorrect);
      final pieces = _pieces(solution);
      if (pieces.isEmpty) continue;
      number++;
      for (var j = 0; j < pieces.length; j++) {
        final line = 'f$number-$j';
        beats.add({
          'say': pieces[j],
          'acts': [
            if (j == 0)
              {
                'do': 'card',
                'card': 'f$number',
                'kind': 'step',
                'title': '第 $number 步',
              },
            {'do': 'write', 'line': line, 'kind': 'text', 'content': pieces[j]},
            {'do': 'highlight', 'line': line},
          ],
        });
      }
    }
    final answer = script.summary.finalAnswer;
    if (beats.length > _maxBeats - 1) {
      beats.removeRange(_maxBeats - 1, beats.length);
    }
    if (answer != null && answer.isNotEmpty) {
      beats.add({
        'say': answer.length <= 60 ? '所以，$answer。' : '所以，最终的答案就在这一行。',
        'acts': [
          {'do': 'card', 'card': 'end-c', 'kind': 'result', 'title': '结论'},
          {'do': 'write', 'line': 'end-l', 'kind': 'text', 'content': answer},
          {'do': 'circle', 'line': 'end-l'},
        ],
      });
    }
    return beats;
  }

  static const _maxBeats = 24;
  static const _maxSay = 90;
  static final _sentence = RegExp(r'[^。；！？\n]+[。；！？]?');

  static String _textOf(List<Map<String, dynamic>> blocks) => blocks
      .map((b) => b['markdown'])
      .whereType<String>()
      .where((text) => text.isNotEmpty)
      .join('\n')
      .trim();

  /// 一段解答拆成一拍一句；太长的句子在逗号处再拆，实在没有逗号就整句留着（和网关 `_pieces` 一样）。
  static List<String> _pieces(String text) {
    final out = <String>[];
    for (final found in _sentence.allMatches(text)) {
      var sentence = found.group(0)!.trim();
      while (sentence.length > _maxSay) {
        final cut = math.max(
          sentence.lastIndexOf('，', _maxSay - 1),
          sentence.lastIndexOf(',', _maxSay - 1),
        );
        if (cut <= 0) break;
        out.add(sentence.substring(0, cut + 1));
        sentence = sentence.substring(cut + 1).trim();
      }
      if (sentence.isNotEmpty) out.add(sentence);
    }
    return out;
  }

  /// 记下当前的教学状态，返回把状态恢复到此刻的函数。
  /// 用于丢弃没有完整发出的一轮（ai-protocol.md 4.8）；轮次和内容块的编号不回退，保证不重复。
  void Function() checkpoint() {
    final stepIndex = _stepIndex;
    final inVariant = _inVariant;
    final completed = _completed;
    final attemptsInStep = _attemptsInStep;
    final attemptsSinceHint = _attemptsSinceHint;
    final hintLevel = _hintLevel;
    final lastHintAt = _lastHintAt;
    final stepStartedAt = _stepStartedAt;
    final hintsUsed = _hintsUsed;
    final maxHintLevel = _maxHintLevel;
    final wrongAttempts = _wrongAttempts;
    final variantAttempts = _variantAttempts;
    final variantHintLevel = _variantHintLevel;
    final variantCorrect = _variantCorrect;
    final variantAnswerCorrect = _variantAnswerCorrect;
    final variantHintsUsed = _variantHintsUsed;
    final mainSolved = _mainSolved;
    final recap = _recap;
    final passed = _passed;
    final misconceptionHits = _misconceptionHits;
    final consecutiveWrong = _consecutiveWrong;
    final wrongAtCheckIn = _wrongAtCheckIn;
    final checkInPending = _checkInPending;
    final fullSolutionShown = _fullSolutionShown;
    return () {
      _stepIndex = stepIndex;
      _inVariant = inVariant;
      _completed = completed;
      _attemptsInStep = attemptsInStep;
      _attemptsSinceHint = attemptsSinceHint;
      _hintLevel = hintLevel;
      _lastHintAt = lastHintAt;
      _stepStartedAt = stepStartedAt;
      _hintsUsed = hintsUsed;
      _maxHintLevel = maxHintLevel;
      _wrongAttempts = wrongAttempts;
      _variantAttempts = variantAttempts;
      _variantHintLevel = variantHintLevel;
      _variantCorrect = variantCorrect;
      _variantAnswerCorrect = variantAnswerCorrect;
      _variantHintsUsed = variantHintsUsed;
      _mainSolved = mainSolved;
      _recap = recap;
      _passed = passed;
      _misconceptionHits = misconceptionHits;
      _consecutiveWrong = consecutiveWrong;
      _wrongAtCheckIn = wrongAtCheckIn;
      _checkInPending = checkInPending;
      _fullSolutionShown = fullSolutionShown;
      _retainSentHelp();
    };
  }

  // ---------------------------------------------------------------- 内部工具

  HintState _hintState() => policy.evaluate(
    usedLevel: _hintLevel,
    attemptsInStep: _attemptsInStep,
    attemptsSinceLastHint: _attemptsSinceHint,
    sinceLastHint: clock.now().difference(_lastHintAt ?? _stepStartedAt),
  );

  String _lockedMessage(HintState state) => switch (state.lockedReason) {
    HintLockReason.needAttempts =>
      '完整讲解要在你自己尝试 ${policy.attemptsRequiredForFullSolution} 次之后才能看，'
          '还差 ${state.attemptsNeeded ?? 1} 次。错了也没关系，先试试看！',
    HintLockReason.maxReached => '提示已经全部给你了。照着讲解，把这一步的答案写出来吧！',
    _ => '先按刚才的提示试一试，写下你的想法，再来拿下一个提示。',
  };

  void _resetStep() {
    _attemptsInStep = 0;
    _attemptsSinceHint = 0;
    _hintLevel = 0;
    _lastHintAt = null;
    _stepStartedAt = clock.now();
  }

  ScriptMistake? _mistakeFor(ScriptStep step, StudentInput input) =>
      step.mistakes.where((m) => m.match.matches(input)).firstOrNull;

  void _noteMisconception(ScriptMistake? mistake) {
    final id = mistake?.misconception;
    if (script.misconception(id) == null) return;
    _misconceptionHits = [..._misconceptionHits, id!];
  }

  /// 这次讲题里有证据的误解（与网关 `misconception_found` 一致，模拟服务没有 Agent 的确认）：
  /// 错答命中次数最多的那条，一样多取先出现的。
  ScriptMisconception? _foundMisconception() {
    String? best;
    var bestCount = 0;
    for (final id in _misconceptionHits) {
      final count = _misconceptionHits.where((hit) => hit == id).length;
      if (count > bestCount) {
        best = id;
        bestCount = count;
      }
    }
    return script.misconception(best);
  }

  TurnPlan _complete(List<Object> blocks) {
    _completed = true;
    final struggled = _wrongAttempts > 0 || _maxHintLevel >= 3;
    // 只有答错过或看过 L3 以上提示才给诊断；错因用它的类别（ai-protocol.md 4.7）
    final found = struggled ? _foundMisconception() : null;
    return _plan(
      status: '正在总结…',
      blocks: blocks,
      phase: TutorPhase.completed,
      awaiting: const AwaitingInput(),
      outcome: SessionOutcome(
        solved: _mainSolved,
        // 与网关一致：解出了，或答错过（没解出来又一次都没试的说明不了什么）
        evidenceEligible:
            script.answerStatus == 'verified' &&
            (_mainSolved || _wrongAttempts > 0),
        independenceEligible:
            _helpKnown &&
            script.answerStatus == 'verified' &&
            _mainSolved &&
            _maxHintLevel == 0 &&
            _wrongAttempts == 0,
        answerStatus: script.answerStatus,
        answerSource: 'demo_script',
        hintsUsed: _hintsUsed,
        maxHintLevel: _maxHintLevel,
        wrongAttempts: _wrongAttempts,
        variantCorrect: _variantCorrect,
        variantOutcome: _variantOutcome(),
        finalAnswer: script.summary.finalAnswer,
        methodPoints: script.summary.points,
        knowledgePointIds: problem.knowledgePointIds,
        suggestedErrorCause:
            found?.cause ??
            (struggled && !_adaptiveTeaching
                ? script.summary.suggestedErrorCause
                : null),
        diagnosis: found?.description,
        // 网关收尾时从这道题的章级知识点里选；模拟服务按脚本里写好的代表细则给
        focusSkill: found == null ? null : script.focusSkill,
        recap: _mainSolved ? _recap : null,
      ),
    );
  }

  /// 收尾的话：网关由模型按这次真实的作答写；模拟服务不调用模型，按固定模板拼一句——
  /// 做成了什么、在哪里绕了一下（命中的误解）、下次能用的一个做法（方法卡第一条）。
  String _closingWords() {
    final found = _foundMisconception();
    final struggled = _wrongAttempts > 0 || _maxHintLevel >= 3;
    final opening = found != null
        ? '这次你做出来了，中间一度${found.description}。'
        : struggled
        ? '这次你做出来了，中间绕了一下。'
        : '这次你思路清楚，顺利做出来了。';
    final point = script.summary.points.firstOrNull?.replaceAll('**', '');
    return point == null || point.trim().isEmpty
        ? opening
        : '$opening下次记住：$point';
  }

  VariantOutcome? _variantOutcome() {
    final variant = script.variant;
    if (!_inVariant || variant == null) return null;
    final answer = variant.step.accept;
    final label = switch (answer) {
      NumberAnswer(:final value) =>
        value == value.roundToDouble()
            ? value.toInt().toString()
            : value.toString(),
      ChoiceAnswer(:final keys) =>
        variant.step.awaiting.choices
            .where((c) => keys.contains(c.key.toLowerCase()))
            .map((c) => '${c.key.toUpperCase()}. ${c.text}')
            .join('；'),
      TextAnswer(:final accepted) => accepted.join('；'),
      _ => null,
    };
    final points = [
      for (final b in variant.solution)
        ...((b['items'] as List<dynamic>?) ?? const []).cast<String>(),
    ];
    return VariantOutcome(
      problem: variant.problem,
      correct: _variantAnswerCorrect,
      hintsUsed: _variantHintsUsed,
      maxHintLevel: _variantHintLevel,
      wrongAttempts: _variantAttempts,
      evidenceEligible: script.variantAnswerStatus == 'verified',
      independenceEligible:
          _helpKnown &&
          script.variantAnswerStatus == 'verified' &&
          _variantAnswerCorrect == true &&
          _variantHintLevel == 0 &&
          _variantAttempts == 0,
      answerStatus: script.variantAnswerStatus,
      finalAnswer: label,
      methodPoints: points.isEmpty ? script.summary.points : points,
    );
  }

  /// [blocks] 中可以是脚本里的 JSON，也可以是已构造好的 [TutorBlock]。
  TurnPlan _plan({
    required String status,
    required List<Object> blocks,
    TutorPhase? phase,
    AwaitingInput? awaiting,
    SessionOutcome? outcome,
    String? turnId,
  }) {
    final id = turnId ?? '$sessionId-t${++_turnCounter}';
    return TurnPlan(
      turnId: id,
      status: status,
      blocks: [
        for (final block in blocks)
          switch (block) {
            final TutorBlock b => b,
            final Map<String, dynamic> json => _built(
              json,
              '$id-b${_blockCounter++}',
            ),
            _ => throw ArgumentError.value(block, 'block'),
          },
      ],
      phase: phase ?? (_inVariant ? TutorPhase.variant : _step.phase),
      awaiting:
          awaiting ?? (_completed ? const AwaitingInput() : _step.awaiting),
      hint: _completed
          ? const HintState(
              available: false,
              lockedReason: HintLockReason.maxReached,
            )
          : _hintState(),
      progress: progress,
      outcome: outcome,
    );
  }

  /// 反馈卡片：讲题对话里不再用（和网关一样，2026-11-05），只留给板书页的提示。
  Map<String, dynamic> _feedback(FeedbackTone tone, String markdown) => {
    'type': 'feedback',
    'tone': tone.name,
    'markdown': markdown,
  };

  /// 程序写的一句固定话，或回应答对的话：老师的话（不画成卡片），和网关一样不算帮助
  /// （原来是中性 / 答对的反馈卡片，也不算）。按 Map 对象记下，建块时换成块 id。
  Map<String, dynamic> _say(String markdown) {
    final json = <String, dynamic>{'type': 'text', 'markdown': markdown};
    _quiet[json] = true;
    return json;
  }

  /// 纠错的话（针对这个错法的那句）：老师的话，和网关一样按帮助记账（原来的纠错反馈卡片也算）。
  Map<String, dynamic> _correction(String markdown) => {
    'type': 'text',
    'markdown': markdown,
  };

  /// 程序判出的对错：画在学生这次作答上、放声音，不进对话。示例脚本是写好的，算能断言。
  Map<String, dynamic> _verdict(AnswerVerdict verdict) => {
    'type': 'verdict',
    'verdict': verdict.name,
  };

  /// 脚本里写好的话（on_correct / on_wrong 存成反馈块）作为老师的话说出来。
  List<Map<String, dynamic>> _spoken(
    List<Map<String, dynamic>> blocks, {
    required bool corrective,
  }) => [
    for (final block in blocks)
      if (block['type'] == 'feedback')
        corrective
            ? _correction('${block['markdown']}')
            : _say('${block['markdown']}')
      else
        block,
  ];

  TutorBlock _built(Map<String, dynamic> json, String id) {
    if (_quiet[json] == true) _quietIds.add(id);
    return TutorBlock.fromJson({...json, 'id': id});
  }

  static bool _asksForAnswer(String text) =>
      text.contains('答案') &&
      (text.contains('告诉') || text.contains('直接') || text.contains('给我'));

  static String? _streamableText(TutorBlock block) => switch (block) {
    TextBlock(:final markdown) ||
    QuestionBlock(:final markdown) ||
    HintBlock(:final markdown) ||
    FeedbackBlock(:final markdown) => markdown,
    _ => null,
  };

  static Future<void> _wait(Duration d) =>
      d == Duration.zero ? Future<void>.value() : Future<void>.delayed(d);
}
