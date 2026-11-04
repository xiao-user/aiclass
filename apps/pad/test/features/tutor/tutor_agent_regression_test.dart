import 'package:aiclass_pad/features/learning/domain/mastery_model.dart';
import 'package:aiclass_pad/features/tutor/data/mock/mock_tutor_engine.dart';
import 'package:aiclass_pad/features/tutor/data/mock/mock_tutor_repository.dart';
import 'package:aiclass_pad/features/tutor/domain/tutor_block.dart';
import 'package:aiclass_pad/features/tutor/domain/tutor_protocol.dart';
import 'package:aiclass_pad/features/tutor/domain/tutor_session.dart';
import 'package:aiclass_pad/shared/domain/enums.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers.dart';

void main() {
  test('旧结果缺帮助来源不能映射为独立完成，新字段可持久化往返', () {
    final old = SessionOutcome.fromJson({
      'solved': true,
      'hintsUsed': 0,
      'maxHintLevel': 0,
      'wrongAttempts': 0,
    });
    expect(old.independent, isFalse);
    expect(
      PracticeOutcome.fromTutor(
        solved: old.solved,
        maxHintLevel: old.maxHintLevel,
        wrongAttempts: old.wrongAttempts,
        independenceEligible: old.independenceEligible,
      ),
      PracticeOutcome.helped,
    );
    final verified = old.copyWith(
      independenceEligible: true,
      answerStatus: 'verified',
      answerSource: 'independent_solver_agreement',
    );
    expect(verified.independent, isTrue);
    expect(SessionOutcome.fromJson(verified.toJson()), verified);
  });

  test('模拟端已经送达的提示在取消后保留，事件重放不升级提示', () async {
    final demo = loadDemoContent();
    final repo = MockTutorRepository(
      loadDemo: () async => demo,
      clock: FakeClock(DateTime(2026, 10, 30, 12)),
      timing: MockTiming.instant,
    );
    await repo
        .startSession(
          sessionId: 'exposure',
          problem: demo.byId('demo-discount')!.problem,
          context: const TutorContext(
            grade: Grade.grade7,
            textbook: TextbookEdition.pep,
            hintStrictness: HintStrictness.lenient,
          ),
        )
        .toList();
    await for (final event in repo.sendInput(
      sessionId: 'exposure',
      input: const StudentInput.hintRequest(level: 0),
    )) {
      if (event is BlockCompleted && event.block is HintBlock) {
        await repo.cancel('exposure');
        break;
      }
    }
    final next = await repo
        .sendInput(
          sessionId: 'exposure',
          eventId: 'help',
          input: const StudentInput.hintRequest(level: 0),
        )
        .toList();
    final hints = next
        .whereType<BlockCompleted>()
        .map((e) => e.block)
        .whereType<HintBlock>();
    expect(hints.single.level, 2);
    final replay = await repo
        .sendInput(
          sessionId: 'exposure',
          eventId: 'help',
          input: const StudentInput.hintRequest(level: 0),
        )
        .toList();
    expect(replay, next);
  });
}
