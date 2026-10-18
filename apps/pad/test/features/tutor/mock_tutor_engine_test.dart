import 'package:aiclass_pad/features/tutor/data/mock/mock_tutor_engine.dart';
import 'package:aiclass_pad/features/tutor/data/mock/tutor_script.dart';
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

    final done = engine.plan(number('200'));
    expect(done.phase, TutorPhase.completed);
    final outcome = done.outcome!;
    expect(outcome.independent, isTrue);
    expect(outcome.variantCorrect, isTrue);
    expect(outcome.wrongAttempts, 0);
    expect(outcome.finalAnswer, isNotEmpty);
    expect(outcome.suggestedErrorCause, isNull, reason: '没有出错就不给错因');
    expect(outcome.diagnosis, isNull, reason: '没有出错就没有诊断');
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

  test('常见错误给出针对性反馈，停留在当前这一步', () {
    final engine = engineFor('demo-discount')
      ..planStart()
      ..plan(choiceB);
    final plan = engine.plan(number('64'));
    final feedback = plan.blocks.whereType<FeedbackBlock>().first;
    expect(feedback.tone, FeedbackTone.corrective);
    expect(feedback.markdown, contains('八折'));
    expect(plan.awaiting.kind, AwaitingKind.number);
  });

  test('提示阶梯：L2 要先尝试；学生要答案时拒绝并给出提示', () {
    final engine = engineFor('demo-discount')..planStart();

    final first = engine.plan(hint);
    expect(first.blocks.single, isA<HintBlock>());
    expect((first.blocks.single as HintBlock).level, 1);
    expect(first.hint.available, isFalse);

    final locked = engine.plan(hint);
    expect(locked.blocks.single, isA<FeedbackBlock>());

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
    expect(engine.plan(hint).blocks.single, isA<FeedbackBlock>());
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
}
