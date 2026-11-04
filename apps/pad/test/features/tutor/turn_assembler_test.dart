import 'package:aiclass_pad/features/tutor/domain/turn_assembler.dart';
import 'package:aiclass_pad/features/tutor/domain/tutor_block.dart';
import 'package:aiclass_pad/features/tutor/domain/tutor_protocol.dart';
import 'package:aiclass_pad/features/tutor/domain/tutor_session.dart';
import 'package:aiclass_pad/shared/domain/problem.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final now = DateTime(2026, 9, 29, 20);
  final empty = TutorSession(
    id: 's1',
    problem: const Problem(id: 'p1', stem: '题目'),
    startedAt: now,
  );

  TutorSession applyAll(List<TutorEvent> events) =>
      events.fold(empty, (s, e) => TurnAssembler.apply(s, e, now));

  test('流式文字块逐段拼接，结束后以完整块为准', () {
    final session = applyAll(const [
      TutorEvent.turnStarted(turnId: 't1', phase: TutorPhase.understand),
      TutorEvent.blockStarted(turnId: 't1', blockId: 'b1', blockType: 'text'),
      TutorEvent.blockDelta(turnId: 't1', blockId: 'b1', delta: '先读'),
      TutorEvent.blockDelta(turnId: 't1', blockId: 'b1', delta: '题。'),
    ]);
    expect(session.isStreaming, isTrue);
    expect((session.turns.single.blocks.single as TextBlock).markdown, '先读题。');

    final completed = TurnAssembler.apply(
      session,
      const TutorEvent.blockCompleted(
        turnId: 't1',
        block: TutorBlock.text(id: 'b1', markdown: '先读题目。'),
      ),
      now,
    );
    expect(
      (completed.turns.single.blocks.single as TextBlock).markdown,
      '先读题目。',
    );
  });

  test('非流式块整块追加；回合结束更新阶段、等待输入和提示状态', () {
    final session = applyAll(const [
      TutorEvent.turnStarted(turnId: 't1'),
      TutorEvent.blockCompleted(
        turnId: 't1',
        block: TutorBlock.math(id: 'm1', latex: 'x = 1'),
      ),
      TutorEvent.turnCompleted(
        turnId: 't1',
        phase: TutorPhase.solve,
        awaiting: AwaitingInput(kind: AwaitingKind.number, unit: '元'),
        hint: HintState(usedLevel: 1, nextLevel: 2, available: false),
      ),
    ]);
    expect(session.turns.single.blocks.single, isA<MathBlock>());
    expect(session.isStreaming, isFalse);
    expect(session.phase, TutorPhase.solve);
    expect(session.awaiting.unit, '元');
    expect(session.hint.nextLevel, 2);
  });

  test('带结果的回合结束后会话完成', () {
    final session = applyAll(const [
      TutorEvent.turnStarted(turnId: 't1'),
      TutorEvent.turnCompleted(
        turnId: 't1',
        phase: TutorPhase.completed,
        awaiting: AwaitingInput(),
        hint: HintState(),
        outcome: SessionOutcome(
          solved: true,
          independenceEligible: true,
          hintsUsed: 0,
          maxHintLevel: 0,
          wrongAttempts: 0,
        ),
      ),
    ]);
    expect(session.isCompleted, isTrue);
    expect(session.completedAt, now);
    expect(session.outcome!.independent, isTrue);
  });

  test('回合结束带上讲题进度；后面的回合没带就保留上一次的', () {
    final session = applyAll(const [
      TutorEvent.turnStarted(turnId: 't1'),
      TutorEvent.turnCompleted(
        turnId: 't1',
        phase: TutorPhase.solve,
        awaiting: AwaitingInput(),
        hint: HintState(),
        progress: TutorProgress(done: 2, total: 4),
      ),
      TutorEvent.turnStarted(turnId: 't2'),
      TutorEvent.turnCompleted(
        turnId: 't2',
        phase: TutorPhase.strategy,
        awaiting: AwaitingInput(),
        hint: HintState(),
      ),
    ]);
    expect(session.progress, const TutorProgress(done: 2, total: 4));
  });

  test('进度的 JSON 可以解析；旧网关不带进度也能解析', () {
    final withProgress = TutorEvent.fromJson({
      'event': 'turn_completed',
      'turnId': 't1',
      'phase': 'solve',
      'awaiting': {'kind': 'none'},
      'hint': {'usedLevel': 0, 'nextLevel': 1, 'available': true},
      'progress': {'done': 1, 'total': 4},
    });
    expect(
      (withProgress as TurnCompleted).progress,
      const TutorProgress(done: 1, total: 4),
    );
    final old = TutorEvent.fromJson({
      'event': 'turn_completed',
      'turnId': 't1',
      'phase': 'solve',
      'awaiting': {'kind': 'none'},
      'hint': {'usedLevel': 0, 'nextLevel': 1, 'available': true},
    });
    expect((old as TurnCompleted).progress, isNull);
  });

  test('被打断的回合标记为 interrupted', () {
    final session = applyAll(const [TutorEvent.turnStarted(turnId: 't1')]);
    final interrupted = TurnAssembler.markInterrupted(session);
    expect(interrupted.isStreaming, isFalse);
    expect(interrupted.turns.single.interrupted, isTrue);
  });

  test('事件 JSON 可以解析，未知事件类型不会报错', () {
    final event = TutorEvent.fromJson({
      'event': 'block_delta',
      'turnId': 't1',
      'blockId': 'b1',
      'delta': '你好',
    });
    expect(event, isA<BlockDelta>());
    expect(
      TutorEvent.fromJson({'event': 'something_new'}),
      isA<UnknownTutorEvent>(),
    );
    expect(
      TutorBlock.fromJson({'type': 'hologram', 'id': 'x'}),
      isA<UnsupportedBlock>(),
    );
  });

  test('服务端重放同一轮时替换中断内容，动态选项仍按完成事件更新', () {
    final session = applyAll(const [
      TutorEvent.turnStarted(turnId: 't1'),
      TutorEvent.blockStarted(
        turnId: 't1',
        blockId: 'b1',
        blockType: 'question',
      ),
      TutorEvent.blockDelta(turnId: 't1', blockId: 'b1', delta: '部分提问'),
    ]);
    final restarted = TurnAssembler.apply(
      TurnAssembler.markInterrupted(session),
      const TutorEvent.turnStarted(turnId: 't1'),
      now,
    );
    final result = [
      const TutorEvent.blockCompleted(
        turnId: 't1',
        block: TutorBlock.question(id: 'b1', markdown: '完整提问'),
      ),
      const TutorEvent.turnCompleted(
        turnId: 't1',
        phase: TutorPhase.strategy,
        awaiting: AwaitingInput(
          kind: AwaitingKind.choice,
          choices: [InputChoice(key: 'a', text: '选项')],
        ),
        hint: HintState(),
      ),
    ].fold(restarted, (s, e) => TurnAssembler.apply(s, e, now));
    expect(result.turns, hasLength(1));
    expect(
      (result.turns.single.blocks.single as QuestionBlock).markdown,
      '完整提问',
    );
    expect(result.awaiting.choices.single.text, '选项');
    expect(result.isStreaming, isFalse);
  });
}
