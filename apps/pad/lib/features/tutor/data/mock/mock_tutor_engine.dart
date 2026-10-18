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
  bool _adaptiveTeaching = false;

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
        if (attempt.reportedCorrect != null) _wrongAttempts = 1;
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
    if (_completed) {
      // 结束之后再收到输入：阶段保持"已完成"，没有新的结果（与网关一致）。
      return _plan(
        status: '正在思考…',
        blocks: [_feedback(FeedbackTone.neutral, '这道题已经讲完啦。可以回到首页，再拍一道题试试。')],
        phase: TutorPhase.completed,
      );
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
            _feedback(
              FeedbackTone.neutral,
              judgment.feedback.isEmpty
                  ? '还不能确认这一步，请再说说你的想法。'
                  : judgment.feedback,
            ),
          ],
        );
      }
      if (judgment.verdict == OpenAnswerVerdict.correct) return _onCorrect();
    }
    if (!step.accept.canEvaluate(input)) {
      return _plan(
        status: '正在看你的回答…',
        blocks: [
          _feedback(FeedbackTone.neutral, switch (step.awaiting.kind) {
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
    }

    final targeted = _mistakeFor(step, input);
    _noteMisconception(targeted);
    final blocks = <Object>[
      if (judgment != null && judgment.feedback.isNotEmpty)
        _feedback(FeedbackTone.corrective, judgment.feedback)
      else if (targeted != null)
        _feedback(FeedbackTone.corrective, targeted.feedback)
      else if (step.onWrong.isNotEmpty)
        ...step.onWrong
      else
        _feedback(FeedbackTone.corrective, '还差一点，再检查一下这一步。'),
    ];

    if (_inVariant && _variantAttempts >= 2) {
      _variantCorrect = false;
      _variantAnswerCorrect = false;
      return _complete([
        ...blocks,
        ...script.variant!.solution,
        _feedback(FeedbackTone.neutral, '没关系，先看看这道同类题的讲解，之后再独立试一次。'),
      ]);
    }
    if (_attemptsInStep >= 2 && _hintLevel == 0) {
      blocks.add(_feedback(FeedbackTone.neutral, '卡住了也没关系，可以点下面的「给我提示」。'));
    }
    return _plan(status: '正在检查你的这一步…', blocks: blocks);
  }

  TurnPlan _onCorrect() {
    final step = _step;
    final blocks = <Object>[
      if (step.onCorrect.isNotEmpty)
        ...step.onCorrect
      else
        _feedback(FeedbackTone.positive, '对了！'),
    ];

    if (_inVariant) {
      _variantCorrect = _variantHintLevel < 3;
      _variantAnswerCorrect = true;
      return _complete([
        ...blocks,
        _feedback(FeedbackTone.positive, '同类题也做对了！'),
      ]);
    }
    if (!_passed.contains(step.id)) _passed = [..._passed, step.id];
    if (_stepIndex < script.steps.length - 1) {
      _stepIndex++;
      _resetStep();
      return _plan(status: '正在检查你的这一步…', blocks: [...blocks, ..._step.ask]);
    }

    _mainSolved = script.canSolve && step.phase == TutorPhase.answer;
    blocks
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
      return _plan(
        status: '正在思考…',
        blocks: [_feedback(FeedbackTone.neutral, _lockedMessage(state))],
      );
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
        blocks: [
          _feedback(FeedbackTone.neutral, '$refusal${_lockedMessage(state)}'),
        ],
      );
    }
    final hintPlan = _onHintRequest();
    return _plan(
      status: hintPlan.status,
      blocks: [
        _feedback(FeedbackTone.neutral, '$refusal先给你一个提示：'),
        ...hintPlan.blocks,
      ],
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
                  _feedback(
                    FeedbackTone.neutral,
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
          blocks: [
            _feedback(FeedbackTone.positive, '太好了！直接把你的最终答案告诉我，我来帮你检查。'),
            ..._step.ask,
          ],
        );
      case TutorCommand.skipVariant:
        if (!_inVariant) return _plan(status: '好的…', blocks: const []);
        _variantCorrect = null;
        return _complete([
          _feedback(FeedbackTone.neutral, '好的，今天先到这里。这道同类题之后再练。'),
        ]);
    }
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
    final passed = _passed;
    final misconceptionHits = _misconceptionHits;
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
      _passed = passed;
      _misconceptionHits = misconceptionHits;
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
        evidenceEligible: _mainSolved,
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
      ),
    );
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
            final Map<String, dynamic> json => TutorBlock.fromJson({
              ...json,
              'id': '$id-b${_blockCounter++}',
            }),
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

  Map<String, dynamic> _feedback(FeedbackTone tone, String markdown) => {
    'type': 'feedback',
    'tone': tone.name,
    'markdown': markdown,
  };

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
