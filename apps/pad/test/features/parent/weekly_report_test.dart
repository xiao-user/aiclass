import 'package:aiclass_pad/features/mistakes/mistakes.dart';
import 'package:aiclass_pad/features/parent/domain/weekly_report.dart';
import 'package:aiclass_pad/features/review/review.dart';
import 'package:aiclass_pad/features/tutor/tutor.dart';
import 'package:aiclass_pad/shared/domain/problem.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // 2026-09-30 是周三，本周从 9 月 28 日（周一）开始
  final now = DateTime(2026, 9, 30, 21);
  const problem = Problem(id: 'p', stem: '题目');

  TutorSession session(
    DateTime completedAt, {
    required int maxHint,
    bool? variant,
  }) => TutorSession(
    id: completedAt.toIso8601String(),
    problem: problem,
    startedAt: completedAt.subtract(const Duration(minutes: 10)),
    completedAt: completedAt,
    outcome: SessionOutcome(
      solved: true,
      hintsUsed: maxHint,
      maxHintLevel: maxHint,
      wrongAttempts: 0,
      variantCorrect: variant,
    ),
  );

  MistakeEntry mistake(
    String kp,
    DateTime createdAt, {
    DateTime? due,
    DateTime? masteredAt,
  }) => MistakeEntry(
    id: '$kp-$createdAt',
    problem: problem,
    source: MistakeSource.tutor,
    knowledgePointIds: [kp],
    createdAt: createdAt,
    masteredAt: masteredAt,
    review: ReviewState(dueAt: due ?? now.add(const Duration(days: 1))),
  );

  test('按本周数据统计，并按错题数排出薄弱知识点', () {
    final report = const WeeklyReportBuilder().build(
      now: now,
      sessions: [
        session(DateTime(2026, 9, 29, 20), maxHint: 1, variant: true),
        session(DateTime(2026, 9, 30, 20), maxHint: 3, variant: false),
        session(DateTime(2026, 9, 25, 20), maxHint: 0), // 上周，不计入
      ],
      mistakes: [
        mistake('m7a-linear-eq-app', DateTime(2026, 9, 29)),
        mistake('m7a-linear-eq-app', DateTime(2026, 9, 30)),
        mistake('m8b-pythagorean', DateTime(2026, 9, 30)),
        mistake(
          'm9a-circle',
          DateTime(2026, 9, 20),
          masteredAt: DateTime(2026, 9, 29),
        ),
      ],
      usageByDay: {
        '2026-09-27': 3600,
        '2026-09-28': 1800,
        '2026-09-29': 30,
        '2026-09-30': 2400,
      },
    );

    expect(report.studyDays, 2, reason: '不足 1 分钟的一天不算学习日；上周日不计入');
    expect(report.totalMinutes, (1800 + 30 + 2400) ~/ 60);
    expect(report.sessionsCompleted, 2);
    expect(report.independentRate, 0.5);
    expect(report.variantCorrectRate, 0.5);
    expect(report.newlyMastered, 1);
    expect(report.weakPoints.first.knowledgePointId, 'm7a-linear-eq-app');
    expect(report.weakPoints.first.count, 2);
    expect(report.suggestions.first, isA<FocusOnWeakPoint>());
  });

  test('没有任何学习记录时，建议家长提醒孩子开始使用', () {
    final report = const WeeklyReportBuilder().build(
      now: now,
      sessions: const [],
      mistakes: const [],
      usageByDay: const {},
    );
    expect(report.independentRate, isNull);
    expect(report.suggestions.single, isA<StartUsing>());
  });

  test('待复习积压较多时提醒家长', () {
    final report = const WeeklyReportBuilder().build(
      now: now,
      sessions: [session(DateTime(2026, 9, 29, 20), maxHint: 0)],
      mistakes: [
        for (var i = 0; i < 10; i++)
          mistake('kp$i', DateTime(2026, 9), due: DateTime(2026, 9, 29)),
      ],
      usageByDay: const {},
    );
    expect(report.suggestions.whereType<ReviewBacklog>().single.dueCount, 10);
  });
}
