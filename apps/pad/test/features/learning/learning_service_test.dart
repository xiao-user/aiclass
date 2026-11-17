import 'package:aiclass_pad/core/storage/app_database.dart';
import 'package:aiclass_pad/features/learning/data/local_learning_repository.dart';
import 'package:aiclass_pad/features/learning/learning.dart';
import 'package:aiclass_pad/features/review/review.dart';
import 'package:aiclass_pad/shared/domain/enums.dart';
import 'package:aiclass_pad/shared/domain/knowledge_point.dart';
import 'package:flutter_test/flutter_test.dart';

import 'kp_graph_test.dart' show smallGraph;

void main() {
  late AppDatabase database;
  late LocalLearningRepository repository;
  late DateTime now;
  late LearningService service;

  setUp(() async {
    database = await AppDatabase.inMemory();
    repository = LocalLearningRepository(database);
    now = DateTime(2026, 10, 1, 9);
    service = LearningService(
      repository: repository,
      graph: smallGraph(),
      grade: Grade.grade8,
      now: () => now,
    );
  });

  tearDown(() => database.db.close());

  var counter = 0;
  PracticeRecord answer(
    List<String> kps,
    PracticeOutcome outcome, {
    String? problemId,
    int difficulty = 2,
    ProblemType type = ProblemType.fill,
    DateTime? at,
  }) => PracticeRecord(
    id: 'r${counter++}',
    problemId: problemId ?? 'p$counter',
    kpIds: kps,
    outcome: outcome,
    difficulty: difficulty,
    type: type,
    source: PracticeSource.recommend,
    at: at ?? now,
  );

  group('记录作答', () {
    test('一次独立答对：这个知识点有了证据，掌握度从先验上升', () async {
      final before = await service.snapshot();
      expect(before.isEmpty, isTrue);
      expect(before.masteryOf('C'), isNull);

      final after = await service.record(
        answer(['C'], PracticeOutcome.independent),
      );
      expect(after.isEmpty, isFalse);
      expect(after.hasEvidence('C'), isTrue);
      // 八年级学生做八年级的点：先验 -0.4，掌握度 ≈ 40%；答对之后更高
      expect(after.masteryOf('C')!, greaterThan(0.4));
      expect(after.evidenceOf('C'), 1);
    });

    test('低年级的点先验更高：同样答对一次，掌握度比当前年级的点高', () async {
      await service.record(answer(['B'], PracticeOutcome.independent));
      final snap = await service.record(
        answer(['C'], PracticeOutcome.independent),
      );
      expect(snap.masteryOf('B')!, greaterThan(snap.masteryOf('C')!));
    });

    test('答错：掌握度下降，最近记录里是错', () async {
      final snap = await service.record(answer(['C'], PracticeOutcome.wrong));
      expect(snap.masteryOf('C')!, lessThan(0.4));
      expect(snap.mastery['C']!.recent, [false]);
    });

    test('一道题涉及两个知识点：第一个拿 60%，第二个拿 40%', () async {
      final snap = await service.record(
        answer(['C', 'D'], PracticeOutcome.independent),
      );
      expect(snap.evidenceOf('C'), closeTo(0.6, 1e-9));
      expect(snap.evidenceOf('D'), closeTo(0.4, 1e-9));
    });

    test('不在图谱里的知识点被忽略，其余照常更新', () async {
      final snap = await service.record(
        answer(['不存在', 'C'], PracticeOutcome.independent),
      );
      expect(snap.mastery.keys, ['C']);
      // 图谱里只剩一个点，拿全部份额
      expect(snap.evidenceOf('C'), 1);
    });

    test('跳过：只留记录，不更新学情', () async {
      final snap = await service.record(
        answer(['C'], PracticeOutcome.skipped, problemId: 'skip-1'),
      );
      expect(snap.isEmpty, isTrue);
      expect(await service.seenProblemIds(), contains('skip-1'));
    });

    test('同一道题 24 小时内只计一次证据：先到的算', () async {
      await service.record(
        answer(['C'], PracticeOutcome.wrong, problemId: 'same'),
      );
      final first = (await service.snapshot()).masteryOf('C')!;
      // 随后让 AI 带着讲一遍（独立答对）：不再重复计入
      now = now.add(const Duration(hours: 1));
      final snap = await service.record(
        answer(['C'], PracticeOutcome.independent, problemId: 'same'),
      );
      expect(snap.masteryOf('C'), first);
      expect(snap.evidenceOf('C'), 1);
      expect(await repository.recentRecords(), hasLength(2));
      expect(
        (await repository.recentRecords()).where((r) => r.evidenceApplied),
        hasLength(1),
      );
    });

    test('隔了一天，同一道题可以再计一次', () async {
      await service.record(
        answer(['C'], PracticeOutcome.wrong, problemId: 'same'),
      );
      now = now.add(const Duration(hours: 25));
      final snap = await service.record(
        answer(['C'], PracticeOutcome.independent, problemId: 'same'),
      );
      expect(snap.evidenceOf('C'), 2);
    });

    test('跳过过的题不算证据：之后答了照常计入', () async {
      await service.record(
        answer(['C'], PracticeOutcome.skipped, problemId: 'skipped-first'),
      );
      final snap = await service.record(
        answer(['C'], PracticeOutcome.independent, problemId: 'skipped-first'),
      );
      expect(snap.evidenceOf('C'), 1);
    });

    test('每次作答都留记录：最近做过的题不再推', () async {
      await service.record(
        answer(['C'], PracticeOutcome.independent, problemId: 'a'),
      );
      await service.record(
        answer(['C'], PracticeOutcome.wrong, problemId: 'b'),
      );
      expect(await service.seenProblemIds(), {'a', 'b'});
    });

    test('最近做错、还没做对的题：看每道题最后一次作答，新的在前；跳过的不看；可以只要一科', () async {
      final mixed = LearningService(
        repository: repository,
        graph: KpGraph([
          ...smallGraph().all,
          const KnowledgePoint(
            id: 'cn7a-1',
            name: '春、济南的冬天等',
            grade: Grade.grade7,
            chapter: '七上 第一单元',
            subject: Subject.chinese,
          ),
        ]),
        grade: Grade.grade8,
        now: () => now,
      );
      Future<void> at(int minute, PracticeRecord record) =>
          mixed.record(record.copyWith(at: now.add(Duration(minutes: minute))));
      await at(
        1,
        answer(['cn7a-1'], PracticeOutcome.wrong, problemId: 'fixed'),
      );
      await at(2, answer(['cn7a-1'], PracticeOutcome.wrong, problemId: 'old'));
      await at(3, answer(['C'], PracticeOutcome.wrong, problemId: 'math'));
      await at(
        4,
        answer(['cn7a-1'], PracticeOutcome.tutored, problemId: 'led'),
      );
      await at(
        5,
        answer(['cn7a-1'], PracticeOutcome.helped, problemId: 'fixed'),
      );
      await at(
        6,
        answer(['cn7a-1'], PracticeOutcome.skipped, problemId: 'old'),
      );
      await at(7, answer(['cn7a-1'], PracticeOutcome.wrong, problemId: 'new'));

      // 后来做对了的不算；让 AI 带着做完的算；跳过不改变"还没做对"
      expect(await mixed.wrongProblemIds(), ['new', 'led', 'math', 'old']);
      expect(await mixed.wrongProblemIds(subject: Subject.chinese), [
        'new',
        'led',
        'old',
      ]);
      expect(await mixed.wrongProblemIds(subject: Subject.math), ['math']);
      expect(await mixed.wrongProblemIds(limit: 2), ['new', 'led']);
    });

    test('学情写进存储：重新创建服务还在', () async {
      await service.record(answer(['C'], PracticeOutcome.independent));
      final again = LearningService(
        repository: LocalLearningRepository(database),
        graph: smallGraph(),
        grade: Grade.grade8,
        now: () => now,
      );
      expect((await again.snapshot()).hasEvidence('C'), isTrue);
    });
  });

  test('同一活动 ID 的并发重试只留一次活动和证据', () async {
    final event = answer(['C'], PracticeOutcome.independent);
    await Future.wait([service.record(event), service.record(event)]);
    expect(await repository.recentRecords(), hasLength(1));
    expect((await service.snapshot()).evidenceOf('C'), 1);
  });

  test('原题自评不晋升客观证据或知识点掌握，之后客观判分仍可计入', () async {
    await repository.saveMastery([
      KpMastery(
        kpId: 'C',
        theta: 3,
        n: 8,
        review: ReviewState(level: 5, dueAt: now),
      ),
    ]);
    final subjective =
        answer(['C'], PracticeOutcome.independent, problemId: 'self').copyWith(
          source: PracticeSource.review,
          evidenceKind: EvidenceKind.selfAssessment,
        );
    final snap = await service.record(subjective);
    expect(snap.evidenceOf('C'), 8);
    expect(snap.mastery['C']!.masteredAt, isNull);
    expect(snap.mastery['C']!.review!.level, 5);
    now = snap.mastery['C']!.review!.dueAt;
    final objective = await service.record(
      answer(['C'], PracticeOutcome.independent, problemId: 'self'),
    );
    expect(objective.evidenceOf('C'), 9);
    expect(objective.mastery['C']!.masteredAt, now);
  });

  test('原题自评做错会影响薄弱反馈与复习，不增加客观证据', () async {
    await repository.saveMastery([
      KpMastery(
        kpId: 'C',
        theta: 3,
        n: 8,
        masteredAt: now,
        review: ReviewState(level: 5, dueAt: now.add(const Duration(days: 10))),
      ),
    ]);
    final snap = await service.record(
      answer(['C'], PracticeOutcome.wrong).copyWith(
        source: PracticeSource.review,
        evidenceKind: EvidenceKind.selfAssessment,
      ),
    );
    expect(snap.mastery['C']!.theta, lessThan(3));
    expect(snap.evidenceOf('C'), 8);
    expect(snap.mastery['C']!.masteredAt, isNull);
    expect(snap.mastery['C']!.review!.level, 0);
  });

  test('旧作答 JSON 缺少新字段时保持客观证据的兼容含义', () {
    final json = answer(['C'], PracticeOutcome.independent).toJson()
      ..remove('evidenceKind')
      ..remove('evidenceApplied')
      ..remove('viaTutor');
    final legacy = PracticeRecord.fromJson(json);
    expect(legacy.evidenceKind, EvidenceKind.objective);
    expect(legacy.evidenceApplied, isTrue);
    expect(legacy.viaTutor, isFalse);
  });

  group('学情快照', () {
    Future<LearningSnapshot> practice(
      List<(List<String>, PracticeOutcome)> script,
    ) async {
      late LearningSnapshot snap;
      for (final (kps, outcome) in script) {
        now = now.add(const Duration(minutes: 3));
        snap = await service.record(answer(kps, outcome));
      }
      return snap;
    }

    /// 连续独立答对难题，直到这个知识点达到"有把握"。
    Future<LearningSnapshot> makeSolid(String kp) async {
      var snap = await service.snapshot();
      for (var i = 0; i < 20 && snap.mastery[kp]?.review == null; i++) {
        now = now.add(const Duration(minutes: 3));
        snap = await service.record(
          answer([kp], PracticeOutcome.independent, difficulty: 3),
        );
      }
      expect(snap.mastery[kp]?.review, isNotNull, reason: '20 次独立答对难题还没到有把握');
      return snap;
    }

    test('没练过的点：掌握度是 null，状态是未学，估计值按年级先验', () async {
      final snap = await service.snapshot();
      expect(snap.statusOf('C'), KpStatus.notStarted);
      expect(snap.masteryOf('C'), isNull);
      // 八年级学生：七年级的点大概会，九年级的点没学
      expect(snap.estimateOf('A'), greaterThan(0.6));
      expect(snap.estimateOf('E'), lessThan(0.25));
    });

    test('做过的点：学习中', () async {
      final snap = await practice([
        (['C'], PracticeOutcome.independent),
        (['C'], PracticeOutcome.wrong),
      ]);
      expect(snap.statusOf('C'), KpStatus.learning);
    });

    test('卡点：最近出错 ≥ 2 次，并且某个前置有证据偏弱', () async {
      final snap = await practice([
        (['B'], PracticeOutcome.wrong),
        (['B'], PracticeOutcome.wrong),
        (['B'], PracticeOutcome.wrong),
        (['D'], PracticeOutcome.wrong),
        (['D'], PracticeOutcome.wrong),
      ]);
      expect(snap.statusOf('D'), KpStatus.stuck);
      expect(snap.stuck, ['D']);
    });

    test('只是做错了、前置没问题：不是卡点', () async {
      final snap = await practice([
        (['B'], PracticeOutcome.independent),
        (['B'], PracticeOutcome.independent),
        (['B'], PracticeOutcome.independent),
        (['D'], PracticeOutcome.wrong),
        (['D'], PracticeOutcome.wrong),
      ]);
      expect(snap.statusOf('D'), KpStatus.learning);
      expect(snap.stuck, isEmpty);
    });

    test('有把握：连续独立答对难题到达标', () async {
      final snap = await makeSolid('C');
      expect(snap.statusOf('C'), KpStatus.solid);
      expect(snap.due, isEmpty);
    });

    test('复习到期：有把握的点过了到期日，进入待复习', () async {
      await makeSolid('C');
      now = now.add(const Duration(days: 2));
      final snap = await service.snapshot();
      expect(snap.due, ['C']);
      expect(snap.statusOf('C'), KpStatus.dueReview);
    });

    test('给推题请求用的学情：只含有证据的点，证据多的在前', () async {
      await practice([
        (['B'], PracticeOutcome.independent),
        (['C'], PracticeOutcome.independent),
        (['C'], PracticeOutcome.wrong),
        (['C'], PracticeOutcome.independent),
      ]);
      final items = (await service.snapshot()).forRequest();
      expect(items.map((e) => e.kpId), ['C', 'B']);
      expect(items.first.n, 3);
    });

    test('各状态的数量', () async {
      final snap = await practice([
        (['C'], PracticeOutcome.independent),
      ]);
      final counts = snap.countByStatus();
      expect(counts[KpStatus.learning], 1);
      expect(counts[KpStatus.notStarted], 6);
    });

    test('解释：卡点——最近错了几次，前置只有多少', () async {
      final snap = await practice([
        (['B'], PracticeOutcome.wrong),
        (['B'], PracticeOutcome.wrong),
        (['B'], PracticeOutcome.wrong),
        (['D'], PracticeOutcome.wrong),
        (['D'], PracticeOutcome.independent),
        (['D'], PracticeOutcome.wrong),
        (['D'], PracticeOutcome.wrong),
      ]);
      final why = snap.explain('D');
      expect(why.status, KpStatus.stuck);
      expect(why.recentTotal, 4);
      expect(why.recentWrong, 3);
      expect(why.weakPrerequisite, 'B');
      expect(why.weakPrerequisitePercent, inInclusiveRange(1, 59));
      expect(why.recentAllRight, isFalse);
    });

    test('解释：稳的点——最近都独立做对', () async {
      final snap = await makeSolid('C');
      final why = snap.explain('C');
      expect(why.status, KpStatus.solid);
      expect(why.recentAllRight, isTrue);
      expect(why.weakPrerequisite, isNull);
    });

    test('解释：没练过的点什么证据都没有', () async {
      final why = (await service.snapshot()).explain('E');
      expect(why.status, KpStatus.notStarted);
      expect(why.recentTotal, 0);
      expect(why.evidence, 0);
    });

    test('直接后继', () {
      expect(smallGraph().successors('C'), ['D', 'E']);
      expect(smallGraph().successors('G'), isEmpty);
    });

    test('一组练习前后的变化：第一次有证据的点 before 为 null', () async {
      final before = await service.snapshot();
      final after = await practice([
        (['C'], PracticeOutcome.independent),
        (['C'], PracticeOutcome.independent),
        (['D'], PracticeOutcome.wrong),
      ]);
      final changes = after.changesSince(before, ['C', 'D', 'C', 'G']);
      expect(changes.map((c) => c.kpId), ['C', 'D']); // 去重，没证据的 G 不列
      final c = changes.first;
      expect(c.isNew, isTrue);
      expect(c.delta, 0);
      expect(c.notable, isTrue);
      expect(c.statusBefore, KpStatus.notStarted);
      expect(c.statusAfter, KpStatus.learning);
      expect(c.statusChanged, isTrue);
    });

    test('已有证据的点：变化量是 after − before', () async {
      await practice([
        (['C'], PracticeOutcome.independent),
      ]);
      final before = await service.snapshot();
      final after = await practice([
        (['C'], PracticeOutcome.independent),
        (['C'], PracticeOutcome.independent),
      ]);
      final c = after.changesSince(before, ['C']).single;
      expect(c.isNew, isFalse);
      expect(c.before, closeTo(before.masteryOf('C')!, 1e-9));
      expect(c.delta, greaterThan(0));
    });

    test('微小的变化不算值得一提', () {
      const tiny = MasteryChange(
        kpId: 'C',
        before: 0.60,
        after: 0.61,
        statusBefore: KpStatus.learning,
        statusAfter: KpStatus.learning,
      );
      expect(tiny.notable, isFalse);
    });
  });

  group('本地存储', () {
    test('保存后按知识点读回，再保存同一个点是覆盖', () async {
      await repository.saveMastery([
        const KpMastery(kpId: 'A', theta: 0.5, n: 2),
        const KpMastery(kpId: 'B', theta: -1, n: 1),
      ]);
      await repository.saveMastery([
        const KpMastery(kpId: 'A', theta: 1, n: 3),
      ]);
      final all = await repository.loadMastery();
      expect(all.keys.toSet(), {'A', 'B'});
      expect(all['A']!.theta, 1);
      expect(all['A']!.n, 3);
    });

    test('复习状态和最近记录也能存取', () async {
      final at = DateTime(2026, 10, 1, 9);
      final saved = KpMastery(
        kpId: 'A',
        theta: 1.2,
        n: 5,
        lastAt: at,
        recent: const [true, false, true],
        review: ReviewState(level: 2, dueAt: DateTime(2026, 10, 8)),
        masteredAt: DateTime(2026, 11),
      );
      await repository.saveMastery([saved]);
      expect((await repository.loadMastery())['A'], saved);
    });

    test('学情变化会通知监听者', () async {
      final emitted = <Set<String>>[];
      final sub = repository.watchMastery().listen(
        (m) => emitted.add(m.keys.toSet()),
      );
      await Future<void>.delayed(Duration.zero);
      await repository.saveMastery([
        const KpMastery(kpId: 'A', theta: 0, n: 1),
      ]);
      await Future<void>.delayed(Duration.zero);
      await sub.cancel();
      expect(emitted.first, isEmpty);
      expect(emitted.last, {'A'});
    });

    test('作答记录：新的在前，数量受限', () async {
      for (var i = 0; i < 5; i++) {
        await repository.addRecord(
          answer(
            ['C'],
            PracticeOutcome.independent,
            problemId: 'p$i',
            at: now.add(Duration(minutes: i)),
          ),
        );
      }
      final recent = await repository.recentRecords(limit: 3);
      expect(recent.map((r) => r.problemId), ['p4', 'p3', 'p2']);
      expect(await repository.recentProblemIds(limit: 2), {'p4', 'p3'});
    });

    test('清空学习数据时，学情和练习记录一起清掉', () async {
      await service.record(answer(['C'], PracticeOutcome.independent));
      await database.clearLearningData();
      expect((await service.snapshot()).isEmpty, isTrue);
      expect(await service.seenProblemIds(), isEmpty);
    });
  });

  group('细则学情（AI 精准学第一版的逐题模式）', () {
    PracticeRecord skillAnswer(
      String problemId,
      PracticeOutcome outcome, {
      List<String> skills = const ['C.s1'],
      double? itemB,
      ProblemType type = ProblemType.fill,
      DateTime? at,
    }) => answer(
      ['C'],
      outcome,
      problemId: problemId,
      type: type,
      at: at,
    ).copyWith(skills: skills, itemB: itemB);

    test('由带细则的作答记录重放出来，和 EloModel.replay 一样；不另存一份', () async {
      final first = skillAnswer(
        'p-1',
        PracticeOutcome.independent,
        itemB: 0.3,
        at: now.subtract(const Duration(hours: 2)),
      );
      // 同一道题 24 小时内第二次：证据不生效，也不进细则学情
      final again = skillAnswer(
        'p-1',
        PracticeOutcome.wrong,
        at: now.subtract(const Duration(hours: 1)),
      );
      final plain = answer(['C'], PracticeOutcome.wrong, problemId: 'p-2');
      final tutored = skillAnswer('p-3', PracticeOutcome.tutored);
      final second = skillAnswer(
        'p-4',
        PracticeOutcome.helped,
        skills: const ['C.s1', 'D.s2'],
        type: ProblemType.choice,
      );
      for (final r in [first, again, plain, tutored, second]) {
        await service.record(r);
      }

      final states = await service.skillStates();
      final expected = EloModel.replay(
        [first, second],
        prior: service.skillPrior,
        now: now,
      );
      expect(states.keys.toSet(), {'C.s1', 'D.s2'});
      for (final skill in expected.keys) {
        expect(states[skill]!.theta, closeTo(expected[skill]!.theta, 1e-12));
        expect(states[skill]!.n, expected[skill]!.n);
        expect(states[skill]!.recent, expected[skill]!.recent);
      }
      // 第一次独立做对往上走；第二次用了提示再做对，按没做对算
      expect(states['C.s1']!.recent.map((o) => o.correct), [true, false]);
      expect(states['C.s1']!.recent.first.days, closeTo(2 / 24, 1e-9));
    });

    test('没练过的细则从它所在章的年级先验起步', () {
      // 八年级学生：七年级的章 0.8、八年级的 -0.4、九年级的 -1.6；不认识的章按本年级
      expect(service.skillPrior('B.x'), 0.8);
      expect(service.skillPrior('C.x'), -0.4);
      expect(service.skillPrior('E.x'), -1.6);
      expect(service.skillPrior('unknown.x'), -0.4);
    });
  });
}
