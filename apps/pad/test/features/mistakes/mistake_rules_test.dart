import 'package:aiclass_pad/features/mistakes/mistakes.dart';
import 'package:aiclass_pad/features/review/review.dart';
import 'package:aiclass_pad/features/tutor/domain/tutor_protocol.dart';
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

  group('讲题时发现的误解（outcome.diagnosis）', () {
    final now = DateTime(2026, 10, 17);
    final session = TutorSession(
      id: 's1',
      problem: const Problem(id: 'p1', stem: '绝对值最小的数是'),
      startedAt: now,
    );
    SessionOutcome struggled({
      String? diagnosis,
      String? focusSkill,
      ErrorCause? cause,
    }) => SessionOutcome(
      solved: true,
      hintsUsed: 1,
      maxHintLevel: 1,
      wrongAttempts: 1,
      finalAnswer: 'C',
      suggestedErrorCause: cause,
      diagnosis: diagnosis,
      focusSkill: focusSkill,
    );

    test('讲题入本时带上这句话；空白算没有', () {
      final entry = MistakeRules.fromSession(
        session,
        struggled(diagnosis: ' 把“绝对值最小”当成“数最小” ', cause: ErrorCause.concept),
        now: now,
      );
      expect(entry.diagnosis, '把“绝对值最小”当成“数最小”');
      expect(entry.errorCause, ErrorCause.concept);
      expect(
        MistakeRules.fromSession(
          session,
          struggled(diagnosis: '  '),
          now: now,
        ).diagnosis,
        isNull,
      );
    });

    test('补齐时学生选的错因不变；换成最近一次确认的误解，这次没有就保留原来的', () {
      final entry = MistakeEntry(
        id: 'tutor:s1',
        problem: session.problem,
        source: MistakeSource.tutor,
        sessionId: 's1',
        errorCause: ErrorCause.careless,
        diagnosis: '上次的误解',
        finalAnswer: 'C',
        createdAt: now,
        review: ReviewState(dueAt: now),
      );
      final redone = MistakeRules.enrich(
        entry,
        struggled(diagnosis: '这次的误解', cause: ErrorCause.concept),
      );
      expect(redone.errorCause, ErrorCause.careless);
      expect(redone.diagnosis, '这次的误解');
      expect(
        MistakeRules.enrich(redone, struggled(diagnosis: ' ')).diagnosis,
        '这次的误解',
      );
      expect(
        MistakeRules.enrich(
          redone,
          struggled(diagnosis: '没核验的结果不写').copyWith(evidenceEligible: false),
        ).diagnosis,
        '这次的误解',
      );
    });

    test('误解落到哪个细则随错题存下；空白算没有', () {
      final entry = MistakeRules.fromSession(
        session,
        struggled(
          diagnosis: '把“绝对值最小”当成“数最小”',
          focusSkill: ' m7a-rational.absolute-value ',
        ),
        now: now,
      );
      expect(entry.focusSkill, 'm7a-rational.absolute-value');
      expect(
        MistakeRules.fromSession(
          session,
          struggled(focusSkill: ' '),
          now: now,
        ).focusSkill,
        isNull,
      );
    });

    test('补齐时换成最近一次确认的细则，这次没有就保留原来的；没核验的结果不写', () {
      final entry = MistakeEntry(
        id: 'tutor:s1',
        problem: session.problem,
        source: MistakeSource.tutor,
        sessionId: 's1',
        diagnosis: '上次的误解',
        focusSkill: 'm7a-rational.absolute-value',
        finalAnswer: 'C',
        createdAt: now,
        review: ReviewState(dueAt: now),
      );
      final redone = MistakeRules.enrich(
        entry,
        struggled(
          diagnosis: '这次的误解',
          focusSkill: 'm7a-rational.compare-rational',
        ),
      );
      expect(redone.focusSkill, 'm7a-rational.compare-rational');
      expect(
        MistakeRules.enrich(redone, struggled(diagnosis: '这次的误解')).focusSkill,
        'm7a-rational.compare-rational',
      );
      expect(
        MistakeRules.enrich(
          redone,
          struggled(focusSkill: 'm7a-rational.opposite-number')
              .copyWith(evidenceEligible: false),
        ).focusSkill,
        'm7a-rational.compare-rational',
      );
    });

    test('变式单独入本的那一条不带（这句话说的是原题）', () {
      final entry = MistakeRules.fromVariant(
        session,
        const VariantOutcome(
          problem: Problem(id: 'v', stem: '同类题'),
          correct: false,
          finalAnswer: '7',
        ),
        now: now,
      );
      expect(entry.diagnosis, isNull);
    });
  });

  group('讲完时的点评（outcome.recap）', () {
    final now = DateTime(2026, 11, 5);
    final session = TutorSession(
      id: 's1',
      problem: const Problem(id: 'p1', stem: '5 的相反数的倒数是'),
      startedAt: now,
    );
    SessionOutcome solved({String? recap, bool eligible = true}) =>
        SessionOutcome(
          solved: true,
          hintsUsed: 1,
          maxHintLevel: 1,
          wrongAttempts: 1,
          finalAnswer: 'C',
          recap: recap,
          evidenceEligible: eligible,
        );
    MistakeEntry saved({String? recap}) => MistakeEntry(
      id: 'tutor:s1',
      problem: session.problem,
      source: MistakeSource.tutor,
      sessionId: 's1',
      tutorRecap: recap,
      finalAnswer: 'C',
      createdAt: now,
      review: ReviewState(dueAt: now),
    );

    test('讲题入本时带上这段话；空白算没有', () {
      expect(
        MistakeRules.fromSession(
          session,
          solved(recap: ' 你把这句话拆成了两步，最后选对了 C。 '),
          now: now,
        ).tutorRecap,
        '你把这句话拆成了两步，最后选对了 C。',
      );
      expect(
        MistakeRules.fromSession(
          session,
          solved(recap: '  '),
          now: now,
        ).tutorRecap,
        isNull,
      );
    });

    test('补齐时换成最近这次的，这次没有就保留原来的；不算数的结果不写', () {
      final redone = MistakeRules.enrich(
        saved(recap: '上次讲完的话'),
        solved(recap: '这次讲完的话'),
      );
      expect(redone.tutorRecap, '这次讲完的话');
      expect(MistakeRules.enrich(redone, solved()).tutorRecap, '这次讲完的话');
      expect(
        MistakeRules.enrich(redone, solved(recap: ' ')).tutorRecap,
        '这次讲完的话',
      );
      expect(
        MistakeRules.enrich(
          redone,
          solved(recap: '答案没核验过的这次', eligible: false),
        ).tutorRecap,
        '这次讲完的话',
      );
      expect(
        MistakeRules.enrich(saved(), solved(recap: '第一次有')).tutorRecap,
        '第一次有',
      );
    });

    test('变式单独入本的那一条不带（这段话说的是原题）', () {
      final entry = MistakeRules.fromVariant(
        session,
        const VariantOutcome(
          problem: Problem(id: 'v', stem: '同类题'),
          correct: false,
          finalAnswer: '1/4',
        ),
        now: now,
      );
      expect(entry.tutorRecap, isNull);
    });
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
