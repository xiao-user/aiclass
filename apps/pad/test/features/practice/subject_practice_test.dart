import 'package:aiclass_pad/features/learning/learning.dart';
import 'package:aiclass_pad/features/practice/data/mock/mock_practice_repository.dart';
import 'package:aiclass_pad/features/practice/data/mock/mock_subject_items.dart';
import 'package:aiclass_pad/features/practice/domain/practice_models.dart';
import 'package:aiclass_pad/features/practice/domain/practice_repository.dart';
import 'package:aiclass_pad/shared/domain/enums.dart';
import 'package:flutter_test/flutter_test.dart';

/// 别的科目的练习：请求里带科目、按需出题的进度、模拟服务出题再推题
/// （ai-protocol.md 4.11「别的科目：没题时 AI 出题」）。
void main() {
  group('请求和响应', () {
    test('推题请求：数学不带 subject（老网关照旧），别的科目带', () {
      const math = RecommendQuery(grade: Grade.grade7);
      expect(math.toJson().containsKey('subject'), isFalse);
      const chinese = RecommendQuery(
        grade: Grade.grade7,
        subject: Subject.chinese,
        kinds: [PracticeSetKind.chapter],
        kp: 'cn7a-1',
        skill: 'cn7a-1.2',
      );
      expect(chinese.toJson(), containsPair('subject', 'chinese'));
      expect(chinese.toJson(), containsPair('skill', 'cn7a-1.2'));
      expect(chinese.toJson().containsKey('wrong'), isFalse);
    });

    test('推题请求带错题：只有别的科目带，最多 30 道', () {
      final wrong = [for (var i = 0; i < 40; i++) 'ai-$i'];
      final chinese = RecommendQuery(
        grade: Grade.grade7,
        subject: Subject.chinese,
        wrong: wrong,
      ).toJson();
      expect(chinese['wrong'], wrong.take(RecommendQuery.maxWrong).toList());
      final math = RecommendQuery(grade: Grade.grade7, wrong: wrong).toJson();
      expect(math.containsKey('wrong'), isFalse);
    });

    test('出题请求带错题和这一章的掌握度：有才带', () {
      final query = GenerateQuery(
        subject: Subject.chinese,
        grade: Grade.grade7,
        kp: 'cn7a-1',
        wrong: [for (var i = 0; i < 40; i++) 'ai-$i'],
        mastery: const [KpMastery(kpId: 'cn7a-1', theta: -0.4, n: 3)],
      ).toJson();
      expect(query['wrong'], hasLength(RecommendQuery.maxWrong));
      expect((query['wrong'] as List).take(2), ['ai-0', 'ai-1']);
      expect(query['mastery'], [
        {'kp': 'cn7a-1', 'theta': -0.4, 'n': 3.0},
      ]);
      const plain = GenerateQuery(
        subject: Subject.chinese,
        grade: Grade.grade7,
        kp: 'cn7a-1',
      );
      expect(plain.toJson().containsKey('wrong'), isFalse);
      expect(plain.toJson().containsKey('mastery'), isFalse);
    });

    test('出题请求：省了细则就不带 skill；做过的题最多带 500 道', () {
      final query = GenerateQuery(
        subject: Subject.history,
        grade: Grade.grade8,
        kp: 'his8a-1',
        seen: {for (var i = 0; i < 600; i++) 'ai-$i'},
      );
      final json = query.toJson();
      expect(json['subject'], 'history');
      expect(json['kp'], 'his8a-1');
      expect(json.containsKey('skill'), isFalse);
      expect(json['seen'], hasLength(GenerateQuery.maxSeen));
    });

    test('出题进度：够了没有；不认识的状态当作出不了题', () {
      final ready = GenerateStatus.fromJson({
        'state': 'ready',
        'ready': 6,
        'need': 3,
      });
      expect(ready.state, GenerateState.ready);
      expect(ready.enough, isTrue);
      final generating = GenerateStatus.fromJson({
        'state': 'generating',
        'ready': 1,
        'need': 3,
      });
      expect(generating.enough, isFalse);
      final cap = GenerateStatus.fromJson({
        'state': 'unavailable',
        'ready': 0,
        'need': 3,
        'reason': 'cap',
      });
      expect(cap.state, GenerateState.unavailable);
      expect(cap.reason, GenerateBlocker.cap);
      final odd = GenerateStatus.fromJson({'state': '?', 'reason': '?'});
      expect(odd.state, GenerateState.unavailable);
      expect(odd.reason, isNull);
      expect(odd.focus, isEmpty);
      final focused = GenerateStatus.fromJson({
        'state': 'generating',
        'ready': 0,
        'need': 3,
        'focus': ['ai-1', 'ai-2'],
      });
      expect(focused.focus, ['ai-1', 'ai-2']);
    });
  });

  group('模拟服务按需出题', () {
    test('示例题：数学之外八科每科三道四选一，答案是其中之一', () {
      expect(
        mockSubjectItems.keys.toSet(),
        {...Subject.values}..remove(Subject.math),
      );
      for (final entry in mockSubjectItems.entries) {
        expect(entry.value, hasLength(3), reason: entry.key.name);
        for (final item in entry.value) {
          expect(item.options, hasLength(4), reason: item.stem);
          expect(
            ['a', 'b', 'c', 'd'],
            contains(item.answer),
            reason: item.stem,
          );
          expect(item.solution, isNotEmpty, reason: item.stem);
        }
      }
    });

    test('数学不按需出题', () async {
      final repository = MockPracticeRepository(latency: Duration.zero);
      final status = await repository.generate(
        const GenerateQuery(
          subject: Subject.math,
          grade: Grade.grade7,
          kp: 'm7a-rational',
        ),
      );
      expect(status.state, GenerateState.unavailable);
      expect(status.reason, GenerateBlocker.unknown);
    });

    test('第一次问开始出、下一次出好；推题、取题、判分都走同一条路径', () async {
      final repository = MockPracticeRepository(latency: Duration.zero);
      const query = GenerateQuery(
        subject: Subject.chinese,
        grade: Grade.grade7,
        kp: 'cn7a-1',
      );
      const recommend = RecommendQuery(
        grade: Grade.grade7,
        subject: Subject.chinese,
        kinds: [PracticeSetKind.chapter],
        kp: 'cn7a-1',
      );
      expect(await repository.recommend(recommend), isEmpty);
      final first = await repository.generate(query);
      expect(first.state, GenerateState.generating);
      expect(first.ready, 0);
      final second = await repository.generate(query);
      expect(second.state, GenerateState.ready);
      expect(second.ready, 3);

      final plan = (await repository.recommend(recommend)).single;
      expect(plan.focusKp, 'cn7a-1');
      expect(plan.problems, hasLength(3));
      expect(plan.problems.every((p) => p.origin == ProblemOrigin.ai), isTrue);

      final problems = await repository.problems([
        for (final p in plan.problems) p.id,
      ]);
      expect(problems, hasLength(3));
      expect(problems.first.subject, Subject.chinese);
      expect(problems.first.grade, Grade.grade7);
      expect(problems.first.origin, ProblemOrigin.ai);
      expect(problems.first.options, hasLength(4));

      final item = mockSubjectItems[Subject.chinese]!.first;
      final right = await repository.check(
        problems.first.id,
        PlayerAnswer(kind: AnswerKind.choice, value: item.answer),
      );
      expect(right.correct, isTrue);
      expect(right.solution, item.solution);

      // 这一轮都做过了：再问又要重新出，出来的是新题号
      final seen = {for (final p in plan.problems) p.id};
      final again = await repository.generate(
        GenerateQuery(
          subject: Subject.chinese,
          grade: Grade.grade7,
          kp: 'cn7a-1',
          seen: seen,
        ),
      );
      expect(again.state, GenerateState.generating);
      final refilled = await repository.generate(
        GenerateQuery(
          subject: Subject.chinese,
          grade: Grade.grade7,
          kp: 'cn7a-1',
          seen: seen,
        ),
      );
      expect(refilled.ready, 3);
    });

    test('跟着错题出：照着做错的题出、列出它们；推题时先给照着错题出的题', () async {
      final repository = MockPracticeRepository(latency: Duration.zero);
      const chapter = GenerateQuery(
        subject: Subject.chinese,
        grade: Grade.grade7,
        kp: 'cn7a-1',
      );
      await repository.generate(chapter);
      await repository.generate(chapter); // 整章出了 3 道
      const lesson = GenerateQuery(
        subject: Subject.chinese,
        grade: Grade.grade7,
        kp: 'cn7a-1',
        skill: 'cn7a-1.2',
      );
      await repository.generate(lesson);
      await repository.generate(lesson); // 这一课又出了 3 道
      final done = (await repository.recommend(
        const RecommendQuery(
          grade: Grade.grade7,
          subject: Subject.chinese,
          kinds: [PracticeSetKind.chapter],
          kp: 'cn7a-1',
          skill: 'cn7a-1.2',
          size: 3,
        ),
      )).single;
      // 做了这一课的 3 道；整章先出的 3 道还没做过
      final seen = {for (final p in done.problems) p.id};
      expect(seen.every((id) => id.startsWith('ai-mock-cn7a-1.2-1-')), isTrue);
      final missed = done.problems.first.id; // 这一课做错了一道

      GenerateQuery weak() => GenerateQuery(
        subject: Subject.chinese,
        grade: Grade.grade7,
        kp: 'cn7a-1',
        skill: 'cn7a-1.2',
        seen: seen,
        wrong: [missed, 'ai-elsewhere'],
      );
      final started = await repository.generate(weak());
      expect(started.state, GenerateState.generating);
      expect(started.focus, [missed]);
      final refilled = await repository.generate(weak());
      expect(refilled.ready, 3);
      expect(refilled.focus, isEmpty);

      // 整章推 3 道：照着错题出的 3 道在前（整章先出的 3 道排在后面）
      final plan = (await repository.recommend(
        RecommendQuery(
          grade: Grade.grade7,
          subject: Subject.chinese,
          kinds: const [PracticeSetKind.chapter],
          kp: 'cn7a-1',
          seen: seen,
          size: 3,
          wrong: [missed],
        ),
      )).single;
      expect(
        plan.problems.every((p) => p.id.startsWith('ai-mock-cn7a-1.2-2-')),
        isTrue,
        reason: plan.problems.map((p) => p.id).join(','),
      );
    });

    test('细则的题标着细则；混合的一组只推这一科、这个年级以内的', () async {
      final repository = MockPracticeRepository(latency: Duration.zero);
      const skill = GenerateQuery(
        subject: Subject.physics,
        grade: Grade.grade8,
        kp: 'ph8a-1',
        skill: 'ph8a-1.2',
      );
      await repository.generate(skill);
      expect((await repository.generate(skill)).ready, 3);

      final plan = (await repository.recommend(
        const RecommendQuery(
          grade: Grade.grade8,
          subject: Subject.physics,
          kinds: [PracticeSetKind.chapter],
          kp: 'ph8a-1',
          skill: 'ph8a-1.2',
        ),
      )).single;
      expect(plan.skill, 'ph8a-1.2');
      expect(plan.skillMatched, 3);

      final mixed = await repository.recommend(
        const RecommendQuery(grade: Grade.grade8, subject: Subject.physics),
      );
      expect(mixed.single.focusKp, 'ph8a-1');
      // 别的科目、数学都推不到物理的题
      final chinese = await repository.recommend(
        const RecommendQuery(grade: Grade.grade8, subject: Subject.chinese),
      );
      expect(chinese, isEmpty);
      final math = await repository.recommend(
        const RecommendQuery(grade: Grade.grade8),
      );
      expect(
        math.expand((s) => s.problems).every((p) => !p.id.contains('ph8a')),
        isTrue,
      );
    });
  });
}
