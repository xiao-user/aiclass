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

    test('画出来的边是传递约简：被别的路径推出来的边不画，可达关系不变', () {
      final all = {for (final e in layout.edges) (e.from, e.to)};
      final shown = {for (final e in layout.displayEdges) (e.from, e.to)};
      expect(shown.every(all.contains), isTrue, reason: '只少不多');
      expect(layout.displayEdges.length, shown.length, reason: '不重复');

      bool reaches(Set<(String, String)> edges, String from, String to) {
        final seen = <String>{};
        bool walk(String at) {
          if (at == to) return true;
          if (!seen.add(at)) return false;
          return edges.where((e) => e.$1 == at).any((e) => walk(e.$2));
        }

        return walk(from);
      }

      for (final edge in all) {
        expect(
          reaches(shown, edge.$1, edge.$2),
          isTrue,
          reason: '$edge 的可达关系不能丢',
        );
      }
      for (final edge in shown) {
        expect(
          reaches({...shown}..remove(edge), edge.$1, edge.$2),
          isFalse,
          reason: '$edge 还有别的路径可达，不该画',
        );
      }
      // 真实目录里 51 条边有 8 条是多余的，点名几条
      expect(all.length - shown.length, 8);
      expect(shown, isNot(contains(('m7a-rational', 'm7b-real-numbers'))));
      expect(shown, isNot(contains(('m8a-triangle', 'm9a-circle'))));
      expect(shown, contains(('m7a-rational', 'm7a-rational-ops')));
    });

    test('补学高亮只走画出来的边：被约简掉的直接边不亮，走它的路径上的边亮', () {
      final all = {for (final e in layout.edges) (e.from, e.to)};
      final shown = {for (final e in layout.displayEdges) (e.from, e.to)};
      final hidden = all.difference(shown);
      expect(hidden, hasLength(8));
      for (final (from, to) in hidden) {
        final lit = {
          for (final e in layout.remedialEdges([from, to])) (e.from, e.to),
        };
        expect(
          lit,
          isNot(contains((from, to))),
          reason: '$from → $to 没画出来，不该亮',
        );
        expect(lit, isNotEmpty, reason: '$from 到 $to 有别的路径可走');
        expect(lit.every(shown.contains), isTrue, reason: '亮的都是画出来的边');
        expect(lit.any((e) => e.$2 == to), isTrue, reason: '路径通到 $to');
      }
    });

    test('约简只管显示：补学高亮、详情里的前置仍用完整的边和目录数据', () {
      // 整式的乘法与因式分解 → 一元二次方程 的直接边是多余的（经过二次根式也能走到），
      // 但前置列表还是目录里写的那一条，祖先也不变
      final graph = KpGraph(points);
      expect(
        points.firstWhere((p) => p.id == 'm9a-quadratic-eq').prerequisiteIds,
        contains('m8a-polynomial-mult'),
      );
      expect(
        graph.ancestors('m9a-quadratic-eq'),
        contains('m8a-polynomial-mult'),
      );
      expect(
        layout.edges.any(
          (e) => e.from == 'm8a-polynomial-mult' && e.to == 'm9a-quadratic-eq',
        ),
        isTrue,
      );
      final highlighted = layout.remedialEdges([
        'm8a-polynomial-mult',
        'm9a-quadratic-eq',
        'm9a-quadratic-function',
      ]);
      expect(
        {for (final e in highlighted) (e.from, e.to)},
        containsAll([
          ('m8a-polynomial-mult', 'm8b-radical'),
          ('m8b-radical', 'm9a-quadratic-eq'),
          ('m9a-quadratic-eq', 'm9a-quadratic-function'),
        ]),
        reason: '画出来的是走得通的路径，健康的中间章（二次根式）也在上面',
      );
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

  group('传递约简（合成数据）', () {
    KnowledgePoint point(String id, [List<String> pre = const []]) =>
        KnowledgePoint(
          id: id,
          name: id,
          grade: Grade.grade7,
          chapter: '七上 第一章 $id',
          prerequisiteIds: pre,
        );
    Set<(String, String)> shown(List<KnowledgePoint> points) => {
      for (final e in GraphLayout.compute(points).displayEdges) (e.from, e.to),
    };

    test('A→B→C 外加 A→C：只画 A→B、B→C', () {
      expect(
        shown([
          point('a'),
          point('b', ['a']),
          point('c', ['a', 'b']),
        ]),
        {('a', 'b'), ('b', 'c')},
      );
    });

    test('菱形 A→B、A→C、B→D、C→D：一条都不省', () {
      expect(
        shown([
          point('a'),
          point('b', ['a']),
          point('c', ['a']),
          point('d', ['b', 'c']),
        ]),
        {('a', 'b'), ('a', 'c'), ('b', 'd'), ('c', 'd')},
      );
    });

    test('目录里万一有环：有限步结束，不死循环', () {
      final edges = shown([
        point('a', ['b']),
        point('b', ['a']),
      ]);
      expect(edges.length, lessThanOrEqualTo(2));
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
