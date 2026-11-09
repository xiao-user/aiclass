import 'package:aiclass_pad/features/tutor/data/mock/mock_tutor_engine.dart';
import 'package:aiclass_pad/features/tutor/data/mock/mock_tutor_repository.dart';
import 'package:aiclass_pad/features/tutor/domain/tutor_block.dart';
import 'package:aiclass_pad/features/tutor/domain/tutor_protocol.dart';
import 'package:aiclass_pad/features/tutor/domain/tutor_session.dart';
import 'package:aiclass_pad/shared/demo/demo_content.dart';
import 'package:aiclass_pad/shared/domain/enums.dart';
import 'package:aiclass_pad/shared/domain/problem.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers.dart';

/// 被打断的一轮不生效（docs/tech/ai-protocol.md 4.8）。
void main() {
  late DemoContent demo;
  late MockTutorRepository repo;

  const sessionId = 's1';
  const hint = StudentInput.hintRequest(level: 0);
  const choiceB = StudentInput.choice(key: 'b');

  setUpAll(() => demo = loadDemoContent());

  setUp(() async {
    repo = MockTutorRepository(
      loadDemo: () async => demo,
      clock: FakeClock(DateTime(2026, 9, 29, 20)),
      timing: MockTiming.instant,
    );
    await repo
        .startSession(
          sessionId: sessionId,
          problem: demo.byId('demo-discount')!.problem,
          // 宽松：任何级别的提示随时可看，便于观察级别变化
          context: const TutorContext(
            grade: Grade.grade7,
            textbook: TextbookEdition.pep,
            hintStrictness: HintStrictness.lenient,
          ),
        )
        .toList();
  });

  Stream<TutorEvent> send(StudentInput input) =>
      repo.sendInput(sessionId: sessionId, input: input);

  List<TutorBlock> blocksOf(List<TutorEvent> events) => [
    for (final event in events)
      if (event is BlockCompleted) event.block,
  ];

  int hintLevelOf(List<TutorEvent> events) =>
      blocksOf(events).whereType<HintBlock>().single.level;

  test('新会话按真实错答选择入口，答对参考也必须再次提交最终答案', () async {
    Future<List<TutorEvent>> open(String id, String answer) => repo
        .startSession(
          sessionId: id,
          problem: demo.byId('demo-discount')!.problem,
          context: TutorContext(
            grade: Grade.grade7,
            textbook: TextbookEdition.pep,
            hintStrictness: HintStrictness.standard,
            teachingPolicyVersion: 1,
            initialAttempt: TutorInitialAttempt(
              kind: 'number',
              value: answer,
              reportedCorrect: true,
            ),
          ),
        )
        .toList();
    final wrong = await open('wrong', '64');
    final correct = await open('correct', '120');
    expect(wrong.whereType<TurnCompleted>().single.phase, TutorPhase.strategy);
    expect(correct.whereType<TurnCompleted>().single.phase, TutorPhase.answer);
    expect(correct.whereType<TurnCompleted>().single.outcome, isNull);
    expect(
      blocksOf(wrong).whereType<QuestionBlock>().single.markdown,
      contains('卖出去'),
    );
    final variant = await repo
        .sendInput(
          sessionId: 'correct',
          input: const StudentInput.number(value: '120'),
        )
        .toList();
    expect(variant.whereType<TurnCompleted>().single.phase, TutorPhase.variant);
  });

  test('讲题进度只看做对了几步：答错、要提示不倒退，直接做对原题全部填满', () async {
    Future<TutorProgress?> progressOf(StudentInput input) async =>
        (await send(input).toList()).whereType<TurnCompleted>().single.progress;

    // demo-discount：读题(b) → 列式(96) → 选择(a) → 最终答案(120)，共 4 步
    expect(
      await progressOf(const StudentInput.choice(key: 'a')),
      const TutorProgress(done: 0, total: 4),
    );
    expect(await progressOf(choiceB), const TutorProgress(done: 1, total: 4));
    expect(
      await progressOf(const StudentInput.number(value: '64')),
      const TutorProgress(done: 1, total: 4),
    );
    expect(await progressOf(hint), const TutorProgress(done: 1, total: 4));
    expect(
      await progressOf(const StudentInput.number(value: '96')),
      const TutorProgress(done: 2, total: 4),
    );
  });

  test('直接说"我做出来了"再交对最终答案：进度一次填满', () async {
    final solved = await repo
        .sendInput(
          sessionId: sessionId,
          input: const StudentInput.command(command: TutorCommand.iSolvedIt),
        )
        .toList();
    expect(
      solved.whereType<TurnCompleted>().single.progress,
      const TutorProgress(done: 0, total: 4),
    );
    final final120 = await send(const StudentInput.number(value: '120'))
        .toList();
    final done = final120.whereType<TurnCompleted>().single;
    expect(done.phase, TutorPhase.variant);
    expect(done.progress, const TutorProgress(done: 4, total: 4));
  });

  test('旧上下文缺少版本/入口作答仍兼容，新字段可持久化往返', () {
    final old = TutorContext.fromJson({
      'grade': 'grade7',
      'textbook': 'pep',
      'hintStrictness': 'standard',
    });
    expect(old.teachingPolicyVersion, 0);
    expect(old.initialAttempt, isNull);
    final fresh = old.copyWith(
      teachingPolicyVersion: 1,
      initialAttempt: const TutorInitialAttempt(
        kind: 'choice',
        value: 'a',
        reportedCorrect: false,
        hintsUsed: 2,
      ),
    );
    expect(TutorContext.fromJson(fresh.toJson()), fresh);
  });

  test('新策略的无资源模拟题不会再固定问已知与所求', () async {
    final events = await repo
        .startSession(
          sessionId: 'unavailable',
          problem: const Problem(id: 'new', stem: '某道新题'),
          context: const TutorContext(
            grade: Grade.grade7,
            textbook: TextbookEdition.pep,
            hintStrictness: HintStrictness.standard,
            teachingPolicyVersion: 1,
          ),
        )
        .toList();
    expect(blocksOf(events).whereType<QuestionBlock>(), isEmpty);
    // 程序写的固定话是老师的话，不画成卡片（和网关一样）
    expect(blocksOf(events).whereType<FeedbackBlock>(), isEmpty);
    expect(
      blocksOf(events).whereType<TextBlock>().map((b) => b.markdown),
      contains(contains('暂时无法准备')),
    );
    expect(events.whereType<TurnCompleted>().single.outcome, isNull);
  });

  test('未提交草稿不计错，练习中已经用过的提示仍计入结果', () async {
    await repo
        .startSession(
          sessionId: 'draft',
          problem: demo.byId('demo-discount')!.problem,
          context: const TutorContext(
            grade: Grade.grade7,
            textbook: TextbookEdition.pep,
            hintStrictness: HintStrictness.standard,
            teachingPolicyVersion: 1,
            practiceHintsUsed: 2,
            initialAttempt: TutorInitialAttempt(kind: 'number', value: '64'),
          ),
        )
        .toList();
    await repo
        .sendInput(
          sessionId: 'draft',
          input: const StudentInput.command(command: TutorCommand.iSolvedIt),
        )
        .toList();
    await repo
        .sendInput(
          sessionId: 'draft',
          input: const StudentInput.number(value: '120'),
        )
        .toList();
    final done = await repo
        .sendInput(
          sessionId: 'draft',
          input: const StudentInput.command(command: TutorCommand.skipVariant),
        )
        .toList();
    final outcome = done.whereType<TurnCompleted>().single.outcome!;
    expect(outcome.wrongAttempts, 0);
    expect(outcome.maxHintLevel, 2);
    expect(outcome.hintsUsed, 2);
    expect(outcome.independent, false);
  });

  test('完整发出的一轮照常生效：下一次提示升一级', () async {
    expect(hintLevelOf(await send(hint).toList()), 1);
    expect(hintLevelOf(await send(hint).toList()), 2);
  });

  test('提示请求被打断：这一级不算用过，下次还是同一级', () async {
    // 只收到第一个事件就断开（离开讲题页）
    await send(hint).first;
    expect(hintLevelOf(await send(hint).toList()), 1);
  });

  test('调用 cancel 之后同样不生效', () async {
    expect(hintLevelOf(await send(hint).toList()), 1);
    await send(hint).first;
    await repo.cancel(sessionId);
    expect(hintLevelOf(await send(hint).toList()), 2);
  });

  test('答对后回复被打断：重发同样的答案，仍然按这一步判', () async {
    await send(choiceB).first;
    await repo.cancel(sessionId);

    final events = await send(choiceB).toList();
    // 按第一步判为答对，并接着问第二步；而不是把 B 当成第二步的回答
    final verdict = blocksOf(events).whereType<VerdictBlock>().first;
    expect(verdict.verdict, AnswerVerdict.correct);
    expect(blocksOf(events).whereType<QuestionBlock>(), isNotEmpty);
    expect(events.whereType<TurnCompleted>().single.phase, TutorPhase.strategy);
  });

  test('同一输入 ID 重试复用结果，新的回答仍按下一步处理', () async {
    final first = await repo
        .sendInput(sessionId: sessionId, input: choiceB, eventId: 'e1')
        .toList();
    final replay = await repo
        .sendInput(sessionId: sessionId, input: choiceB, eventId: 'e1')
        .toList();
    expect(replay, first);
    final next = await repo
        .sendInput(
          sessionId: sessionId,
          input: const StudentInput.number(value: '96'),
          eventId: 'e2',
        )
        .toList();
    expect(next.whereType<TurnCompleted>().single.phase, TutorPhase.solve);
    final conflict = await repo
        .sendInput(
          sessionId: sessionId,
          input: const StudentInput.choice(key: 'a'),
          eventId: 'e1',
        )
        .toList();
    expect(conflict.single, isA<TutorErrorEvent>());
  });

  test('同一输入 ID 被打断后仍能重试，提示不会跳级', () async {
    await repo
        .sendInput(sessionId: sessionId, input: hint, eventId: 'hint')
        .first;
    await repo.cancel(sessionId);
    final retry = await repo
        .sendInput(sessionId: sessionId, input: hint, eventId: 'hint')
        .toList();
    expect(hintLevelOf(retry), 1);
  });
}
