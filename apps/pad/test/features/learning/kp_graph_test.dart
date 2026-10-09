import 'dart:math' as math;

import 'package:aiclass_pad/features/learning/learning.dart';
import 'package:aiclass_pad/shared/domain/enums.dart';
import 'package:aiclass_pad/shared/domain/knowledge_point.dart';
import 'package:flutter_test/flutter_test.dart';

/// 图谱（括号里是年级）：
///   A 有理数(7) → B 运算(7) → C 因式分解(8) → D 分式(8)
///                               C → E 方程(9) → F 二次函数(9)；G 概率(9) 没有前置
KpGraph smallGraph() => KpGraph([
  const KnowledgePoint(id: 'A', name: '有理数', grade: Grade.grade7, chapter: '一'),
  const KnowledgePoint(
    id: 'B',
    name: '运算',
    grade: Grade.grade7,
    chapter: '一',
    prerequisiteIds: ['A'],
  ),
  const KnowledgePoint(
    id: 'C',
    name: '因式分解',
    grade: Grade.grade8,
    chapter: '二',
    prerequisiteIds: ['B'],
  ),
  const KnowledgePoint(
    id: 'D',
    name: '分式',
    grade: Grade.grade8,
    chapter: '二',
    prerequisiteIds: ['C'],
  ),
  const KnowledgePoint(
    id: 'E',
    name: '方程',
    grade: Grade.grade9,
    chapter: '三',
    prerequisiteIds: ['C'],
  ),
  const KnowledgePoint(
    id: 'F',
    name: '二次函数',
    grade: Grade.grade9,
    chapter: '三',
    prerequisiteIds: ['E', 'Z-不存在'],
  ),
  const KnowledgePoint(id: 'G', name: '概率', grade: Grade.grade9, chapter: '四'),
]);

/// 掌握度为 [mastery]、证据量为 [n] 的知识点。
KpMastery m(String id, double mastery, double n) =>
    KpMastery(kpId: id, theta: math.log(mastery / (1 - mastery)), n: n);

void main() {
  final graph = smallGraph();

  test('目录顺序保持不变', () {
    expect(graph.all.map((p) => p.id), ['A', 'B', 'C', 'D', 'E', 'F', 'G']);
  });

  test('前置：不存在的前置被忽略', () {
    expect(graph.prerequisites('F'), ['E']);
    expect(graph.prerequisites('A'), isEmpty);
    expect(graph.prerequisites('不存在'), isEmpty);
  });

  test('祖先：一路往回追，不含自己', () {
    expect(graph.ancestors('F'), {'E', 'C', 'B', 'A'});
    expect(graph.ancestors('D'), {'C', 'B', 'A'});
    expect(graph.ancestors('A'), isEmpty);
    expect(graph.ancestors('G'), isEmpty);
  });

  test('后代：学了它之后才能学的', () {
    expect(graph.descendants('A'), {'B', 'C', 'D', 'E', 'F'});
    expect(graph.descendants('E'), {'F'});
    expect(graph.descendants('G'), isEmpty);
  });

  test('目录里有环也不会死循环', () {
    final cyclic = KpGraph([
      const KnowledgePoint(
        id: 'X',
        name: 'x',
        grade: Grade.grade7,
        chapter: '一',
        prerequisiteIds: ['Y'],
      ),
      const KnowledgePoint(
        id: 'Y',
        name: 'y',
        grade: Grade.grade7,
        chapter: '一',
        prerequisiteIds: ['X'],
      ),
    ]);
    expect(cyclic.ancestors('X'), {'Y'});
    expect(cyclic.descendants('X'), {'Y'});
  });

  group('卡点', () {
    test('沿前置一路往回追，找到有证据证明偏弱的祖先里最弱的', () {
      final mastery = {
        'A': m('A', 0.55, 3),
        'B': m('B', 0.3, 4),
        'C': m('C', 0.5, 3),
      };
      expect(graph.weakAncestor('F', mastery), 'B');
    });

    test('越过中间那些没问题的点（多跳）', () {
      final mastery = {'A': m('A', 0.3, 5), 'B': m('B', 0.9, 5)};
      expect(graph.weakAncestor('D', mastery), 'A');
    });

    test('证据不足 2 次的不算（没练过的上游只是"可能"）', () {
      final mastery = {'B': m('B', 0.2, 1)};
      expect(graph.weakAncestor('F', mastery), isNull);
    });

    test('已经够好（≥ 60%）的不算', () {
      final mastery = {'B': m('B', 0.65, 6)};
      expect(graph.weakAncestor('F', mastery), isNull);
    });

    test('一样弱时取编号靠前的，结果稳定', () {
      final mastery = {'A': m('A', 0.4, 4), 'B': m('B', 0.4, 4)};
      expect(graph.weakAncestor('D', mastery), 'A');
    });

    test('没有前置就没有卡点', () {
      expect(graph.weakAncestor('G', {'A': m('A', 0.1, 9)}), isNull);
    });
  });

  group('补学顺序', () {
    test('前置在前、目标在最后', () {
      final mastery = {
        'A': m('A', 0.3, 4),
        'B': m('B', 0.4, 4),
        'C': m('C', 0.5, 4),
      };
      expect(graph.remedialChain('F', mastery), ['A', 'B', 'C', 'F']);
    });

    test('没有薄弱的前置，只有目标自己', () {
      expect(graph.remedialChain('F', const {}), ['F']);
    });

    test('只列偏弱的，健康的前置不列', () {
      final mastery = {'A': m('A', 0.3, 4), 'B': m('B', 0.9, 6)};
      expect(graph.remedialChain('D', mastery), ['A', 'D']);
    });
  });
}
