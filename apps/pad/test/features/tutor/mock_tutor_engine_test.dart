import 'package:aiclass_pad/features/tutor/data/mock/mock_tutor_engine.dart';
import 'package:aiclass_pad/features/tutor/data/mock/tutor_script.dart';
import 'package:aiclass_pad/features/tutor/domain/explain_board.dart';
import 'package:aiclass_pad/features/tutor/domain/hint_policy.dart';
import 'package:aiclass_pad/features/tutor/domain/turn_assembler.dart';
import 'package:aiclass_pad/features/tutor/domain/tutor_block.dart';
import 'package:aiclass_pad/features/tutor/domain/tutor_protocol.dart';
import 'package:aiclass_pad/features/tutor/domain/tutor_session.dart';
import 'package:aiclass_pad/shared/demo/demo_content.dart';
import 'package:aiclass_pad/shared/domain/enums.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers.dart';

void main() {
  late DemoContent demo;
  late FakeClock clock;

  setUpAll(() => demo = loadDemoContent());
  setUp(() => clock = FakeClock(DateTime(2026, 9, 29, 20)));

  MockTutorEngine engineFor(
    String problemId, {
    HintStrictness strictness = HintStrictness.standard,
  }) {
    final item = demo.byId(problemId)!;
    return MockTutorEngine(
      sessionId: 'session',
      problem: item.problem,
      script: TutorScript.fromJson(item.script),
      policy: HintPolicy(strictness),
      clock: clock,
      timing: MockTiming.instant,
    );
  }

  const choiceA = StudentInput.choice(key: 'a');
  const choiceB = StudentInput.choice(key: 'b');
  StudentInput number(String v) => StudentInput.number(value: v);
  const hint = StudentInput.hintRequest(level: 0);

  String textOf(TutorBlock block) => switch (block) {
    TextBlock(:final markdown) ||
    QuestionBlock(:final markdown) ||
    HintBlock(:final markdown) ||
    FeedbackBlock(:final markdown) => markdown,
    _ => '',
  };

  test('所有示例脚本都能解析，开场回合包含提问并等待输入', () {
    for (final item in demo.problems) {
      final plan = engineFor(item.problem.id).planStart();
      expect(
        plan.blocks.whereType<QuestionBlock>(),
        isNotEmpty,
        reason: item.problem.id,
      );
      expect(
        plan.awaiting.kind,
        isNot(AwaitingKind.none),
        reason: item.problem.id,
      );
      expect(plan.hint.available, isTrue);
    }
  });

  test('一路答对：主线 → 方法总结 → 变式题 → 独立完成', () {
    final engine = engineFor('demo-discount')..planStart();
    expect(engine.plan(choiceB).phase, TutorPhase.strategy);
    expect(engine.plan(number('96')).phase, TutorPhase.solve);
    expect(engine.plan(choiceA).phase, TutorPhase.answer);

    final toVariant = engine.plan(number('120元'));
    expect(toVariant.phase, TutorPhase.variant);
    expect(toVariant.blocks.whereType<SummaryBlock>(), hasLength(1));
    expect(toVariant.blocks.whereType<VariantBlock>(), hasLength(1));
    // 和网关一样：收尾的话是方法卡前面的文字块
    final summaryAt = toVariant.blocks.indexWhere((b) => b is SummaryBlock);
    final closing = toVariant.blocks[summaryAt - 1];
    expect(closing, isA<TextBlock>());

    final done = engine.plan(number('200'));
    expect(done.phase, TutorPhase.completed);
    final outcome = done.outcome!;
    expect(outcome.independent, isTrue);
    expect(outcome.variantCorrect, isTrue);
    expect(outcome.wrongAttempts, 0);
    expect(outcome.finalAnswer, isNotEmpty);
    expect(outcome.suggestedErrorCause, isNull, reason: '没有出错就不给错因');
    expect(outcome.diagnosis, isNull, reason: '没有出错就没有诊断');
    // 讲完时的点评：就是学生在方法卡前面看到的那一句（ai-protocol.md 4.7 recap）
    expect(outcome.recap, textOf(closing));
    expect(outcome.recap, startsWith('这次你思路清楚'));
  });

  group('诊断（outcome.diagnosis，与网关一样从误解库来）', () {
    /// demo-discount 按顺序答完：[wrongInS2] 是第二步里先答错的几次，之后全部答对、变式也对。
    SessionOutcome finishDiscount(
      MockTutorEngine engine, {
      List<String> wrongInS2 = const [],
      void Function()? beforeCorrectS2,
    }) {
      engine
        ..planStart()
        ..plan(choiceB);
      for (final value in wrongInS2) {
        engine.plan(number(value));
      }
      beforeCorrectS2?.call();
      for (final input in [number('96'), choiceA, number('120')]) {
        engine.plan(input);
      }
      return engine.plan(number('200')).outcome!;
    }

    test('答错命中常见错误：讲完给出那条误解，错因用它的类别', () {
      final outcome = finishDiscount(
        engineFor('demo-discount'),
        wrongInS2: ['64'],
      );
      expect(outcome.wrongAttempts, 1);
      expect(outcome.diagnosis, '把八折用在了进价上');
      expect(outcome.focusSkill, 'm7a-linear-eq-app.sales-profit');
      expect(
        outcome.suggestedErrorCause,
        ErrorCause.concept,
        reason: '脚本总结里的错因是 method，命中误解时用误解的类别',
      );
      // 收尾的话点出那条误解（模拟服务按固定模板拼）
      expect(outcome.recap, contains('把八折用在了进价上'));
    });

    test('答错但不是常见错误：不编造诊断，也不给细则', () {
      final outcome = finishDiscount(
        engineFor('demo-discount'),
        wrongInS2: ['50'],
      );
      expect(outcome.wrongAttempts, 1);
      expect(outcome.diagnosis, isNull);
      expect(outcome.focusSkill, isNull);
      expect(outcome.suggestedErrorCause, ErrorCause.method);
      expect(outcome.recap, startsWith('这次你做出来了，中间绕了一下。'));
    });

    test('命中几条：取次数最多的，一样多取先出现的', () {
      expect(
        finishDiscount(
          engineFor('demo-discount'),
          wrongInS2: ['64', '16'],
        ).diagnosis,
        '把八折用在了进价上',
      );
      final most = finishDiscount(
        engineFor('demo-discount'),
        wrongInS2: ['64', '16', '16'],
      );
      expect(most.diagnosis, '把利润当成了售价');
      expect(most.suggestedErrorCause, ErrorCause.misread);
    });

    test('被打断的一轮不算：命中的误解也回到这一轮之前', () {
      final engine = engineFor('demo-discount');
      final outcome = finishDiscount(
        engine,
        wrongInS2: ['50'],
        beforeCorrectS2: () {
          final restore = engine.checkpoint();
          engine.plan(number('64'));
          restore();
        },
      );
      expect(outcome.wrongAttempts, 1);
      expect(outcome.diagnosis, isNull);
    });

    test('从练习进来的错答：按原题最终一问的常见错误记下误解', () {
      final engine = engineFor('demo-discount')
        ..configureTeaching(
          const TutorContext(
            grade: Grade.grade7,
            textbook: TextbookEdition.pep,
            hintStrictness: HintStrictness.standard,
            teachingPolicyVersion: 1,
            initialAttempt: TutorInitialAttempt(
              kind: 'number',
              value: '76.8',
              reportedCorrect: false,
            ),
          ),
        )
        ..planStart()
        ..plan(number('120'));
      final outcome = engine.plan(number('200')).outcome!;
      expect(outcome.wrongAttempts, 1);
      expect(outcome.diagnosis, '把售价和标价的关系弄反了，用 96×0.8 去算标价');
      expect(outcome.suggestedErrorCause, ErrorCause.method);
    });

    test('示例脚本：主线每个常见错误都指向误解库里的一条，改写成自适应脚本也保留', () {
      for (final item in demo.problems) {
        final script = TutorScript.fromJson(item.script);
        expect(script.misconceptions, isNotEmpty, reason: item.problem.id);
        for (final step in script.steps) {
          for (final mistake in step.mistakes) {
            expect(
              script.misconception(mistake.misconception),
              isNotNull,
              reason: '${item.problem.id} ${step.id} ${mistake.feedback}',
            );
          }
        }
        expect(
          script.forAdaptiveTeaching().misconceptions,
          script.misconceptions,
          reason: item.problem.id,
        );
      }
    });
  });

  test('结束之后再收到输入：阶段保持已完成，没有新的结果', () {
    final engine = engineFor('demo-discount')..planStart();
    for (final input in [choiceB, number('96'), choiceA, number('120元')]) {
      engine.plan(input);
    }
    expect(engine.plan(number('200')).outcome, isNotNull);

    final late = engine.plan(number('1'));
    expect(late.phase, TutorPhase.completed);
    expect(late.outcome, isNull);
    expect(late.awaiting.kind, AwaitingKind.none);
    expect(late.blocks.map(textOf).join(), contains('讲完'));
  });

  group('卡住了怎么办（与网关一致：连续答错 5 次停下来问他）', () {
    /// demo-discount 的第一问答案是 B，连续答错 [times] 次；返回最后一轮。
    TurnPlan stuckAfter(MockTutorEngine engine, int times) {
      late TurnPlan plan;
      for (var i = 0; i < times; i++) {
        plan = engine.plan(choiceA);
      }
      return plan;
    }

    List<String> keysOf(TurnPlan plan) => [
      for (final c in plan.awaiting.choices) c.key,
    ];

    test('第 5 次答错出询问：一句话 + 三选一；前 4 次没有', () {
      final engine = engineFor('demo-discount')..planStart();
      final fourth = stuckAfter(engine, 4);
      expect(
        fourth.awaiting.choices.map((c) => c.key),
        isNot(contains('stop')),
      );
      final fifth = engine.plan(choiceA);
      // 对错标在作答上 + 针对这个错法的话（老师的话）+ 停下来的那句 + 三选一（和网关一样）
      expect(fifth.blocks.map((b) => b.runtimeType.toString()), [
        'VerdictBlock',
        'TextBlock',
        'TextBlock',
        'QuestionBlock',
      ]);
      expect(textOf(fifth.blocks[2]), contains('先停一下'));
      expect(fifth.awaiting.kind, AwaitingKind.choice);
      expect(keysOf(fifth), ['retry', 'explain', 'stop']);
      expect(
        [for (final c in fifth.awaiting.choices) c.text],
        ['我再试试', '看这道题的完整讲解', '今天先到这里'],
      );
      expect(fifth.phase, TutorPhase.understand, reason: '阶段沿用现在这一问的');
    });

    test('答对一次就清零：零散的错不触发', () {
      final engine = engineFor('demo-discount')..planStart();
      stuckAfter(engine, 4);
      engine.plan(choiceB); // 第一问答对，进入第二问（数值 96）；连续答错清零
      for (var i = 0; i < 4; i++) {
        final plan = engine.plan(number('50'));
        expect(keysOf(plan), isEmpty, reason: '第 ${i + 1} 次：第二问是填数，不是询问');
        expect(plan.awaiting.kind, AwaitingKind.number);
      }
    });

    test('「我再试试」：照常接着做；再连续答错 5 次才再问', () {
      final engine = engineFor('demo-discount')..planStart();
      stuckAfter(engine, 5);
      final retry = engine.plan(const StudentInput.choice(key: 'retry'));
      expect(retry.awaiting.kind, AwaitingKind.choice);
      expect(keysOf(retry), isNot(contains('stop')), reason: '回到第一问的选项');
      expect(
        stuckAfter(engine, 4).awaiting.choices.map((c) => c.key),
        isNot(contains('stop')),
      );
      expect(keysOf(engine.plan(choiceA)), ['retry', 'explain', 'stop']);
    });

    test('不选而是直接做：当作再试试，这个输入照常处理', () {
      final engine = engineFor('demo-discount')..planStart();
      stuckAfter(engine, 5);
      final plan = engine.plan(choiceB);
      expect(plan.phase, TutorPhase.strategy, reason: '答对了第一问，进入下一问');
      // 询问已经过去了：再发"今天先到这里"不会被当成对询问的回答
      expect(
        engine.plan(const StudentInput.choice(key: 'stop')).phase,
        isNot(TutorPhase.completed),
      );
    });

    test('「看完整讲解」：第 4 级提示 + 回到最终核对；算一次帮助；之后不再给这个选项', () {
      final engine = engineFor('demo-discount')..planStart();
      stuckAfter(engine, 5);
      final explain = engine.plan(const StudentInput.choice(key: 'explain'));
      expect(explain.blocks.whereType<HintBlock>().single.level, 4);
      expect(explain.blocks.whereType<QuestionBlock>(), hasLength(1));
      expect(explain.phase, TutorPhase.answer);
      expect(explain.hint.available, isFalse);
      expect(explain.hint.usedLevel, 4);
      // 再连续答错 5 次：询问里没有"看完整讲解"
      late TurnPlan again;
      for (var i = 0; i < 5; i++) {
        again = engine.plan(number('1'));
      }
      expect(keysOf(again), ['retry', 'stop']);
      final done = engine.plan(const StudentInput.choice(key: 'stop')).outcome!;
      expect(done.maxHintLevel, 4);
      expect(done.hintsUsed, 1);
    });

    test('「今天先到这里」：没解出来也结束，给答案和方法卡，答错过算证据', () {
      final engine = engineFor('demo-discount')..planStart();
      stuckAfter(engine, 5);
      final stop = engine.plan(const StudentInput.choice(key: 'stop'));
      expect(stop.phase, TutorPhase.completed);
      expect(stop.awaiting.kind, AwaitingKind.none);
      expect(stop.blocks.whereType<SummaryBlock>(), hasLength(1));
      expect(stop.blocks.whereType<VariantBlock>(), isEmpty);
      expect(textOf(stop.blocks[1]), startsWith('这道题的答案：'));
      final outcome = stop.outcome!;
      expect(outcome.solved, isFalse);
      expect(outcome.evidenceEligible, isTrue);
      expect(outcome.wrongAttempts, 5);
      expect(outcome.finalAnswer, isNotEmpty);
      expect(outcome.variantOutcome, isNull);
      expect(outcome.recap, isNull, reason: '没解出就没有收尾的话');
    });

    test('被打断的一轮不算：连续答错和询问都回到这一轮之前', () {
      final engine = engineFor('demo-discount')..planStart();
      stuckAfter(engine, 4);
      final restore = engine.checkpoint();
      final asked = engine.plan(choiceA);
      expect(keysOf(asked), contains('stop'));
      restore();
      final again = engine.plan(choiceA);
      expect(keysOf(again), contains('stop'), reason: '回到第 4 次之后，再答错一次才是第 5 次');
      restore();
      final retried = engine.plan(choiceB);
      expect(retried.phase, TutorPhase.strategy);
    });

    test('被打断的一轮不算：摆着的询问也回来', () {
      final engine = engineFor('demo-discount')..planStart();
      stuckAfter(engine, 5);
      final restore = engine.checkpoint(); // 询问摆着
      engine.plan(choiceB); // 他没选而是继续做：询问到此为止
      restore(); // 这一轮被打断，不生效
      final stop = engine.plan(const StudentInput.choice(key: 'stop'));
      expect(stop.phase, TutorPhase.completed);
    });

    test('从练习进来的错答也算连续答错：再答错 4 次就出询问', () {
      final engine = engineFor('demo-discount')
        ..configureTeaching(
          const TutorContext(
            grade: Grade.grade7,
            textbook: TextbookEdition.pep,
            hintStrictness: HintStrictness.standard,
            teachingPolicyVersion: 1,
            initialAttempt: TutorInitialAttempt(
              kind: 'number',
              value: '76.8',
              reportedCorrect: false,
            ),
          ),
        )
        ..planStart();
      late TurnPlan plan;
      for (var i = 0; i < 4; i++) {
        plan = engine.plan(number('1'));
      }
      expect(keysOf(plan), contains('stop'));
    });
  });

  test('常见错误给出针对性反馈，停留在当前这一步', () {
    final engine = engineFor('demo-discount')
      ..planStart()
      ..plan(choiceB);
    final plan = engine.plan(number('64'));
    // 错标在作答上（放轻的那一声），针对性的话是老师的话，不是反馈卡片
    expect(
      (plan.blocks.first as VerdictBlock).verdict,
      AnswerVerdict.incorrect,
    );
    expect(plan.blocks.whereType<FeedbackBlock>(), isEmpty);
    expect(plan.blocks.whereType<TextBlock>().first.markdown, contains('八折'));
    expect(plan.awaiting.kind, AwaitingKind.number);
  });

  test('提示阶梯：L2 要先尝试；学生要答案时拒绝并给出提示', () {
    final engine = engineFor('demo-discount')..planStart();

    final first = engine.plan(hint);
    expect(first.blocks.single, isA<HintBlock>());
    expect((first.blocks.single as HintBlock).level, 1);
    expect(first.hint.available, isFalse);

    final locked = engine.plan(hint);
    expect(locked.blocks.single, isA<TextBlock>()); // 程序写的固定话：老师的话

    engine.plan(choiceA); // 尝试一次（答错）
    final second = engine.plan(hint);
    expect((second.blocks.single as HintBlock).level, 2);

    engine.plan(const StudentInput.choice(key: 'c'));
    final asked = engine.plan(const StudentInput.text(text: '直接告诉我答案吧'));
    expect(textOf(asked.blocks.first), contains('不会直接告诉你答案'));
    expect(asked.blocks.whereType<HintBlock>().single.level, 3);
  });

  test('停留超过 60 秒后，下一级提示自动解锁', () {
    final engine = engineFor('demo-discount')
      ..planStart()
      ..plan(hint);
    expect(engine.plan(hint).blocks.single, isA<TextBlock>());
    clock.advance(const Duration(seconds: 61));
    expect(engine.plan(hint).blocks.single, isA<HintBlock>());
  });

  test('用到 L3 提示后不再算独立完成，并给出错因', () {
    final engine =
        engineFor('demo-discount', strictness: HintStrictness.lenient)
          ..planStart()
          ..plan(hint)
          ..plan(hint)
          ..plan(hint)
          ..plan(choiceB)
          ..plan(number('96'))
          ..plan(choiceA)
          ..plan(number('120'));
    final outcome = engine.plan(number('200')).outcome!;
    expect(outcome.maxHintLevel, 3);
    expect(outcome.independent, isFalse);
    expect(outcome.suggestedErrorCause, ErrorCause.method);
  });

  test('变式题连错两次：展示讲解并结束，记为未通过', () {
    final engine = engineFor('demo-quadratic')..planStart();
    for (final input in [
      choiceA,
      number('2'),
      number('-1'),
      choiceA,
      number('1'),
      number('3'),
    ]) {
      engine.plan(input);
    }
    engine.plan(number('5'));
    final done = engine.plan(number('7'));
    expect(done.outcome!.variantCorrect, isFalse);
    expect(done.blocks.whereType<StepsBlock>(), isNotEmpty);
  });

  test('「我已经做出来了」直接跳到最后一步', () {
    final engine = engineFor('demo-right-triangle')..planStart();
    final jumped = engine.plan(
      const StudentInput.command(command: TutorCommand.iSolvedIt),
    );
    expect(jumped.phase, TutorPhase.answer);
    expect(engine.plan(number('24/5')).phase, TutorPhase.variant);
  });

  test('流式事件经 TurnAssembler 还原后与计划内容一致', () async {
    final engine = engineFor('demo-right-triangle');
    final plan = engine.planStart();
    final events = await engine.stream(plan).toList();
    final session = events.fold(
      TutorSession(
        id: 'session',
        problem: engine.problem,
        startedAt: clock.now(),
      ),
      (s, e) => TurnAssembler.apply(s, e, clock.now()),
    );
    final blocks = session.turns.single.blocks;
    expect(
      blocks.map((b) => b.runtimeType),
      plan.blocks.map((b) => b.runtimeType),
    );
    expect(blocks.map(textOf), plan.blocks.map(textOf));
    expect(session.awaiting, plan.awaiting);
    expect(session.isStreaming, isFalse);
  });
  test('模拟读题收尾不冒充原题已解出', () {
    final item = demo.problems.first;
    final engine = MockTutorEngine(
      sessionId: 'generic',
      problem: item.problem,
      script: TutorScript.generic(),
      policy: const HintPolicy(HintStrictness.standard),
      clock: clock,
    );
    final outcome = engine
        .plan(const StudentInput.text(text: '随便说一句'))
        .outcome!;
    expect(outcome.solved, isFalse);
    expect(outcome.evidenceEligible, isFalse);
    expect(outcome.independent, isFalse);
  });

  test('模拟选择题接受输入字母，变式结果独立返回', () {
    final engine = engineFor('demo-discount')..planStart();
    expect(
      engine.plan(const StudentInput.text(text: 'B')).phase,
      TutorPhase.strategy,
    );
    engine.plan(number('96'));
    engine.plan(choiceA);
    engine.plan(number('120'));
    engine.plan(number('999'));
    final outcome = engine.plan(number('998')).outcome!;
    expect(outcome.wrongAttempts, 0);
    expect(outcome.variantOutcome!.wrongAttempts, 2);
    expect(outcome.variantOutcome!.correct, isFalse);
    expect(outcome.variantOutcome!.finalAnswer, '200');
  });

  group('板书讲解（show_explanation，与网关降级的板同一种结构）', () {
    const show = StudentInput.command(command: TutorCommand.showExplanation);

    MockTutorEngine finishedDiscount({bool handWritten = false}) {
      final item = demo.byId('demo-discount')!;
      final engine = MockTutorEngine(
        sessionId: 'session',
        problem: item.problem,
        // 示例题自带一份手写的板；不带的就是和网关降级一样的朴素板
        script: TutorScript.fromJson({
          for (final entry in item.script.entries)
            if (handWritten || entry.key != 'explain') entry.key: entry.value,
        }),
        policy: const HintPolicy(HintStrictness.standard),
        clock: clock,
        timing: MockTiming.instant,
      )..planStart();
      for (final input in [
        choiceB,
        number('96'),
        choiceA,
        number('120元'),
        number('200'),
      ]) {
        engine.plan(input);
      }
      return engine;
    }

    List<BeatBlock> beatsOf(TurnPlan plan) =>
        plan.blocks.whereType<BeatBlock>().toList();

    test('示例题 demo-discount 自带手写的板：有标注，每一拍合格', () {
      final beats = beatsOf(finishedDiscount(handWritten: true).plan(show));
      expect(beats, hasLength(7));
      expect(beats.last.say, '所以，标价是 120 元。');
      expect(beats.last.acts.last.act, BoardActKind.circle);
      final kinds = {
        for (final b in beats)
          for (final a in b.acts) a.act,
      };
      expect(
        kinds,
        containsAll([
          BoardActKind.card,
          BoardActKind.write,
          BoardActKind.highlight,
          BoardActKind.underline,
          BoardActKind.circle,
          BoardActKind.mark,
        ]),
      );
      // 题目上的标注和网关一样守规矩：原话在题干里只出现一次（模拟服务没有网关核对，手写时守住）
      final stem = demo.byId('demo-discount')!.problem.stem;
      for (final beat in beats) {
        for (final act in beat.acts.where((a) => a.act == BoardActKind.mark)) {
          final quote = act.quote!;
          expect(stem.indexOf(quote), greaterThanOrEqualTo(0), reason: quote);
          expect(stem.indexOf(quote), stem.lastIndexOf(quote), reason: quote);
        }
      }
      // 讲已知条件时标原话，不再抄一张「已知」卡
      final board = ExplainBoard.reduce(beats, beat: 999);
      expect(board.cards.map((c) => c.kind), [
        BoardCardKind.method,
        BoardCardKind.step,
        BoardCardKind.step,
        BoardCardKind.step,
        BoardCardKind.result,
      ]);
      expect(board.highlighted, 'l8');
      for (final beat in beats) {
        for (final act in beat.acts) {
          expect(act.at, inInclusiveRange(0, beat.say.runes.length));
        }
      }
    });

    test('没讲完也能看板书，不把观看当作答或完成', () {
      final engine = engineFor('demo-discount')..planStart();
      final gate = engine.plan(show);
      expect(gate.blocks, isNotEmpty);
      expect(gate.blocks.every((b) => b is BeatBlock), isTrue);
      expect(gate.outcome, isNull);
      expect(gate.phase, TutorPhase.understand, reason: '阶段沿用现在这一问的');
      expect(gate.awaiting.kind, AwaitingKind.choice);

      // 中间插了一次命令，后面的讲题和没插过的一模一样
      final plain = engineFor('demo-discount')..planStart();
      expect(
        engine.plan(choiceB).blocks.map(textOf),
        plain.plan(choiceB).blocks.map(textOf),
      );
      expect(engine.plan(number('96')).phase, plain.plan(number('96')).phase);
    });

    test('询问“卡住了”的时候要：不把询问吃掉', () {
      final engine = engineFor('demo-discount')..planStart();
      for (var i = 0; i < 5; i++) {
        engine.plan(choiceA);
      }
      final gate = engine.plan(show);
      expect(gate.blocks.every((b) => b is BeatBlock), isTrue);
      // 询问还在：选“今天先到这里”照常结束
      final stopped = engine.plan(const StudentInput.choice(key: 'stop'));
      expect(stopped.phase, TutorPhase.completed);
    });

    test('讲完以后要：只有 beat，阶段仍是已完成，没有新的结果', () {
      final plan = finishedDiscount().plan(show);
      expect(plan.blocks, isNotEmpty);
      expect(plan.blocks.every((b) => b is BeatBlock), isTrue);
      expect(plan.phase, TutorPhase.completed);
      expect(plan.awaiting.kind, AwaitingKind.none);
      expect(plan.outcome, isNull);
    });

    test('朴素板：每一问一张解题卡，最后是圈起来的结论', () {
      final beats = beatsOf(finishedDiscount().plan(show));
      expect(beats.length, inInclusiveRange(4, 24));
      final cards = [
        for (final beat in beats)
          for (final act in beat.acts)
            if (act.act == BoardActKind.card) act,
      ];
      expect(cards.map((c) => c.kind), [
        'step',
        'step',
        'step',
        'step',
        'result',
      ]);
      expect(cards.map((c) => c.title), [
        '第 1 步',
        '第 2 步',
        '第 3 步',
        '第 4 步',
        '结论',
      ]);
      final last = beats.last;
      expect(last.say, '所以，标价是 120 元。');
      expect(last.acts.map((a) => a.act), [
        BoardActKind.card,
        BoardActKind.write,
        BoardActKind.circle,
      ]);
      expect(last.acts[1].content, '标价是 120 元');
    });

    test('三道示例题讲完后的板：话不超过 90 字，标注都落在写过的行上', () {
      final answers = <String, List<StudentInput>>{
        'demo-discount': [
          choiceB,
          number('96'),
          choiceA,
          number('120元'),
          number('200'),
        ],
        'demo-quadratic': const [],
        'demo-right-triangle': const [],
      };
      for (final item in demo.problems) {
        final engine = engineFor(item.problem.id)..planStart();
        // 示例题的作答各不相同：不会作答的直接用“我已经做出来了”之后在“卡住了”里选“今天先到这里”
        final inputs = answers[item.problem.id]!;
        if (inputs.isEmpty) {
          for (var i = 0; i < 5; i++) {
            engine.plan(const StudentInput.choice(key: 'zz'));
          }
          engine.plan(const StudentInput.choice(key: 'stop'));
        } else {
          for (final input in inputs) {
            engine.plan(input);
          }
        }
        final beats = beatsOf(engine.plan(show));
        expect(beats, isNotEmpty, reason: item.problem.id);
        for (final beat in beats) {
          expect(beat.say.runes.length, lessThanOrEqualTo(90));
          expect(beat.acts.length, lessThanOrEqualTo(4));
        }
        final board = ExplainBoard.reduce(beats, beat: 999);
        final lines = {
          for (final card in board.cards)
            for (final l in card.lines) l.id,
        };
        final written = [
          for (final beat in beats)
            for (final act in beat.acts)
              if (act.act == BoardActKind.write) act.line,
        ];
        expect(lines, written.toSet(), reason: '写过的行都在板上、没有重复');
        for (final beat in beats) {
          for (final act in beat.acts) {
            if (act.line != null && act.act != BoardActKind.write) {
              expect(lines, contains(act.line), reason: item.problem.id);
            }
          }
        }
      }
    });

    test('脚本里手写了板就照着放', () {
      final item = demo.byId('demo-discount')!;
      final script = TutorScript.fromJson({
        ...item.script,
        'explain': [
          {
            'say': '手写的一拍。',
            'acts': [
              {'do': 'card', 'card': 'c1', 'kind': 'given', 'title': '已知'},
              {'do': 'write', 'line': 'l1', 'content': '进价 80 元'},
            ],
          },
        ],
      });
      final engine = MockTutorEngine(
        sessionId: 'session',
        problem: item.problem,
        script: script,
        policy: const HintPolicy(HintStrictness.standard),
        clock: clock,
        timing: MockTiming.instant,
      )..planStart();
      for (final input in [
        choiceB,
        number('96'),
        choiceA,
        number('120元'),
        number('200'),
      ]) {
        engine.plan(input);
      }
      final beats = beatsOf(engine.plan(show));
      expect(beats.map((b) => b.say), ['手写的一拍。']);
      expect(beats.single.acts.first.card, 'c1');
    });

    test('没有完整解法的题（通用脚本）：讲完也只有一句说明', () {
      final item = demo.problems.first;
      final engine = MockTutorEngine(
        sessionId: 'generic',
        problem: item.problem,
        script: TutorScript.generic(),
        policy: const HintPolicy(HintStrictness.standard),
        clock: clock,
        timing: MockTiming.instant,
      );
      engine.plan(const StudentInput.text(text: '随便说一句'));
      final plan = engine.plan(show);
      expect(plan.blocks.single, isA<FeedbackBlock>());
      expect(textOf(plan.blocks.single), '这道题的完整讲解暂时没准备好。');
    });

    /// 最小的脚本：每一问要数字 1，`solutions` 是每一问最后一级提示（完整解答），最后一问是 answer 阶段。
    /// `verifyStep`：像自适应教学那样，末尾再补一个“核对原题”的问。
    TutorScript tiny(
      List<String> solutions, {
      String finalAnswer = '42',
      bool canSolve = true,
      bool verifyStep = false,
    }) {
      Map<String, dynamic> step(String id, String phase, String solution) => {
        'id': id,
        'phase': phase,
        'ask': [
          {'type': 'question', 'markdown': '问$id'},
        ],
        'awaiting': {'kind': 'number'},
        'accept': {'number': 1},
        'hints': [solution],
      };
      return TutorScript.fromJson({
        // 这些用例验证板书表达，不从输出结构推断答案可信。
        'answerAssessment': {'status': 'verified', 'source': 'board_fixture'},
        'intro': <Map<String, dynamic>>[],
        'steps': [
          for (var i = 0; i < solutions.length; i++)
            step(
              's$i',
              i == solutions.length - 1 ? 'answer' : 'solve',
              solutions[i],
            ),
          if (verifyStep) step('verify-original', 'answer', '按小问整理你的结果。'),
        ],
        'summary': {
          'title': '总结',
          'points': <String>[],
          'finalAnswer': finalAnswer,
        },
        'canSolve': canSolve,
      });
    }

    /// 把脚本讲完（每一问答 1），再要板书讲解。
    TurnPlan explained(TutorScript script) {
      final engine = MockTutorEngine(
        sessionId: 'tiny',
        problem: demo.problems.first.problem,
        script: script,
        policy: const HintPolicy(HintStrictness.standard),
        clock: clock,
        timing: MockTiming.instant,
      )..planStart();
      for (var i = 0; i < script.steps.length; i++) {
        engine.plan(number('1'));
      }
      return engine.plan(show);
    }

    test('板最多 24 拍：23 拍解答 + 1 拍结论，解答再多也让位给结论', () {
      List<BeatBlock> board(int solutions) => beatsOf(
        explained(tiny([for (var i = 0; i < solutions; i++) '第$i步的做法。'])),
      );
      expect(board(22), hasLength(23));
      for (final solutions in [23, 24, 30]) {
        final beats = board(solutions);
        expect(beats, hasLength(24), reason: '$solutions 句解答');
        expect(beats.last.say, '所以，42。');
        expect(beats.last.acts.first.kind, 'result');
        expect(beats[22].say, '第22步的做法。');
      }
    });

    test('结论的话：答案不超过 60 字就整句念，更长的只说“就在这一行”，整句写在板上', () {
      final short = '甲' * 60;
      expect(
        beatsOf(explained(tiny(['做完了。'], finalAnswer: short))).last.say,
        '所以，$short。',
      );
      final long = '甲' * 61;
      final last = beatsOf(explained(tiny(['做完了。'], finalAnswer: long))).last;
      expect(last.say, '所以，最终的答案就在这一行。');
      expect(last.acts[1].content, long);
    });

    test('一句话太长：在逗号处拆成几拍，每拍不超过 90 字', () {
      final sentence = '${List.filled(12, '这一小段先把条件整理成方程').join('，')}。';
      expect(sentence.length, greaterThan(150));
      final beats = beatsOf(explained(tiny([sentence])));
      expect(beats.length, greaterThan(2));
      for (final beat in beats) {
        expect(beat.say.runes.length, lessThanOrEqualTo(90));
      }
    });

    test('脚本说没有完整解法（canSolve 为假）：讲完也只有一句说明，不拿提示拼一块板', () {
      final plan = explained(tiny(['第一步。', '第二步。'], canSolve: false));
      expect(plan.blocks.single, isA<FeedbackBlock>());
      expect(textOf(plan.blocks.single), '这道题的完整讲解暂时没准备好。');
    });

    test('自适应教学补的“核对原题”那一问没有解答可讲：板上没有它', () {
      final beats = beatsOf(
        explained(tiny(['第一步。', '第二步。'], verifyStep: true)),
      );
      expect(beats.where((b) => b.say.contains('整理')), isEmpty);
      final cards = [
        for (final beat in beats)
          for (final act in beat.acts)
            if (act.act == BoardActKind.card) act.title,
      ];
      expect(cards, ['第 1 步', '第 2 步', '结论']);
    });

    test('事件流：一拍一个 block_completed，不逐字，最后是已完成的 turn_completed', () async {
      final engine = finishedDiscount();
      final events = await engine.stream(engine.plan(show)).toList();
      expect(events.whereType<BlockStarted>(), isEmpty);
      expect(events.whereType<BlockDelta>(), isEmpty);
      final completed = events.whereType<BlockCompleted>().toList();
      expect(completed, isNotEmpty);
      expect(completed.every((e) => e.block is BeatBlock), isTrue);
      final done = events.whereType<TurnCompleted>().single;
      expect(done.phase, TutorPhase.completed);
      expect(done.outcome, isNull);
      expect(events.last, isA<TurnCompleted>());
    });

    test('再要一次：拍的内容一样，编号不重复', () {
      final engine = finishedDiscount();
      final first = beatsOf(engine.plan(show));
      final second = beatsOf(engine.plan(show));
      expect(second.map((b) => b.say), first.map((b) => b.say));
      expect({
        ...first.map((b) => b.id),
        ...second.map((b) => b.id),
      }, hasLength(first.length + second.length));
    });
  });
}
