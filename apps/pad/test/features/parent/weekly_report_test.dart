import 'package:aiclass_pad/features/learning/learning.dart';
import 'package:aiclass_pad/features/mistakes/mistakes.dart';
import 'package:aiclass_pad/features/parent/domain/weekly_report.dart';
import 'package:aiclass_pad/features/review/review.dart';
import 'package:aiclass_pad/features/tutor/tutor.dart';
import 'package:aiclass_pad/shared/domain/enums.dart';
import 'package:aiclass_pad/shared/domain/problem.dart';
import 'package:flutter_test/flutter_test.dart';

import '../learning/kp_graph_test.dart' show smallGraph;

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
      independenceEligible: true,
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
    finalAnswer: '标准答案',
    masteredAt: masteredAt,
    review: ReviewState(dueAt: due ?? now.add(const Duration(days: 1))),
  );

  test('按本周数据统计，并按错题数排出薄弱知识点', () {
    final report = const WeeklyReportBuilder().build(
      now: now,
      sessions: [
        session(DateTime(2026, 9, 29, 20), maxHint: 0, variant: true),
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
    expect(report.newlyMastered, 0);
    expect(report.consolidatedMistakes, 1);
    expect(report.weakPoints.first.knowledgePointId, 'm7a-linear-eq-app');
    expect(report.weakPoints.first.count, 2);
    expect(report.suggestions.first, isA<FocusOnWeakPoint>());
  });

  test('少量提示和错误尝试不混入独立完成统计', () {
    final withHint = session(DateTime(2026, 9, 29), maxHint: 1);
    final withWrong = session(DateTime(2026, 9, 30), maxHint: 0).copyWith(
      outcome: const SessionOutcome(
        solved: true,
        hintsUsed: 0,
        maxHintLevel: 0,
        wrongAttempts: 1,
      ),
    );
    final report = const WeeklyReportBuilder().build(
      now: now,
      sessions: [withHint, withWrong],
      mistakes: const [],
      usageByDay: const {},
    );
    expect(report.independentCompleted, 0);
    expect(report.sessionsCompleted, 2);
  });

  test('仅一次讲题时展示样本量，不生成高独立率表扬结论', () {
    final report = const WeeklyReportBuilder().build(
      now: now,
      sessions: [session(DateTime(2026, 9, 29), maxHint: 0)],
      mistakes: const [],
      usageByDay: const {},
    );
    expect(report.independentCompleted, 1);
    expect(report.sessionsCompleted, 1);
    expect(report.suggestions.whereType<PraiseIndependence>(), isEmpty);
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

  group('练习与掌握', () {
    PracticeRecord record(
      String id,
      PracticeOutcome outcome, {
      PracticeSource source = PracticeSource.recommend,
      String? setId,
      DateTime? at,
    }) => PracticeRecord(
      id: id,
      problemId: 'p-$id',
      kpIds: const ['A'],
      outcome: outcome,
      difficulty: 2,
      type: ProblemType.fill,
      source: source,
      at: at ?? DateTime(2026, 9, 29, 20),
      setId: setId,
    );

    WeeklyReport build({
      List<PracticeRecord> practice = const [],
      LearningSnapshot? learning,
    }) => const WeeklyReportBuilder().build(
      now: now,
      sessions: const [],
      mistakes: const [],
      usageByDay: const {},
      practice: practice,
      learning: learning,
    );

    test('本周练了几组、做了几题、答对率；跳过的、讲题和复习的、上周的都不算', () {
      final report = build(
        practice: [
          record('1', PracticeOutcome.independent, setId: 's1'),
          record('2', PracticeOutcome.helped, setId: 's1'),
          record('3', PracticeOutcome.wrong, setId: 's2'),
          record(
            '4',
            PracticeOutcome.skipped,
            source: PracticeSource.challenge,
            setId: 's2',
          ),
          record(
            '5',
            PracticeOutcome.independent,
            source: PracticeSource.tutor,
          ),
          record(
            '6',
            PracticeOutcome.independent,
            source: PracticeSource.review,
          ),
          record(
            '7',
            PracticeOutcome.independent,
            setId: 's0',
            at: DateTime(2026, 9, 25, 20),
          ),
        ],
      );
      expect(report.practiceSets, 2);
      expect(report.practiceAnswered, 3);
      expect(report.practiceRate, closeTo(2 / 3, 1e-9), reason: '带提示答对也算对');
    });

    test('答前 AI 带练和用提示后答错均保留辅助完成题量', () {
      final report = build(
        practice: [
          record('1', PracticeOutcome.independent, setId: 's1').copyWith(
            viaTutor: true,
            evidenceKind: EvidenceKind.activityOnly,
            evidenceApplied: false,
          ),
          record(
            '2',
            PracticeOutcome.wrong,
            setId: 's1',
          ).copyWith(hintLevel: 1),
        ],
      );
      expect(report.practiceSets, 1);
      expect(report.practiceAnswered, 2);
      expect(report.assistedPracticeAnswered, 2);
    });

    test('没做练习：组数 0、答对率没有（界面显示"本周还没有做练习"）', () {
      final report = build();
      expect(report.practiceSets, 0);
      expect(report.practiceRate, isNull);
      expect(report.masteredPoints, isEmpty);
      expect(report.stuckPoints, isEmpty);
    });

    test('本周新掌握的知识点：通过了 30 天复习的，上周的不算', () {
      final snapshot = LearningSnapshot(
        mastery: {
          'A': KpMastery(
            kpId: 'A',
            theta: 2,
            n: 6,
            masteredAt: DateTime(2026, 9, 29),
          ),
          'B': KpMastery(
            kpId: 'B',
            theta: 2,
            n: 6,
            masteredAt: DateTime(2026, 9, 20),
          ),
          'C': const KpMastery(kpId: 'C', theta: 1, n: 3),
        },
        graph: smallGraph(),
        grade: Grade.grade8,
        now: now,
      );
      expect(build(learning: snapshot).masteredPoints, ['A']);
      expect(build(learning: snapshot).newlyMastered, 1);
    });

    test('仍在卡点的知识点：最近连续答错、并且前置也弱；建议里有"留意卡点"', () {
      final snapshot = LearningSnapshot(
        mastery: {
          // 前置"运算"掌握得差（有证据、掌握度低）
          'B': const KpMastery(kpId: 'B', theta: -1.5, n: 4),
          // "因式分解"最近三次错了两次
          'C': const KpMastery(
            kpId: 'C',
            theta: -1,
            n: 4,
            recent: [false, true, false],
          ),
          // "有理数"没有证据，不会被算进去
        },
        graph: smallGraph(),
        grade: Grade.grade8,
        now: now,
      );
      expect(snapshot.stuck, ['C'], reason: '先确认这个测试造出来的确实是卡点');

      final report = build(learning: snapshot);
      expect(report.stuckPoints, ['C']);
      expect(
        report.suggestions
            .whereType<FocusOnStuckPoint>()
            .single
            .knowledgePointId,
        'C',
      );
    });

    test('只是错得多、但前置都没问题，不算卡点', () {
      final snapshot = LearningSnapshot(
        mastery: {
          'C': const KpMastery(
            kpId: 'C',
            theta: -1,
            n: 4,
            recent: [false, false, false],
          ),
        },
        graph: smallGraph(),
        grade: Grade.grade8,
        now: now,
      );
      expect(snapshot.stuck, isEmpty);
      final report = build(learning: snapshot);
      expect(report.stuckPoints, isEmpty);
      expect(report.suggestions.whereType<FocusOnStuckPoint>(), isEmpty);
    });

    test('做过练习就不再建议"提醒孩子开始使用"', () {
      expect(
        build(practice: [record('1', PracticeOutcome.independent, setId: 's1')])
            .suggestions
            .whereType<StartUsing>(),
        isEmpty,
      );
      expect(build().suggestions.single, isA<StartUsing>());
    });
  });
  test('服务失败或不确定收尾不计解题成就和独立率', () {
    final valid = session(now, maxHint: 0);
    final failed = valid.copyWith(
      id: 'unverified',
      outcome: valid.outcome!.copyWith(evidenceEligible: false),
    );
    final report = const WeeklyReportBuilder().build(
      now: now,
      sessions: [valid, failed],
      mistakes: [],
      usageByDay: {},
    );
    expect(report.sessionsCompleted, 1);
    expect(report.independentCompleted, 1);
    expect(report.independentRate, 1);
  });
}
