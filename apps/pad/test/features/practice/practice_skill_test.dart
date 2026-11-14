import 'dart:convert';
import 'dart:io';

import 'package:aiclass_pad/features/learning/learning.dart';
import 'package:aiclass_pad/features/practice/data/mock/mock_practice_bank.dart';
import 'package:aiclass_pad/features/practice/data/mock/mock_practice_repository.dart';
import 'package:aiclass_pad/features/practice/domain/practice_models.dart';
import 'package:aiclass_pad/features/practice/domain/practice_repository.dart';
import 'package:aiclass_pad/features/practice/presentation/practice_labels.dart';
import 'package:aiclass_pad/l10n/generated/app_localizations_zh.dart';
import 'package:aiclass_pad/shared/domain/enums.dart';
import 'package:flutter_test/flutter_test.dart';

/// 「练这个细则」：模拟题库的细则标签、模拟服务的分层选题、请求和响应的格式。
/// 网关那边的同一套规则在 services/ai-gateway/tests/practice/test_policy.py。
void main() {
  final repository = MockPracticeRepository(latency: Duration.zero);

  RecommendQuery query({
    String? kp,
    String? skill,
    Set<String> seen = const {},
    List<KpMastery> mastery = const [],
    List<PracticeSetKind> kinds = const [PracticeSetKind.chapter],
    int? size,
    int seed = 0,
  }) => RecommendQuery(
    grade: Grade.grade7,
    mastery: mastery,
    seen: seen,
    kinds: kinds,
    kp: kp,
    skill: skill,
    size: size,
    seed: seed,
  );

  /// 练 [skill]：它所在的章是点号前面那一段。
  Future<PracticeSetPlan?> practice(
    String skill, {
    Set<String> seen = const {},
    List<KpMastery> mastery = const [],
    int? size,
    int seed = 0,
  }) async {
    final sets = await repository.recommend(
      query(
        kp: skill.split('.').first,
        skill: skill,
        seen: seen,
        mastery: mastery,
        size: size,
        seed: seed,
      ),
    );
    return sets.singleOrNull;
  }

  List<String> ids(PracticeSetPlan plan) => [
    for (final p in plan.problems) p.id,
  ];

  group('模拟题库的细则标签', () {
    final skillIds = {
      for (final s
          in (jsonDecode(
                File('assets/data/skill_graph.json').readAsStringSync(),
              ) as Map<String, dynamic>)['skills']
              as List<dynamic>)
        (s as Map<String, dynamic>)['id'] as String,
    };

    test('每道题都有细则：在技能表里，而且在这道题自己的章下面', () {
      for (final e in mockBank) {
        expect(e.skill, isNotNull, reason: e.id);
        expect(skillIds, contains(e.skill), reason: e.id);
        expect(e.skill!.startsWith('${e.kp}.'), isTrue, reason: e.id);
      }
    });

    test('解答里用到的细则也在技能表里，不重复，也不重复主要考的那个', () {
      for (final e in mockBank) {
        expect(e.uses.toSet(), hasLength(e.uses.length), reason: e.id);
        expect(e.uses, isNot(contains(e.skill)), reason: e.id);
        for (final u in e.uses) {
          expect(skillIds, contains(u), reason: '${e.id} 用到 $u');
        }
      }
    });
  });

  group('练这个细则（模拟服务）', () {
    test('先主要考它的，再解答里用到它的，最后用这一章别的题补', () async {
      // 乘方：ops-1 主要考它；ops-3 的解答里用到它；ops-2 和它不相干，只是这一章的题
      final plan = (await practice('m7a-rational-ops.power'))!;
      expect(plan.kind, PracticeSetKind.chapter);
      expect(plan.focusKp, 'm7a-rational-ops');
      expect(plan.skill, 'm7a-rational-ops.power');
      expect(plan.skillMatched, 2);
      expect(ids(plan), ['mock-ops-1', 'mock-ops-3', 'mock-ops-2']);
    });

    test('主要考它的有几道就排在最前面几道，不按难度重排', () async {
      final plan = (await practice('m7a-rational-ops.mixed-ops'))!;
      expect(plan.skillMatched, 2);
      expect(ids(plan), ['mock-ops-2', 'mock-ops-3', 'mock-ops-1']);
      // 这一组里最简单的一道在最后：标着细则的先出，所以不是从易到难
      expect(plan.problems.last.difficulty, 1);
    });

    test('只被用到、从来不是主要考点的细则也有题', () async {
      final plan = (await practice('m7a-rational-ops.multiply-rational'))!;
      expect(plan.skill, 'm7a-rational-ops.multiply-rational');
      expect(plan.skillMatched, 2);
      expect(ids(plan).take(2), ['mock-ops-2', 'mock-ops-3']);
    });

    test('一组放不下时：数的是选进来的里面有几题标着它', () async {
      final plan = (await practice('m7a-rational-ops.mixed-ops', size: 1))!;
      expect(ids(plan), ['mock-ops-2']);
      expect(plan.skillMatched, 1);
    });

    test('做过的题不再出：标着它的做完一部分，剩下的先出，补的也少了', () async {
      final plan = (await practice(
        'm7a-rational-ops.power',
        seen: {'mock-ops-1'},
      ))!;
      expect(ids(plan), ['mock-ops-3', 'mock-ops-2']);
      expect(plan.skillMatched, 1);
    });

    test('标着它的题都做过了：退回这一章，不假装是细则的题', () async {
      final plan = (await practice(
        'm7a-rational-ops.power',
        seen: {'mock-ops-1', 'mock-ops-3'},
      ))!;
      expect(plan.skill, isNull);
      expect(plan.skillMatched, 0);
      expect(ids(plan), ['mock-ops-2']);
      expect(plan.reasons.single.code, isNot(ReasonCode.skill));
    });

    test('这一章里没有题标着它：退回这一章（普通的「练这一章」）', () async {
      final plan = (await practice('m7a-rational-ops.divide-rational'))!;
      expect(plan.skill, isNull);
      expect(plan.skillMatched, 0);
      expect(plan.focusKp, 'm7a-rational-ops');
      expect(ids(plan).toSet(), {'mock-ops-1', 'mock-ops-2', 'mock-ops-3'});
      expect(plan.reasons.single.code, isNot(ReasonCode.skill));
      // 和不带细则的整章一样：从易到难
      final plain = (await repository.recommend(query(kp: 'm7a-rational-ops')))
          .single;
      expect(ids(plan), ids(plain));
    });

    test('细则不在这一章里：不理它，给这一章的题', () async {
      final sets = await repository.recommend(
        query(kp: 'm7a-rational-ops', skill: 'm7a-rational.opposite-number'),
      );
      final plan = sets.single;
      expect(plan.skill, isNull);
      expect(plan.skillMatched, 0);
      expect(plan.focusKp, 'm7a-rational-ops');
    });

    test('别章的细则，就算这一章有题的解答里用到它，也不算：给整章的题', () async {
      // 解答里用到别的章的知识是常有的事；它不能让别章的细则变成这一章的「练这个细则」
      final custom = MockPracticeRepository(
        latency: Duration.zero,
        bank: [
          for (final e in mockBank)
            if (e.kp == 'm7a-rational-ops') e,
          const MockEntry(
            id: 'cross-1',
            kp: 'm7a-rational-ops',
            skill: 'm7a-rational-ops.power',
            uses: ['m7a-rational.opposite-number'],
            difficulty: 2,
            type: ProblemType.fill,
            stem: '题',
            answer: '1',
            solution: '解',
          ),
        ],
      );
      final plan = (await custom.recommend(
        query(kp: 'm7a-rational-ops', skill: 'm7a-rational.opposite-number'),
      )).single;
      expect(plan.skill, isNull);
      expect(plan.skillMatched, 0);
      expect(ids(plan), contains('cross-1'));
    });

    test('只有「练某一章」看细则，别的种类的组不带它', () async {
      final sets = await repository.recommend(
        query(
          kinds: const [PracticeSetKind.mixed, PracticeSetKind.diagnostic],
          skill: 'm7a-rational-ops.power',
        ),
      );
      expect(sets, isNotEmpty);
      for (final plan in sets) {
        expect(plan.skill, isNull, reason: plan.kind.name);
        expect(plan.skillMatched, 0, reason: plan.kind.name);
      }
    });

    test('理由只有一条「练这个细则」，带着这一章现在的掌握度', () async {
      final plan = (await practice(
        'm7a-rational-ops.power',
        mastery: const [KpMastery(kpId: 'm7a-rational-ops', theta: 0, n: 4)],
      ))!;
      final reason = plan.reasons.single;
      expect(reason.code, ReasonCode.skill);
      expect(reason.kp, 'm7a-rational-ops');
      expect(reason.skill, 'm7a-rational-ops.power');
      expect(reason.mastery, isNotNull);
    });

    test('一组里每道题的预计答对率在 0～1 之间，题号不重复', () async {
      for (final skill in const [
        'm7a-rational-ops.power',
        'm7a-rational.absolute-value',
        'm8b-pythagorean.converse',
      ]) {
        final plan = (await practice(skill))!;
        expect(
          ids(plan).toSet(),
          hasLength(plan.problems.length),
          reason: skill,
        );
        for (final p in plan.problems) {
          expect(p.predicted, inInclusiveRange(0, 1), reason: skill);
        }
        expect(plan.predictedSuccess, inInclusiveRange(0, 1), reason: skill);
      }
    });

    test('组的编号带着细则：同一章的两个细则、整章的组，编号都不一样', () async {
      final power = (await practice('m7a-rational-ops.power'))!;
      final mixed = (await practice('m7a-rational-ops.mixed-ops'))!;
      final plain = (await repository.recommend(query(kp: 'm7a-rational-ops')))
          .single;
      expect({power.id, mixed.id, plain.id}, hasLength(3));
    });

    test('模拟题库里每个有题的细则都能练：标记、顺序、数量对得上', () async {
      for (final skill in {for (final e in mockBank) e.skill!}) {
        final plan = (await practice(skill))!;
        // 这一章的题：题库的题 + 模拟题池里 AI 出的题（题库的题不够一组时补在后面，和网关一样）
        final chapter = [
          ...mockBank,
          ...mockGeneratedItems,
        ].where((e) => e.kp == skill.split('.').first);
        final byId = {for (final e in chapter) e.id: e};
        final tiers = [
          for (final id in ids(plan))
            byId[id]!.skill == skill
                ? 0
                : byId[id]!.uses.contains(skill)
                ? 1
                : 2,
        ];
        expect(plan.skill, skill);
        expect(
          plan.skillMatched,
          tiers.where((t) => t < 2).length,
          reason: skill,
        );
        expect(plan.skillMatched, greaterThanOrEqualTo(1), reason: skill);
        expect(tiers, [...tiers]..sort(), reason: skill);
        // 一组最多 6 题：这一章的题不到 6 道就全出（「解一元一次方程」有 7 道，逐题推题的演示用）
        final all = chapter.map((e) => e.id).toSet();
        expect(all.containsAll(ids(plan)), isTrue, reason: skill);
        expect(ids(plan).toSet(), hasLength(ids(plan).length), reason: skill);
        expect(
          ids(plan),
          hasLength(all.length < 6 ? all.length : 6),
          reason: skill,
        );
      }
    });
  });

  group('请求和响应的格式', () {
    test('请求里带着细则；没有细则时不写这个字段', () {
      expect(
        query(kp: 'm7a-rational-ops', skill: 'm7a-rational-ops.power').toJson(),
        containsPair('skill', 'm7a-rational-ops.power'),
      );
      expect(
        query(kp: 'm7a-rational-ops').toJson().containsKey('skill'),
        isFalse,
      );
    });

    test('从学情创建请求时细则也带上', () {
      final snapshot = LearningSnapshot(
        mastery: const {},
        graph: KpGraph(const []),
        grade: Grade.grade7,
        now: DateTime(2026, 10, 10),
      );
      final request = RecommendQuery.from(
        snapshot,
        seen: const {},
        kinds: const [PracticeSetKind.chapter],
        kp: 'm7a-rational-ops',
        skill: 'm7a-rational-ops.power',
      );
      expect(request.skill, 'm7a-rational-ops.power');
      expect(request.toJson()['skill'], 'm7a-rational-ops.power');
    });

    // 下面的 JSON 和 docs/tech/ai-protocol.md 4.11 里的例子是一个格式：
    // 没有细则时响应里没有 skill 字段，skillMatched 一直在
    final skillSet = <String, dynamic>{
      'id': 'set_9',
      'kind': 'chapter',
      'focusKp': 'm9a-circle',
      'predictedSuccess': 0.72,
      'skill': 'm9a-circle.perpendicular-diameter',
      'skillMatched': 5,
      'reasons': [
        {
          'code': 'skill',
          'kp': 'm9a-circle',
          'skill': 'm9a-circle.perpendicular-diameter',
          'mastery': 40,
        },
      ],
      'problems': [
        {
          'id': 'cmm-1',
          'kp': ['m9a-circle'],
          'focusKp': 'm9a-circle',
          'difficulty': 2,
          'type': 'choice',
          'role': 'focus',
          'predicted': 0.7,
        },
      ],
    };

    test('解析「练这个细则」的一组', () {
      final plan = PracticeSetPlan.fromJson(skillSet);
      expect(plan.skill, 'm9a-circle.perpendicular-diameter');
      expect(plan.skillMatched, 5);
      expect(plan.reasons.single.code, ReasonCode.skill);
      expect(plan.reasons.single.skill, 'm9a-circle.perpendicular-diameter');
    });

    test('存下来再读出来不变（做到一半的练习存的就是这一组）', () {
      final plan = PracticeSetPlan.fromJson(skillSet);
      expect(PracticeSetPlan.fromJson(plan.toJson()), plan);
    });

    test('没有细则的组：skill 是 null，skillMatched 是 0；老版本存下的组也一样', () {
      final plain = Map<String, dynamic>.of(skillSet)
        ..remove('skill')
        ..remove('skillMatched')
        ..['reasons'] = [
          {'code': 'weak', 'kp': 'm9a-circle', 'mastery': 40},
        ];
      final plan = PracticeSetPlan.fromJson(plain);
      expect(plan.skill, isNull);
      expect(plan.skillMatched, 0);
      expect(plan.reasons.single.skill, isNull);
    });

    test('理由的文案：写出细则的名字和它在哪一章；没有名字表时退回 id 的名字函数', () {
      final l10n = AppLocalizationsZh();
      const reason = PlanReason(
        code: ReasonCode.skill,
        kp: 'm7a-rational-ops',
        skill: 'm7a-rational-ops.power',
        mastery: 40,
      );
      String name(String id) => switch (id) {
        'm7a-rational-ops' => '有理数的运算',
        'm7a-rational-ops.power' => '有理数的乘方',
        _ => id,
      };
      expect(l10n.planReasonText(reason, name), '专门练「有理数的乘方」，它在「有理数的运算」这一章');
      expect(
        l10n.planReasonText(reason, name, skillNameOf: (id) => '${name(id)}！'),
        contains('「有理数的乘方！」'),
      );
    });
  });
}
