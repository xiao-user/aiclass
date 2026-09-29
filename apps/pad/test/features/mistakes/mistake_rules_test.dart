import 'package:aiclass_pad/features/mistakes/mistakes.dart';
import 'package:aiclass_pad/features/tutor/tutor.dart';
import 'package:aiclass_pad/shared/domain/problem.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  SessionOutcome outcome({
    bool solved = true,
    int maxHint = 0,
    int wrong = 0,
    bool? variant,
  }) => SessionOutcome(
    solved: solved,
    hintsUsed: maxHint,
    maxHintLevel: maxHint,
    wrongAttempts: wrong,
    variantCorrect: variant,
  );

  test('独立做对的题不进错题本', () {
    expect(
      MistakeRules.shouldRecord(outcome(maxHint: 2, variant: true)),
      isFalse,
    );
  });

  test('用到 L3、答错过、没做出来、变式题做错，都进错题本', () {
    expect(MistakeRules.shouldRecord(outcome(maxHint: 3)), isTrue);
    expect(MistakeRules.shouldRecord(outcome(wrong: 1)), isTrue);
    expect(MistakeRules.shouldRecord(outcome(solved: false)), isTrue);
    expect(MistakeRules.shouldRecord(outcome(variant: false)), isTrue);
  });

  test('从讲题会话生成错题：带上答案、方法和明天的复习时间', () {
    final now = DateTime(2026, 9, 29, 20);
    final session = TutorSession(
      id: 's1',
      problem: const Problem(id: 'p1', stem: '题目', knowledgePointIds: ['kp']),
      startedAt: now,
    );
    final entry = MistakeRules.fromSession(
      session,
      const SessionOutcome(
        solved: true,
        hintsUsed: 3,
        maxHintLevel: 4,
        wrongAttempts: 2,
        finalAnswer: '120 元',
        methodPoints: ['要点'],
      ),
      now: now,
    );
    expect(entry.sessionId, 's1');
    expect(entry.knowledgePointIds, ['kp']);
    expect(entry.finalAnswer, '120 元');
    expect(entry.review.dueAt, DateTime(2026, 9, 30));
    expect(entry.status, MistakeStatus.fresh);
  });
}
