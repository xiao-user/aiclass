import 'dart:convert';
import 'dart:io';

import 'package:aiclass_pad/features/learning/learning.dart';
import 'package:aiclass_pad/shared/domain/enums.dart';
import 'package:aiclass_pad/shared/domain/knowledge_point.dart';
import 'package:flutter_test/flutter_test.dart';

import 'kp_graph_test.dart' show smallGraph;

List<KnowledgePoint> realCatalog() {
  final json = jsonDecode(
    File('assets/data/knowledge_points.json').readAsStringSync(),
  ) as Map<String, dynamic>;
  return (json['points'] as List<dynamic>)
      .cast<Map<String, dynamic>>()
      .map(KnowledgePoint.fromJson)
      .toList();
}

void main() {
  group('学期', () {
    test('章节名的第二个字决定上册还是下册', () {
      const upper = KnowledgePoint(
        id: 'a',
        name: 'a',
        grade: Grade.grade7,
        chapter: '七上 第一章 有理数',
      );
      const lower = KnowledgePoint(
        id: 'b',
        name: 'b',
        grade: Grade.grade7,
        chapter: '七下 第五章 相交线与平行线',
      );
      expect(upper.term, Term.upper);
      expect(lower.term, Term.lower);
      expect(upper.chapterNumber, '第一章');
      const odd = KnowledgePoint(
        id: 'c',
        name: 'c',
        grade: Grade.grade7,
        chapter: '综合',
      );
      expect(odd.term, Term.upper);
      expect(odd.chapterNumber, '综合');
    });
  });

  group('真实的 31 个知识点', () {
    final points = realCatalog();
    final layout = GraphLayout.compute(points);

    test('每个点都有位置，位置互不重叠', () {
      expect(layout.positions.keys.toSet(), {for (final p in points) p.id});
      final centers = layout.positions.values.toList();
      for (var i = 0; i < centers.length; i++) {
        for (var j = i + 1; j < centers.length; j++) {
          expect(
            (centers[i] - centers[j]).distance,
            greaterThanOrEqualTo(GraphLayout.nodeDiameter + 8),
            reason: '${centers[i]} 和 ${centers[j]} 太近',
          );
        }
      }
    });

    test('一共 6 列：七上、七下、八上、八下、九上、九下，从左到右', () {
      expect(layout.columns, hasLength(6));
      expect(
        [for (final c in layout.columns) (c.grade, c.term)],
        [
          (Grade.grade7, Term.upper),
          (Grade.grade7, Term.lower),
          (Grade.grade8, Term.upper),
          (Grade.grade8, Term.lower),
          (Grade.grade9, Term.upper),
          (Grade.grade9, Term.lower),
        ],
      );
      for (var i = 1; i < layout.columns.length; i++) {
        expect(
          layout.columns[i].bounds.left,
          greaterThanOrEqualTo(layout.columns[i - 1].bounds.right - 0.01),
        );
      }
    });

    test('节点落在自己那一列里，列内从上到下是教材顺序', () {
      for (final p in points) {
        final column = layout.columns.firstWhere(
          (c) => c.grade == p.grade && c.term == p.term,
        );
        final at = layout.positions[p.id]!;
        expect(column.bounds.contains(at), isTrue, reason: p.id);
      }
      final upper7 = [
        for (final p in points)
          if (p.grade == Grade.grade7 && p.term == Term.upper) p.id,
      ];
      final ys = [for (final id in upper7) layout.positions[id]!.dy];
      expect(ys, [...ys]..sort());
    });

    test('章区把同一章的知识点包在一起，并且都在整张图里面', () {
      final chapters = {for (final p in points) p.chapter};
      expect(layout.zones.map((z) => z.chapter).toSet(), chapters);
      final all = Offset.zero & layout.size;
      for (final z in layout.zones) {
        expect(all.inflate(0.01).overlaps(z.bounds), isTrue);
        for (final id in z.kpIds) {
          expect(z.bounds.contains(layout.positions[id]!), isTrue, reason: id);
        }
      }
    });

    test('连线：每条前置关系一条，起点终点都是目录里的点', () {
      final expected = [
        for (final p in points)
          for (final pre in p.prerequisiteIds) (pre, p.id),
      ];
      expect([for (final e in layout.edges) (e.from, e.to)], expected);
    });

    test('真实目录中并列薄弱前置的补学顺序不能解释成直接知识关系', () {
      final graph = KpGraph(points);
      const geometry = 'm7a-geometry-basic';
      const rational = 'm7a-rational';
      const target = 'm7b-coordinate';
      final plan = graph.remedialChain(target, {
        geometry: const KpMastery(kpId: geometry, theta: -1, n: 4),
        rational: const KpMastery(kpId: rational, theta: -1, n: 4),
      });
      expect(plan, [geometry, rational, target]);
      expect(graph.ancestors(target), containsAll([geometry, rational]));
      expect(graph.ancestors(rational), isNot(contains(geometry)));
      expect(graph.ancestors(geometry), isNot(contains(rational)));
      expect(
        layout.edges.any((e) => e.from == geometry && e.to == rational),
        isFalse,
        reason: '补学清单首两项相邻，但既没有直接边也没有先后依赖，渲染不能凭清单新增箭头',
      );
    });

    test('补学高亮保留健康中间节点，两个并列分支不产生虚假关系', () {
      final highlighted = layout.remedialEdges([
        'm7a-geometry-basic',
        'm7a-rational',
        'm7b-coordinate',
      ]);
      expect(
        {for (final e in highlighted) (e.from, e.to)},
        {
          ('m7a-geometry-basic', 'm7b-parallel-lines'),
          ('m7b-parallel-lines', 'm7b-coordinate'),
          ('m7a-rational', 'm7b-coordinate'),
        },
      );
      expect(
        highlighted.map((e) => (e.from, e.to)).toSet().length,
        highlighted.length,
        reason: '共享路径不重复绘制',
      );
      expect(layout.remedialEdges([]), isEmpty);
      expect(layout.remedialEdges(['m7b-coordinate']), isEmpty);
      expect(layout.remedialEdges(['missing', 'm7b-coordinate']), isEmpty);
    });

    test('整张图放得下一块平板：宽高合理', () {
      expect(layout.size.width, lessThan(1500));
      expect(layout.size.height, lessThan(1500));
      expect(layout.size.width, greaterThan(0));
    });

    test('同样的输入，布局完全一样（位置稳定）', () {
      final again = GraphLayout.compute(points);
      expect(again.positions, layout.positions);
      expect(again.size, layout.size);
    });
  });

  group('连线的曲线', () {
    test('跨列：从前置的右边缘出发，到后继的左边缘结束', () {
      const from = Offset(100, 200);
      const to = Offset(500, 300);
      final curve = GraphLayout.curveOf(from, to);
      expect(
        curve.start,
        const Offset(100 + GraphLayout.nodeDiameter / 2, 200),
      );
      expect(curve.end, const Offset(500 - GraphLayout.nodeDiameter / 2, 300));
      expect(curve.control1.dy, curve.start.dy);
      expect(curve.control2.dy, curve.end.dy);
      expect(curve.control1.dx, greaterThan(curve.start.dx));
      expect(curve.control2.dx, lessThan(curve.end.dx));
    });

    test('同列：从前置的下边缘出发，到后继的上边缘结束', () {
      const from = Offset(100, 100);
      const to = Offset(100, 300);
      final curve = GraphLayout.curveOf(from, to);
      expect(
        curve.start,
        const Offset(100, 100 + GraphLayout.nodeDiameter / 2),
      );
      expect(curve.end, const Offset(100, 300 - GraphLayout.nodeDiameter / 2));
    });

    test('后继在前置的左边（图谱数据有问题时）也不会崩，方向反过来', () {
      final curve = GraphLayout.curveOf(
        const Offset(500, 100),
        const Offset(100, 100),
      );
      expect(curve.start.dx, lessThan(500));
      expect(curve.end.dx, greaterThan(100));
    });
  });

  group('小图谱（测试用）', () {
    test('空的目录也能布局', () {
      final empty = GraphLayout.compute(const []);
      expect(empty.positions, isEmpty);
      expect(empty.columns, isEmpty);
    });

    test('指向不存在的前置的连线被忽略', () {
      final layout = GraphLayout.compute(smallGraph().all);
      expect(layout.edges.where((e) => e.from == 'Z-不存在'), isEmpty);
      expect(layout.positions.keys, containsAll(['A', 'F', 'G']));
    });
  });
}
