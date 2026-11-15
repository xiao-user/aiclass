import 'package:aiclass_pad/features/learning/learning.dart';
import 'package:aiclass_pad/features/review/review.dart';
import 'package:aiclass_pad/shared/domain/enums.dart';
import 'package:aiclass_pad/shared/domain/knowledge_point.dart';
import 'package:flutter_test/flutter_test.dart';

/// 多科目用到的纯逻辑：学期、"现在该学的这一章"、科目没有的年级怎么退、按科目看学情
/// （docs/tech/multi-subject.md 第 6.2 节）。
void main() {
  KnowledgePoint point(
    String id,
    Grade grade,
    String chapter, {
    Subject subject = Subject.chinese,
  }) => KnowledgePoint(
    id: id,
    name: id,
    grade: grade,
    chapter: chapter,
    subject: subject,
  );

  final chinese = [
    point('cn7a-1', Grade.grade7, '七上 第一单元'),
    point('cn7a-2', Grade.grade7, '七上 第二单元'),
    point('cn7b-1', Grade.grade7, '七下 第一单元'),
    point('cn7b-2', Grade.grade7, '七下 第二单元'),
    point('cn8a-1', Grade.grade8, '八上 第一单元'),
  ];

  group('学期', () {
    test('3～8 月是下学期，9 月到次年 2 月是上学期', () {
      expect(termOfMonth(2), Term.upper);
      expect(termOfMonth(3), Term.lower);
      expect(termOfMonth(8), Term.lower);
      expect(termOfMonth(9), Term.upper);
      expect(termOfMonth(12), Term.upper);
    });

    test('九年级全一册算上册；英语单元号里的不换行空格不被拆开', () {
      final physics = point('ph9f-1', Grade.grade9, '九全 第十三章 内能');
      expect(physics.term, Term.upper);
      final english = point('en7a-1', Grade.grade7, '七上 Starter Unit 1 Hello!');
      expect(english.chapterNumber, 'Starter Unit 1');
    });
  });

  group('现在该学的这一章', () {
    test('当前年级、当前学期里第一个还没掌握的章', () {
      expect(
        currentChapter(chinese, grade: Grade.grade7, term: Term.lower),
        'cn7b-1',
      );
      expect(
        currentChapter(
          chinese,
          grade: Grade.grade7,
          term: Term.lower,
          mastered: (kp) => kp == 'cn7b-1',
        ),
        'cn7b-2',
      );
    });

    test('这一册都掌握了取这个年级第一个没掌握的；全掌握了取这个年级的第一章', () {
      expect(
        currentChapter(
          chinese,
          grade: Grade.grade7,
          term: Term.lower,
          mastered: (kp) => kp.startsWith('cn7b'),
        ),
        'cn7a-1',
      );
      expect(
        currentChapter(
          chinese,
          grade: Grade.grade7,
          term: Term.upper,
          mastered: (_) => true,
        ),
        'cn7a-1',
      );
    });

    test('这一科这个年级没有章：null', () {
      expect(
        currentChapter(chinese, grade: Grade.grade9, term: Term.upper),
        isNull,
      );
    });
  });

  group('科目没有的年级', () {
    test('有就是它；没有取不高于它的最高一个；再没有取最低的', () {
      const biology = [Grade.grade7, Grade.grade8];
      const physics = [Grade.grade8, Grade.grade9];
      expect(nearestGrade(biology, Grade.grade8), Grade.grade8);
      expect(nearestGrade(biology, Grade.grade9), Grade.grade8);
      expect(nearestGrade(physics, Grade.grade7), Grade.grade8);
      expect(nearestGrade(const [], Grade.grade9), Grade.grade9);
    });
  });

  group('按科目看学情', () {
    final graph = KpGraph([
      ...chinese,
      point('m7a-x', Grade.grade7, '七上 第一章 x', subject: Subject.math),
    ]);
    final now = DateTime(2026, 11, 14, 9);
    LearningSnapshot snapshot(Map<String, KpMastery> mastery) =>
        LearningSnapshot(
          mastery: mastery,
          graph: graph,
          grade: Grade.grade7,
          now: now,
        );

    test('一科没有证据不影响另一科；推题只带这一科的学情', () {
      final snap = snapshot({
        'm7a-x': const KpMastery(kpId: 'm7a-x', theta: 0.2, n: 3),
        'cn7a-1': const KpMastery(kpId: 'cn7a-1', theta: -0.1, n: 1),
      });
      expect(snap.isEmptyFor(Subject.math), isFalse);
      expect(snap.isEmptyFor(Subject.chinese), isFalse);
      expect(snap.isEmptyFor(Subject.english), isTrue);
      expect(snap.forRequest(subject: Subject.chinese).map((m) => m.kpId), [
        'cn7a-1',
      ]);
      expect(snap.forRequest().map((m) => m.kpId), ['m7a-x', 'cn7a-1']);
      expect(graph.subjectOf('cn7a-1'), Subject.chinese);
      expect(graph.subjectOf('不认识'), Subject.math);
    });

    test('到期复习按科目分开', () {
      final due = ReviewState(dueAt: now.subtract(const Duration(days: 1)));
      final snap = snapshot({
        'm7a-x': KpMastery(kpId: 'm7a-x', theta: 1, n: 4, review: due),
        'cn7a-2': KpMastery(kpId: 'cn7a-2', theta: 1, n: 4, review: due),
      });
      expect(snap.due, ['cn7a-2', 'm7a-x']);
      expect(snap.dueFor(Subject.chinese), ['cn7a-2']);
      expect(snap.dueFor(Subject.math), ['m7a-x']);
    });
  });
}
