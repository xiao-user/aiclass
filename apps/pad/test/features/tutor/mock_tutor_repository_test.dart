import 'package:aiclass_pad/features/tutor/data/mock/mock_tutor_engine.dart';
import 'package:aiclass_pad/features/tutor/data/mock/mock_tutor_repository.dart';
import 'package:aiclass_pad/features/tutor/domain/tutor_block.dart';
import 'package:aiclass_pad/features/tutor/domain/tutor_protocol.dart';
import 'package:aiclass_pad/features/tutor/domain/tutor_session.dart';
import 'package:aiclass_pad/shared/demo/demo_content.dart';
import 'package:aiclass_pad/shared/domain/enums.dart';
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
    final feedback = blocksOf(events).whereType<FeedbackBlock>().first;
    expect(feedback.tone, FeedbackTone.positive);
    expect(blocksOf(events).whereType<QuestionBlock>(), isNotEmpty);
    expect(events.whereType<TurnCompleted>().single.phase, TutorPhase.strategy);
  });
}
