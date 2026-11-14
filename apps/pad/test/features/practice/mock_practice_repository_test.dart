import 'package:aiclass_pad/features/learning/learning.dart';
import 'package:aiclass_pad/features/practice/data/mock/mock_practice_bank.dart';
import 'package:aiclass_pad/features/practice/data/mock/mock_practice_repository.dart';
import 'package:aiclass_pad/features/practice/domain/practice_models.dart';
import 'package:aiclass_pad/features/practice/domain/practice_repository.dart';
import 'package:aiclass_pad/shared/domain/enums.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final repository = MockPracticeRepository(latency: Duration.zero);

  group('模拟题库', () {
    test('题号不重复，选择题有四个选项且答案是其中之一', () {
      final ids = mockBank.map((e) => e.id).toList();
      expect(ids.toSet().length, ids.length);
      for (final e in mockBank.where((e) => e.type == ProblemType.choice)) {
        expect(e.options, hasLength(4), reason: e.id);
        expect(['a', 'b', 'c', 'd'], contains(e.answer), reason: e.id);
      }
      for (final e in mockBank.where((e) => e.type != ProblemType.choice)) {
        expect(double.tryParse(e.answer), isNotNull, reason: e.id);
      }
    });

    test('每道题的知识点都有对应的年级', () {
      for (final e in mockBank) {
        expect(mockBankGrades.containsKey(e.kp), isTrue, reason: e.id);
      }
    });
  });

  group('提示', () {
    test('每个有题的知识点都有两级提示，两级不一样', () {
      for (final kp in mockBankGrades.keys) {
        final hints = mockHints[kp];
        expect(hints, isNotNull, reason: kp);
        expect(hints, hasLength(2), reason: kp);
        expect(hints![0], isNot(hints[1]), reason: kp);
      }
    });

    test('提示里不含任何一道题的答案（数字、选项字母、"答案是"）', () {
      for (final e in mockBank) {
        for (final hint in mockHints[e.kp]!) {
          expect(hint.contains('答案'), isFalse, reason: '${e.id}: $hint');
          expect(
            RegExp(r'选\s*[A-Da-d]').hasMatch(hint),
            isFalse,
            reason: '${e.id}: $hint',
          );
          if (e.type != ProblemType.choice) {
            expect(hint.contains(e.answer), isFalse, reason: '${e.id}: $hint');
          }
          expect(
            RegExp(r'\d').hasMatch(hint),
            isFalse,
            reason: '提示里不写数字：$hint',
          );
        }
      }
    });

    test('按题给出所在知识点的提示：L1 方向、L2 关键一步', () async {
      final one = await repository.hint('mock-rat-1', 1);
      final two = await repository.hint('mock-rat-1', 2);
      expect(one.level, 1);
      expect(two.level, 2);
      expect(one.hint, mockHints['m7a-rational']![0]);
      expect(two.hint, mockHints['m7a-rational']![1]);
      expect(one.ai, isTrue);
    });

    test('级别超出范围按两头取', () async {
      expect((await repository.hint('mock-rat-1', 0)).level, 1);
      expect((await repository.hint('mock-rat-1', 5)).level, 2);
    });

    test('没有这道题：报错', () {
      expect(() => repository.hint('nope', 1), throwsArgumentError);
    });
  });

  group('判分', () {
    test('选择题：选对', () async {
      final r = await repository.check(
        'mock-rat-1',
        const PlayerAnswer(kind: AnswerKind.choice, value: 'a'),
      );
      expect(r.correct, isTrue);
      expect(r.answerLabel, startsWith('A. '));
      expect(r.solution, isNotEmpty);
      expect(r.kpIds, ['m7a-rational']);
    });

    test('选择题：选错也返回标准答案和解析', () async {
      final r = await repository.check(
        'mock-rat-1',
        const PlayerAnswer(kind: AnswerKind.choice, value: 'b'),
      );
      expect(r.correct, isFalse);
      expect(r.answerLabel, startsWith('A. '));
    });

    test('填空题：数值按等价判（空格、全角负号、分数）', () async {
      Future<bool> ok(String id, String value) async => (await repository.check(
        id,
        PlayerAnswer(kind: AnswerKind.number, value: value),
      )).correct;
      expect(await ok('mock-ops-2', '-13'), isTrue);
      expect(await ok('mock-ops-2', ' −13 '), isTrue);
      expect(await ok('mock-ops-2', '13'), isFalse);
      expect(await ok('mock-pyt-1', '5.0'), isTrue);
      expect(await ok('mock-pyt-1', '10/2'), isTrue);
      expect(await ok('mock-pyt-1', 'abc'), isFalse);
    });

    test('题目里没有答案和解析', () async {
      final problems = await repository.problems(['mock-rat-1']);
      expect(problems.single.stem, isNotEmpty);
      expect(problems.single.toJson().toString(), isNot(contains('solution')));
    });
  });

  group('取题和列表', () {
    test('按题号取，不存在的直接略过', () async {
      final problems = await repository.problems(['mock-rat-1', '不存在']);
      expect(problems.map((p) => p.id), ['mock-rat-1']);
      expect(problems.single.options.map((o) => o.key), ['a', 'b', 'c', 'd']);
    });

    test('一个知识点下的列表，可以按题型和难度筛', () async {
      // 这一章多了 4 道「解简单的一元一次方程」（mock-eq-4～7），逐题推题的演示用
      final all = await repository.listProblems(kp: 'm7a-linear-eq');
      expect(all.total, 7);
      final fill = await repository.listProblems(
        kp: 'm7a-linear-eq',
        type: ProblemType.fill,
      );
      expect(fill.problems.map((p) => p.id), [
        'mock-eq-4',
        'mock-eq-5',
        'mock-eq-7',
        'mock-eq-2',
      ]);
      final hard = await repository.listProblems(
        kp: 'm7a-linear-eq',
        difficulty: 3,
      );
      expect(hard.problems.map((p) => p.id), ['mock-eq-7', 'mock-eq-3']);
    });

    test('每个知识点的题数统计', () async {
      final stats = {for (final s in await repository.kpStats()) s.kp: s};
      expect(stats['m7a-rational']!.total, 3);
      expect(stats['m7a-rational']!.d1, 2);
      expect(stats['m7a-rational']!.choice + stats['m7a-rational']!.fill, 3);
    });
  });

  group('推题', () {
    RecommendQuery query({
      Grade grade = Grade.grade8,
      List<KpMastery> mastery = const [],
      Set<String> seen = const {},
      List<PracticeSetKind> kinds = const [PracticeSetKind.mixed],
      String? kp,
      int seed = 0,
    }) => RecommendQuery(
      grade: grade,
      mastery: mastery,
      seen: seen,
      kinds: kinds,
      kp: kp,
      seed: seed,
    );

    test('只推当前年级和更低年级的知识点', () async {
      final sets = await repository.recommend(
        query(
          grade: Grade.grade7,
          kinds: [PracticeSetKind.mixed, PracticeSetKind.diagnostic],
        ),
      );
      for (final set in sets) {
        for (final p in set.problems) {
          expect(
            mockBankGrades[p.kpIds.first]!.index,
            lessThanOrEqualTo(Grade.grade7.index),
          );
        }
      }
    });

    test('先练证据里最弱的知识点，理由是 weak', () async {
      final sets = await repository.recommend(
        query(
          mastery: [
            const KpMastery(kpId: 'm7a-rational', theta: 1.5, n: 4),
            const KpMastery(kpId: 'm8b-pythagorean', theta: -1.2, n: 3),
          ],
        ),
      );
      final set = sets.single;
      expect(set.focusKp, 'm8b-pythagorean');
      expect(set.reasons.single.code, ReasonCode.weak);
      expect(set.reasons.single.kp, 'm8b-pythagorean');
      expect(set.reasons.single.mastery, isNotNull);
    });

    test('没做过的题才推，题号不重复', () async {
      final first = (await repository.recommend(query())).single;
      final seen = {for (final p in first.problems) p.id};
      final second = (await repository.recommend(query(seen: seen))).single;
      expect(second.problems.where((p) => seen.contains(p.id)), isEmpty);
      expect(
        second.problems.map((p) => p.id).toSet().length,
        second.problems.length,
      );
    });

    test('「换一组」换一个重点', () async {
      final mastery = [
        const KpMastery(kpId: 'm7a-rational', theta: -1, n: 3),
        const KpMastery(kpId: 'm7a-linear-eq', theta: -0.5, n: 3),
      ];
      final a = (await repository.recommend(query(mastery: mastery))).single;
      final b = (await repository.recommend(query(mastery: mastery, seed: 1)))
          .single;
      expect(a.focusKp, isNot(b.focusKp));
    });

    test('一组里的题从易到难，预计答对率在 0～1 之间', () async {
      final set = (await repository.recommend(query())).single;
      final d = set.problems.map((p) => p.difficulty).toList();
      expect(d, [...d]..sort());
      for (final p in set.problems) {
        expect(p.predicted, inInclusiveRange(0, 1));
      }
      expect(set.predictedSuccess, inInclusiveRange(0, 1));
    });

    test('没有任何证据时，挑战组不出现', () async {
      final sets = await repository.recommend(
        query(kinds: [PracticeSetKind.mixed, PracticeSetKind.challenge]),
      );
      expect(sets.map((s) => s.kind), [PracticeSetKind.mixed]);
    });

    test('有稳的知识点时出挑战组：最难的题', () async {
      final sets = await repository.recommend(
        query(
          mastery: [const KpMastery(kpId: 'm7a-rational-ops', theta: 2, n: 5)],
          kinds: [PracticeSetKind.challenge],
        ),
      );
      final set = sets.single;
      expect(set.kind, PracticeSetKind.challenge);
      expect(set.reasons.single.code, ReasonCode.challenge);
      expect(set.problems.map((p) => p.difficulty), contains(3));
    });

    test('摸底：每个知识点一道，理由是 diagnostic', () async {
      final set = (await repository.recommend(
        query(kinds: [PracticeSetKind.diagnostic]),
      )).single;
      expect(set.kind, PracticeSetKind.diagnostic);
      expect(set.reasons.single.code, ReasonCode.diagnostic);
      final kps = set.problems.map((p) => p.kpIds.first).toList();
      expect(kps.toSet().length, kps.length);
    });

    test('练某个知识点（章节）', () async {
      final set = (await repository.recommend(
        query(kinds: [PracticeSetKind.chapter], kp: 'm8b-pythagorean'),
      )).single;
      expect(set.focusKp, 'm8b-pythagorean');
      expect(
        set.problems.every((p) => p.kpIds.contains('m8b-pythagorean')),
        isTrue,
      );
    });

    test('请求能转成网关的格式', () {
      final json = query(
        mastery: [const KpMastery(kpId: 'k', theta: 0.5, n: 2)],
        seen: {'a'},
        kinds: [PracticeSetKind.mixed, PracticeSetKind.challenge],
        seed: 2,
      ).toJson();
      expect(json['grade'], 'grade8');
      expect(json['mastery'], [
        {'kp': 'k', 'theta': 0.5, 'n': 2.0},
      ]);
      expect(json['kinds'], ['mixed', 'challenge']);
      expect(json['seen'], ['a']);
      expect(json['seed'], 2);
      expect(json.containsKey('kp'), isFalse);
    });
  });

  // 模拟题池：和网关一样，AI 出的题只在题库这一格不够时出现（ai-protocol.md 4.11「AI 补的题」）
  group('模拟题池', () {
    test('题号以 ai- 开头、来源是 AI，答案在选项里；考的细则题库里一道都没有', () {
      final bankSkills = {for (final e in mockBank) e.skill};
      for (final e in mockGeneratedItems) {
        expect(e.id, startsWith('ai-'));
        expect(e.origin, ProblemOrigin.ai);
        expect(bankSkills, isNot(contains(e.skill)), reason: e.id);
        if (e.type == ProblemType.choice) {
          final keys = [
            for (var i = 0; i < e.options.length; i++)
              String.fromCharCode(0x61 + i),
          ];
          expect(keys, contains(e.answer), reason: e.id);
        } else {
          expect(double.tryParse(e.answer), isNotNull, reason: e.id);
        }
      }
    });

    test('整章练习：题库的题先用完，AI 题才补进来', () async {
      Future<List<PlannedProblem>> chapter(int size) async =>
          (await repository.recommend(
            RecommendQuery(
              grade: Grade.grade8,
              kinds: const [PracticeSetKind.chapter],
              kp: 'm8a-triangle',
              size: size,
            ),
          )).single.problems;
      final bankCount = mockBank.where((e) => e.kp == 'm8a-triangle').length;
      // 题库的题够：一道 AI 题都没有
      expect(
        (await chapter(bankCount)).map((p) => p.origin),
        everyElement(ProblemOrigin.bank),
      );
      // 不够：题库的题全用上，剩下的位置才是 AI 题
      final more = await chapter(bankCount + 2);
      expect(
        more.where((p) => p.origin == ProblemOrigin.bank),
        hasLength(bankCount),
      );
      expect(more.where((p) => p.origin == ProblemOrigin.ai), hasLength(2));
    });

    test('练题库里没有的细则：一组里是 AI 出的题，标着这个细则', () async {
      final sets = await repository.recommend(
        const RecommendQuery(
          grade: Grade.grade8,
          kinds: [PracticeSetKind.chapter],
          kp: 'm8a-triangle',
          skill: 'm8a-triangle.polygon-concept',
        ),
      );
      final plan = sets.single;
      expect(plan.skill, 'm8a-triangle.polygon-concept');
      expect(plan.skillMatched, 2);
      expect(plan.problems.take(2).map((p) => p.origin), [
        ProblemOrigin.ai,
        ProblemOrigin.ai,
      ]);
    });

    test('取题、判分都带来源；题库概况和题目列表里没有 AI 题', () async {
      final problem = (await repository.problems(['ai-mock00000001'])).single;
      expect(problem.origin, ProblemOrigin.ai);
      expect(problem.answerStatus, 'verified');
      final checked = await repository.check(
        'ai-mock00000001',
        const PlayerAnswer(kind: AnswerKind.number, value: '20'),
        predicted: 0.7,
      );
      expect(checked.correct, isTrue);
      expect(checked.origin, ProblemOrigin.ai);
      expect(checked.evidence, isTrue);
      final stat = (await repository.kpStats()).firstWhere(
        (s) => s.kp == 'm8a-triangle',
      );
      expect(stat.total, mockBank.where((e) => e.kp == 'm8a-triangle').length);
      final listed = await repository.listProblems(kp: 'm8a-triangle');
      expect(
        listed.problems.map((p) => p.origin),
        everyElement(ProblemOrigin.bank),
      );
    });

    test('举报：认识的题照收，不认识的报错', () async {
      await repository.report(
        'ai-mock00000002',
        ProblemReportReason.wrongAnswer,
      );
      await repository.report('mock-tri-1', ProblemReportReason.display);
      expect(
        () => repository.report('nope', ProblemReportReason.other),
        throwsArgumentError,
      );
    });
  });

  group('逐题推题（AI 精准学第一版，模拟版）', () {
    const kp = 'm7a-linear-eq';
    const skill = 'm7a-linear-eq.solve-basic';

    AdaptiveQuery query({
      Map<String, SkillState> skills = const {},
      Set<String> seen = const {},
      List<String> done = const [],
      int size = 6,
      String target = skill,
      String chapter = kp,
    }) => AdaptiveQuery(
      grade: Grade.grade7,
      kp: chapter,
      skill: target,
      skills: skills,
      seen: seen,
      done: done,
      size: size,
    );

    SkillState state(
      double theta, [
      List<SkillObservation> recent = const [],
    ]) => SkillState(theta: theta, n: recent.length.toDouble(), recent: recent);

    test('新学生：出一道预计答对率在合格区间里的题，带难度、细则、选题编号', () async {
      final step = await repository.nextProblem(query()) as AdaptiveItem;
      expect(
        step.problem.predicted,
        inInclusiveRange(EloModel.bandLow, EloModel.bandHigh),
      );
      expect(step.problem.skills, contains(skill));
      expect(step.problem.b, isNotNull);
      expect(step.problem.selection, isNotNull);
      expect(step.problem.focusKp, kp);
      expect(step.reason.code, ReasonCode.skill);
      expect(step.reason.skill, skill);
    });

    test('同样的请求抽到同样的题；做过的题（历史和这一组）不再出', () async {
      final first = await repository.nextProblem(query()) as AdaptiveItem;
      final again = await repository.nextProblem(query()) as AdaptiveItem;
      expect(again.problem.id, first.problem.id);
      final id = first.problem.id;
      for (final q in [
        query(seen: {id}),
        query(done: [id]),
      ]) {
        final next = await repository.nextProblem(q);
        if (next is AdaptiveItem) expect(next.problem.id, isNot(id));
      }
    });

    test('剩下的都太容易：出最难的一道确认；都做过了说题用完了', () async {
      final easy = {skill: state(5)};
      final done = <String>[];
      var last = 0.0;
      while (true) {
        final step = await repository.nextProblem(
          query(skills: easy, done: done, size: 12),
        );
        if (step is AdaptiveStopped) {
          expect(step.reason, AdaptiveStopReason.exhausted);
          break;
        }
        final item = step as AdaptiveItem;
        expect(item.reason.code, ReasonCode.confirm);
        expect(item.problem.role, PlanRole.challenge);
        // 最难的（预计答对率最低的）先出
        expect(item.problem.predicted, greaterThanOrEqualTo(last));
        last = item.problem.predicted;
        done.add(item.problem.id);
        expect(done.length, lessThan(20));
      }
      expect(
        done.length,
        greaterThanOrEqualTo(MockPracticeRepository.adaptiveMinProblems),
      );
    });

    test('剩下的都太难：说太难了，不凑数', () async {
      final step = await repository.nextProblem(
        query(skills: {skill: state(-5)}),
      );
      expect((step as AdaptiveStopped).reason, AdaptiveStopReason.tooHard);
    });

    test('有把握、空转、做满了都停', () async {
      const right = SkillObservation(correct: true, heavy: true);
      const wrong = SkillObservation(correct: false, heavy: true, days: 1);
      final mastered = await repository.nextProblem(
        query(skills: {skill: state(2, List.filled(5, right))}),
      );
      expect((mastered as AdaptiveStopped).reason, AdaptiveStopReason.mastered);
      final spinning = await repository.nextProblem(
        query(skills: {skill: state(0, List.filled(10, wrong))}),
      );
      expect((spinning as AdaptiveStopped).reason, AdaptiveStopReason.spinning);
      final full = await repository.nextProblem(
        query(done: ['a', 'b', 'c'], size: 3),
      );
      expect((full as AdaptiveStopped).reason, AdaptiveStopReason.size);
    });

    test('题不够的细则、不属于这一章的细则开不了逐题模式', () async {
      final counts = <String, int>{};
      for (final e in [...mockBank, ...mockGeneratedItems]) {
        for (final s in {?e.skill, ...e.uses}) {
          counts[s] = (counts[s] ?? 0) + 1;
        }
      }
      final few = counts.entries.firstWhere(
        (e) => e.value < MockPracticeRepository.adaptiveMinProblems,
      );
      expect(
        await repository.nextProblem(
          query(target: few.key, chapter: few.key.split('.').first),
        ),
        isA<AdaptiveUnsupported>(),
      );
      expect(
        await repository.nextProblem(query(chapter: 'm7a-rational')),
        isA<AdaptiveUnsupported>(),
      );
    });
  });
}
