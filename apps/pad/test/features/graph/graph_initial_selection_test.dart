import 'package:aiclass_pad/features/graph/domain/graph_initial_selection.dart';
import 'package:aiclass_pad/features/learning/learning.dart';
import 'package:aiclass_pad/shared/domain/enums.dart';
import 'package:aiclass_pad/shared/domain/knowledge_point.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final now = DateTime(2026, 10, 26);
  const points = [
    KnowledgePoint(
      id: 'first',
      name: '首章',
      grade: Grade.grade7,
      chapter: '七上 第一章',
    ),
    KnowledgePoint(
      id: 'second',
      name: '次章',
      grade: Grade.grade7,
      chapter: '七下 第一章',
    ),
    KnowledgePoint(
      id: 'third',
      name: '后章',
      grade: Grade.grade8,
      chapter: '八上 第一章',
    ),
  ];
  String? select(
    List<KpMastery> records, {
    Grade grade = Grade.grade7,
    Term term = Term.upper,
  }) => initialGraphChapter(
    LearningSnapshot(
      mastery: {for (final m in records) m.kpId: m},
      graph: KpGraph(points),
      grade: grade,
      now: now,
    ),
    grade: grade,
    term: term,
  );

  test('无有效作答时按当前年级学期首章，再回退年级与全目录', () {
    expect(select([]), 'first');
    expect(select([], term: Term.lower), 'second');
    expect(select([], grade: Grade.grade8, term: Term.lower), 'third');
    expect(select([], grade: Grade.grade9), 'first');
    expect(select([KpMastery(kpId: 'third', theta: 0, lastAt: now)]), 'first');
  });
  test('最近有效学习记录优先，可跨年级学期，完成态同样能被选中', () {
    expect(
      select([
        KpMastery(
          kpId: 'first',
          theta: 0,
          n: 3,
          lastAt: now.subtract(const Duration(days: 1)),
        ),
        KpMastery(kpId: 'third', theta: 2, n: 5, lastAt: now, masteredAt: now),
      ]),
      'third',
    );
  });
  test('时间相同时先选进行中，再按教材顺序，结果不取决于数据库顺序', () {
    expect(
      select([
        KpMastery(kpId: 'third', theta: 2, n: 5, lastAt: now, masteredAt: now),
        KpMastery(kpId: 'second', theta: 0, n: 3, lastAt: now),
        KpMastery(kpId: 'first', theta: 0, n: 3, lastAt: now),
      ]),
      'first',
    );
  });
  test('忽略已删除知识点，有时间记录优先于缺失时间的有效证据', () {
    expect(
      select([
        KpMastery(kpId: 'removed', theta: 0, n: 3, lastAt: now),
        const KpMastery(kpId: 'first', theta: 0, n: 3),
        KpMastery(kpId: 'second', theta: 0, n: 3, lastAt: now),
      ]),
      'second',
    );
  });
}
