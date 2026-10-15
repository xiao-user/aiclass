import 'package:aiclass_pad/features/mistakes/mistakes.dart';
import 'package:aiclass_pad/features/review/review.dart';
import 'package:aiclass_pad/features/tutor/tutor.dart';
import 'package:aiclass_pad/shared/domain/enums.dart';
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
  test('手动收藏讲完后补齐原记录，保留学生错因、复习历史和掌握状态', () {
    final now = DateTime(2026, 10, 13);
    final review = ReviewState(
      dueAt: now,
      level: 2,
      history: [
        ReviewRecord(at: now, outcome: ReviewOutcome.independent, level: 1),
      ],
    );
    final entry = MistakeEntry(
      id: 'manual',
      problem: const Problem(id: 'p', stem: '批注保留'),
      source: MistakeSource.manual,
      sessionId: 's',
      knowledgePointIds: ['old'],
      errorCause: ErrorCause.values.first,
      createdAt: now,
      review: review,
      masteredAt: now,
    );
    expect(entry.needsEnrichment, isTrue);
    final merged = MistakeRules.enrich(
      entry,
      const SessionOutcome(
        solved: true,
        hintsUsed: 0,
        maxHintLevel: 0,
        wrongAttempts: 0,
        finalAnswer: '5',
        methodPoints: ['先计算'],
        knowledgePointIds: ['new'],
      ),
    );
    expect(merged.id, entry.id);
    expect(merged.problem, entry.problem);
    expect(merged.review, review);
    expect(merged.masteredAt, now);
    expect(merged.errorCause, entry.errorCause);
    expect(merged.source, MistakeSource.manual);
    expect(merged.knowledgePointIds, ['old', 'new']);
    expect(merged.finalAnswer, '5');
    expect(merged.needsEnrichment, isFalse);
  });

  test('没有答案的收藏不进入普通复习，补齐后可复习', () {
    final now = DateTime(2026, 10, 13);
    final entry = MistakeEntry(
      id: 'pending',
      problem: const Problem(id: 'p', stem: '题目'),
      source: MistakeSource.manual,
      createdAt: now,
      review: ReviewState(dueAt: now),
    );
    expect(entry.isActive, isTrue);
    expect(entry.isDue(now), isFalse);
    expect(entry.copyWith(finalAnswer: '  ').canReview, isFalse);
    expect(entry.copyWith(finalAnswer: '5').isDue(now), isTrue);
  });
}
