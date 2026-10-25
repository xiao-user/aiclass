import 'dart:async';
import 'dart:math' as math;

import '../../../../shared/domain/problem.dart';
import '../../../tutor/domain/tutor_block.dart';
import '../../../tutor/domain/tutor_protocol.dart';
import '../../domain/ask_models.dart';
import '../../domain/ask_repository.dart';

/// 模拟输出的节奏。测试里用 [AskTiming.instant]。
class AskTiming {
  const AskTiming({
    this.thinking = const Duration(milliseconds: 350),
    this.tick = const Duration(milliseconds: 20),
    this.charsPerTick = 4,
    this.blockGap = const Duration(milliseconds: 120),
  });

  static const instant = AskTiming(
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

/// 模拟答疑服务：示例问题按脚本走，事件和网关同一套（ai-protocol.md 4.12）。
///
/// 三个示例问题各有一条完整的路（追问 → 小题 → 讲解 → 下一步）；打出一道具体的题会转讲题，
/// 「第几题怎么做」请他拍下来；其他问题给一句通用的回答。真实模型怎么走由网关的 Agent 决定，
/// 这里只是离线演示。
class MockAskRepository implements AskRepository {
  MockAskRepository({this._timing = const AskTiming()});

  @override
  Future<bool> restore({
    required String sessionId,
    required String question,
    required AskContext context,
    required List<StudentInput> history,
  }) async {
    if (_engines.containsKey(sessionId)) return !_engines[sessionId]!._closed;
    final engine = MockAskEngine(
      sessionId: sessionId,
      question: question,
      context: context,
      timing: _timing,
    );
    engine.planStart();
    for (var i = 0; i < history.length; i++) {
      final input = history[i];
      if (i == 0 && input is TextInput && input.text == question) continue;
      engine.plan(input);
    }
    _engines[sessionId] = engine;
    return !engine._closed;
  }

  final AskTiming _timing;
  final Map<String, MockAskEngine> _engines = {};
  final Map<String, List<TutorEvent>> _openings = {};
  final Map<String, ({StudentInput input, List<TutorEvent> events})>
  _committed = {};

  /// 每个会话还没完整发出的一轮，以及丢弃它的方法（ai-protocol.md 4.8）。
  final Map<String, ({String turnId, void Function() discard})> _pending = {};

  @override
  Stream<TutorEvent> startSession({
    required String sessionId,
    required String question,
    required AskContext context,
  }) async* {
    final saved = _openings[sessionId];
    if (saved != null) {
      yield* Stream.fromIterable(saved);
      return;
    }
    final engine = _engines[sessionId] ??= MockAskEngine(
      sessionId: sessionId,
      question: question,
      context: context,
      timing: _timing,
    );
    final events = <TutorEvent>[];
    await for (final event in _stream(engine.planStart())) {
      events.add(event);
      if (event is TurnCompleted) _openings[sessionId] = List.of(events);
      yield event;
    }
  }

  @override
  Stream<TutorEvent> sendInput({
    required String sessionId,
    required StudentInput input,
    String? eventId,
  }) async* {
    final key = eventId == null ? null : '$sessionId/$eventId';
    final saved = key == null ? null : _committed[key];
    if (saved != null) {
      if (saved.input != input) {
        yield const TutorEvent.error(
          code: 'event_conflict',
          message: 'input event conflict',
        );
      } else {
        yield* Stream.fromIterable(saved.events);
      }
      return;
    }
    final engine = _engines[sessionId];
    if (engine == null) {
      yield const TutorEvent.error(
        code: 'session_not_found',
        message: 'mock session is not loaded',
      );
      return;
    }
    // 上一轮没发完就来了新输入：上一轮不生效
    _discardPending(sessionId);
    final discard = engine.checkpoint();
    final plan = engine.plan(input);
    _pending[sessionId] = (turnId: plan.turnId, discard: discard);
    final events = <TutorEvent>[];
    await for (final event in _stream(plan)) {
      events.add(event);
      if (event is TurnCompleted &&
          _pending[sessionId]?.turnId == plan.turnId) {
        _pending.remove(sessionId);
        if (key != null) {
          _committed[key] = (input: input, events: List.of(events));
        }
      }
      yield event;
    }
  }

  @override
  Future<void> cancel(String sessionId) async => _discardPending(sessionId);

  void _discardPending(String sessionId) =>
      _pending.remove(sessionId)?.discard();

  Stream<TutorEvent> _stream(AskPlan plan) async* {
    final activity = TutorActivity(
      id: '${plan.turnId}-local',
      skill: 'ask.turn',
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
    await _wait(_timing.thinking);
    yield TutorEvent.status(
      turnId: plan.turnId,
      text: '',
      activity: activity.copyWith(state: 'completed'),
    );
    for (final block in plan.blocks) {
      final text = switch (block) {
        TextBlock(:final markdown) => markdown,
        QuestionBlock(:final markdown) => markdown,
        FeedbackBlock(:final markdown) => markdown,
        _ => null,
      };
      if (text == null) {
        await _wait(_timing.blockGap);
        yield TutorEvent.blockCompleted(turnId: plan.turnId, block: block);
        continue;
      }
      yield TutorEvent.blockStarted(
        turnId: plan.turnId,
        blockId: block.id,
        blockType: switch (block) {
          QuestionBlock() => 'question',
          FeedbackBlock() => 'feedback',
          _ => 'text',
        },
        tone: block is FeedbackBlock ? block.tone : null,
      );
      for (var i = 0; i < text.length; i += _timing.charsPerTick) {
        await _wait(_timing.tick);
        yield TutorEvent.blockDelta(
          turnId: plan.turnId,
          blockId: block.id,
          delta: text.substring(
            i,
            math.min(i + _timing.charsPerTick, text.length),
          ),
        );
      }
      yield TutorEvent.blockCompleted(turnId: plan.turnId, block: block);
    }
    yield TutorEvent.turnCompleted(
      turnId: plan.turnId,
      phase: plan.phase,
      awaiting: plan.awaiting,
      // 答疑页不显示提示按钮（ai-protocol.md 4.12）
      hint: const HintState(available: false),
    );
  }

  static Future<void> _wait(Duration d) =>
      d == Duration.zero ? Future<void>.value() : Future<void>.delayed(d);
}

/// 一轮的计划：先同步算出要说什么（并推进状态），再按节奏流式发出。
class AskPlan {
  const AskPlan({
    required this.turnId,
    required this.blocks,
    required this.phase,
    required this.awaiting,
    required this.status,
  });

  final String turnId;
  final List<TutorBlock> blocks;
  final TutorPhase phase;
  final AwaitingInput awaiting;
  final String status;
}

enum _Topic { negative, fraction, formula, equation, capture, generic }

/// 脚本状态机：问题决定走哪条路，之后按学生的回答一步步往下。
class MockAskEngine {
  MockAskEngine({
    required this.sessionId,
    required this.question,
    required this.context,
    this.timing = const AskTiming(),
  });

  final String sessionId;
  final String question;
  final AskContext context;
  final AskTiming timing;

  late final _Topic _topic = _detect(question);
  int _stage = 0;
  int _turns = 0;
  int _turnCounter = 0;
  int _blockCounter = 0;
  bool _closed = false;

  /// 被打断的一轮不生效：回到发出去之前的状态。
  void Function() checkpoint() {
    final stage = _stage;
    final turns = _turns;
    final closed = _closed;
    return () {
      _stage = stage;
      _turns = turns;
      _closed = closed;
    };
  }

  AskPlan planStart() {
    _turns += 1;
    if (context.selection != null) {
      return _plan([
        _text(
          '这是圈选问 AI 的演示。你圈出的画面已保留，可以重新圈选或继续输入问题。'
          '当前使用模拟服务，不会识别任意图片；连接真实 AI 网关后会针对圈内内容回应。',
        ),
      ], const AwaitingInput(kind: AwaitingKind.text));
    }
    return switch (_topic) {
      _Topic.negative => _startNegative(),
      _Topic.fraction => _startFraction(),
      _Topic.formula => _startFormula(),
      _Topic.equation => _handoff(),
      _Topic.capture => _capture(),
      _Topic.generic => _plan([
        _text(
          '这个我还得想想怎么讲。可以换个说法，或者问得更具体一点，'
          '比如「为什么负负得正」「完全平方公式是怎么来的」。',
        ),
      ], const AwaitingInput(kind: AwaitingKind.text)),
    };
  }

  AskPlan plan(StudentInput input) {
    _turns += 1;
    if (_closed) {
      return _plan([
        _text('这个问题先聊到这。点「问新问题」，可以接着问。'),
      ], const AwaitingInput(kind: AwaitingKind.text));
    }
    if (input is CommandInput) {
      return switch (input.command) {
        TutorCommand.dontUnderstand || TutorCommand.rephrase => _explainAgain(),
        _ => _plan([
          _text('好。想再确认一下，就点卡片去练一组；想问别的，点「问新问题」。'),
        ], const AwaitingInput(kind: AwaitingKind.text)),
      };
    }
    return switch (_topic) {
      _Topic.negative => _answerNegative(input),
      _Topic.fraction => _answerFraction(input),
      _Topic.formula => _answerFormula(input),
      _Topic.equation || _Topic.capture => _plan([
        _text('这道题用讲题一步一步做，你自己把它做出来。'),
      ], const AwaitingInput(kind: AwaitingKind.text)),
      _Topic.generic => _plan([
        _text('你可以问一个具体一点的问题，比如「为什么负负得正」。'),
      ], const AwaitingInput(kind: AwaitingKind.text)),
    };
  }

  // ---------------------------------------------------------------- 为什么负负得正

  AskPlan _startNegative() {
    _stage = 1;
    return _plan(
      [_text('先确认一下你是在哪儿碰到「负负得正」的，我好讲到你卡住的地方。'), _question('你是在哪儿碰到「负负得正」的？')],
      const AwaitingInput(
        kind: AwaitingKind.choice,
        choices: [
          InputChoice(key: 'a', text: '算乘法时，不明白为什么结果是正的'),
          InputChoice(key: 'b', text: '做加减法时也这么用，结果常错'),
          InputChoice(key: 'c', text: '会用，就是想知道为什么'),
        ],
      ),
    );
  }

  AskPlan _answerNegative(StudentInput input) {
    if (_stage == 1) {
      final wrongAddition =
          input is ChoiceInput && input.key.toLowerCase() == 'b';
      if (wrongAddition) {
        _stage = 2;
        return _plan([
          _text(r'那我们先看加法：从 $-3$ 出发，再往左走 $5$ 格，到了哪里？'),
          _question(r'$(-3)+(-5)=$ ____'),
        ], const AwaitingInput(kind: AwaitingKind.number));
      }
      _stage = 3;
      return _plan([
        _text(
          r'看这一串：$3\times(-2)=-6$，$2\times(-2)=-4$，$1\times(-2)=-2$，'
          r'$0\times(-2)=0$。左边每次少 1，积每次大 2。',
        ),
        _question(r'照这个规律，$(-1)\times(-2)=$ ____'),
      ], const AwaitingInput(kind: AwaitingKind.number));
    }
    if (_stage == 2) {
      final correct = _said(input, '-8');
      _stage = 4;
      return _plan([
        _feedback(
          correct ? '对了！同号相加，符号不变、绝对值相加。' : r'还差一点。从 $-3$ 出发，往左走 $5$ 格——不是往右。',
          correct ? FeedbackTone.positive : FeedbackTone.corrective,
        ),
        _text(r'「负负得正」只说乘法和除法；加法看数轴，从 $-3$ 往左走 $5$ 格到 $-8$。再试一个：'),
        _question(r'$(-4)+(-2)=$ ____'),
      ], const AwaitingInput(kind: AwaitingKind.number));
    }
    if (_stage == 3) {
      final correct = _said(input, '2');
      _stage = 5;
      return _plan([
        _feedback(
          correct ? r'对了，是 $2$。' : r'再想想：左边每次少 1，积每次大 2。$0\times(-2)=0$，那 $(-1)\times(-2)$ 就是 $0$ 再大 2。',
          correct ? FeedbackTone.positive : FeedbackTone.corrective,
        ),
        _text(
          '所以「负负得正」不是硬规定：要让乘法的规律（还有分配律）继续成立，'
          '负数乘负数只能是正的。',
        ),
        _nextStep(
          action: NextStepAction.practiceKp,
          knowledgePointId: 'm7a-rational-ops',
          skillId: 'm7a-rational-ops.multiply-rational',
        ),
      ], const AwaitingInput(kind: AwaitingKind.text));
    }
    if (_stage == 4) {
      final correct = _said(input, '-6');
      _stage = 5;
      return _plan([
        _feedback(
          correct ? '对了！' : r'再看一次数轴：从 $-4$ 往左走 $2$ 格，到 $-6$。',
          correct ? FeedbackTone.positive : FeedbackTone.corrective,
        ),
        _text('记住两件事：同号相加，符号不变、绝对值相加；「负负得正」只管乘除。'),
        _nextStep(
          action: NextStepAction.practiceKp,
          knowledgePointId: 'm7a-rational-ops',
          skillId: 'm7a-rational-ops.add-rational',
        ),
      ], const AwaitingInput(kind: AwaitingKind.text));
    }
    return _wrapUp();
  }

  // ---------------------------------------------------------------- 分式方程

  AskPlan _startFraction() {
    _stage = 1;
    return _plan(
      [
        _text('问得很清楚。先确认一下你卡在哪一步——'),
        _question(r'解 $\frac{x}{x-1}-2=\frac{1}{x-1}$，两边同乘 $(x-1)$ 以后得到哪一个？'),
      ],
      const AwaitingInput(
        kind: AwaitingKind.choice,
        choices: [
          InputChoice(key: 'a', text: r'$x-2=1$'),
          InputChoice(key: 'b', text: r'$x-2(x-1)=1$'),
          InputChoice(key: 'c', text: r'$x-2x-2=1$'),
        ],
      ),
    );
  }

  AskPlan _answerFraction(StudentInput input) {
    if (_stage == 1) {
      final key = input is ChoiceInput ? input.key.toLowerCase() : '';
      if (key == 'b') {
        _stage = 2;
        return _plan(
          [
            _feedback(r'对，每一项都乘了 $(x-1)$。', FeedbackTone.positive),
            _text('去分母是每一项都乘最简公分母，不带分母的那一项最容易漏。再确认一件事：'),
            _question(r'解出来 $x=1$，代回原方程，这个解能用吗？'),
          ],
          const AwaitingInput(
            kind: AwaitingKind.choice,
            choices: [
              InputChoice(key: 'a', text: '能用'),
              InputChoice(key: 'b', text: '不能用，分母为 0'),
            ],
          ),
        );
      }
      final feedback = key == 'c'
          ? r'去括号时符号错了：$-2(x-1)=-2x+2$。'
          : r'$-2$ 这一项也要乘 $(x-1)$。';
      _stage = 3;
      return _plan([
        _feedback(feedback, FeedbackTone.corrective),
        _text('去分母时每一项都要乘最简公分母。你错题本里分式的题正好有这一类的。'),
        _nextStep(
          action: NextStepAction.openMistakes,
          knowledgePointId: 'm8a-fraction',
        ),
      ], const AwaitingInput(kind: AwaitingKind.text));
    }
    if (_stage == 2) {
      final key = input is ChoiceInput ? input.key.toLowerCase() : '';
      final correct = key == 'b' || _said(input, '不能用');
      _stage = 3;
      return _plan([
        _feedback(
          correct
              ? r'对，$x=1$ 会让分母为 0，是增根。'
              : r'代回分母看看：$x=1$ 时 $x-1=0$，分母不能为 0。',
          correct ? FeedbackTone.positive : FeedbackTone.corrective,
        ),
        _text('所以分式方程解完要代回分母看一眼：让分母为 0 的解要舍去。'),
        _nextStep(
          action: NextStepAction.openMistakes,
          knowledgePointId: 'm8a-fraction',
        ),
      ], const AwaitingInput(kind: AwaitingKind.text));
    }
    return _wrapUp();
  }

  // ---------------------------------------------------------------- 完全平方公式

  AskPlan _startFormula() {
    _stage = 1;
    return _plan(
      [
        _text(r'$(a+b)^2$ 不是 $a^2+b^2$：它是 $(a+b)(a+b)$，乘开以后中间还有两项。'),
        _question(r'$(x+3)^2$ 等于什么？'),
      ],
      const AwaitingInput(
        kind: AwaitingKind.choice,
        choices: [
          InputChoice(key: 'a', text: r'$x^2+9$'),
          InputChoice(key: 'b', text: r'$x^2+6x+9$'),
          InputChoice(key: 'c', text: r'$x^2+3x+9$'),
        ],
      ),
    );
  }

  AskPlan _answerFormula(StudentInput input) {
    if (_stage == 1) {
      final key = input is ChoiceInput ? input.key.toLowerCase() : '';
      final correct = key == 'b' || _said(input, 'x^2+6x+9');
      _stage = 3;
      return _plan([
        _feedback(
          correct ? '对了。' : r'把 $(x+3)(x+3)$ 乘开：$x^2+3x+3x+9$。',
          correct ? FeedbackTone.positive : FeedbackTone.corrective,
        ),
        _text(r'中间那一项是 $2\cdot x\cdot 3=6x$，少写它是最常见的错。'),
        _nextStep(
          action: NextStepAction.practiceKp,
          knowledgePointId: 'm8a-polynomial-mult',
          skillId: 'm8a-polynomial-mult.perfect-square-formula',
        ),
      ], const AwaitingInput(kind: AwaitingKind.text));
    }
    return _wrapUp();
  }

  // ---------------------------------------------------------------- 收尾、转讲题

  AskPlan _wrapUp() {
    _closed = true;
    return _plan([
      _text('这个问题先聊到这。卡片上是下一步；想问别的，点「问新问题」。'),
    ], const AwaitingInput(kind: AwaitingKind.text));
  }

  AskPlan _explainAgain() => _plan([
    _text(switch (_topic) {
      _Topic.negative =>
        r'换个说法：乘法可以看成「重复的加法」。$(-1)\times(-2)$ 的意思是'
            r'「减去 $-2$，减两次」——减去一个负数等于加上它，所以是 $+2$。',
      _Topic.fraction =>
        '换个说法：去分母时，方程两边的每一项都要乘同一个数，'
            '没有分母的那一项也不能漏。',
      _Topic.formula =>
        r'换个说法：$(x+3)^2$ 就是两个 $(x+3)$ 相乘，'
            '每一项都要和另一边的每一项乘一次。',
      _ => '换个说法：把问题说得再具体一点，比如你是在哪一道题、哪一步卡住的。',
    }),
  ], const AwaitingInput(kind: AwaitingKind.text));

  AskPlan _handoff() {
    _stage = 2;
    return _plan([
      _text('这是一道具体的题，我们用讲题一步一步做，你自己把它做出来。'),
      _nextStep(
        action: NextStepAction.startTutor,
        problem: Problem(
          id: 'ask-$sessionId-1',
          grade: context.grade,
          stem: question,
        ),
      ),
    ], const AwaitingInput(kind: AwaitingKind.text));
  }

  AskPlan _capture() {
    _stage = 2;
    return _plan([
      _text('这是一道具体的题。把它拍下来，我们用讲题一步一步做，你自己把它做出来。'),
      _nextStep(action: NextStepAction.capture),
    ], const AwaitingInput(kind: AwaitingKind.text));
  }

  // ---------------------------------------------------------------- 工具

  AskPlan _plan(List<TutorBlock> blocks, AwaitingInput awaiting) {
    if (_turns >= 20) _closed = true;
    return AskPlan(
      turnId: '$sessionId-t${++_turnCounter}',
      blocks: blocks,
      phase: _closed ? TutorPhase.completed : TutorPhase.strategy,
      awaiting: _closed
          ? const AwaitingInput(kind: AwaitingKind.text)
          : awaiting,
      status: '想想怎么讲',
    );
  }

  TutorBlock _text(String markdown) =>
      TutorBlock.text(id: 'b${++_blockCounter}', markdown: markdown);

  TutorBlock _question(String markdown) =>
      TutorBlock.question(id: 'b${++_blockCounter}', markdown: markdown);

  TutorBlock _feedback(String markdown, FeedbackTone tone) =>
      TutorBlock.feedback(
        id: 'b${++_blockCounter}',
        tone: tone,
        markdown: markdown,
      );

  TutorBlock _nextStep({
    required NextStepAction action,
    String? knowledgePointId,
    String? skillId,
    Problem? problem,
  }) => TutorBlock.nextStep(
    id: 'b${++_blockCounter}',
    action: action,
    knowledgePointId: knowledgePointId,
    skillId: skillId,
    problem: problem,
  );

  /// 学生打的数字或式子对不对（模拟服务只认脚本里的这一个答案）。
  static bool _said(StudentInput input, String expected) {
    final raw = switch (input) {
      TextInput(:final text) => text,
      NumberInput(:final value) => value,
      _ => '',
    };
    final said = raw
        .trim()
        .replaceAll(' ', '')
        .replaceAll('−', '-')
        .replaceAll('－', '-')
        .replaceAll(RegExp(r'[。．.]$'), '');
    if (said == expected) return true;
    final a = double.tryParse(said);
    final b = double.tryParse(expected);
    return a != null && b != null && (a - b).abs() < 1e-9;
  }

  static _Topic _detect(String question) {
    if (question.contains('负负得正')) return _Topic.negative;
    if (question.contains('分式方程')) return _Topic.fraction;
    if (question.contains('完全平方')) return _Topic.formula;
    // 打出了一道具体的题：式子里有等号，两边都有数或字母
    if (RegExp(r'[0-9a-zA-Z)]\s*[+\-*/=]\s*[0-9a-zA-Z(]').hasMatch(question) &&
        question.contains('=')) {
      return _Topic.equation;
    }
    if (RegExp(r'第\s*\d+\s*题').hasMatch(question) ||
        question.contains('这道题') ||
        question.contains('这题')) {
      return _Topic.capture;
    }
    return _Topic.generic;
  }
}
