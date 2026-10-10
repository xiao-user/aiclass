import 'dart:convert';
import 'dart:io';

import 'package:aiclass_pad/features/learning/learning.dart';
import 'package:aiclass_pad/shared/data/knowledge_catalog.dart';
import 'package:aiclass_pad/shared/data/skill_catalog.dart';
import 'package:aiclass_pad/shared/domain/knowledge_point.dart';
import 'package:flutter_test/flutter_test.dart';

/// 「展开细则」的地图布局：用真实数据（31 个章级点、285 个细分知识点）。
void main() {
  final points =
      ((jsonDecode(File('assets/data/knowledge_points.json').readAsStringSync())
                  as Map<String, dynamic>)['points']
              as List<dynamic>)
          .cast<Map<String, dynamic>>()
          .map(KnowledgePoint.fromJson)
          .toList();
  final catalog = KnowledgeCatalog(points);
  final skills = SkillCatalog.parse(
    File('assets/data/skill_graph.json').readAsStringSync(),
  );
  final layout = SkillLayout.compute(catalog.all, skills.ofKp);

  test('285 个细则每个都有位置，并且都落在自己的章区里', () {
    expect(layout.nodes.length, skills.all.length);
    for (final skill in skills.all) {
      final rect = layout.nodes[skill.id];
      expect(rect, isNotNull, reason: skill.id);
      final zone = layout.zones.firstWhere(
        (z) => z.blocks.any((b) => b.skillIds.contains(skill.id)),
      );
      expect(
        zone.bounds.contains(rect!.topLeft) &&
            zone.bounds.contains(rect.bottomRight),
        isTrue,
        reason: '${skill.id} 在章区外',
      );
    }
  });

  test('六列；同一列里章区从上到下排、互不重叠；布局放得下所有胶囊', () {
    expect(layout.columns.length, 6);
    for (var c = 0; c < layout.columns.length; c++) {
      final zones = [
        for (final z in layout.zones)
          if (z.column == c) z,
      ];
      expect(zones, isNotEmpty);
      for (var i = 1; i < zones.length; i++) {
        expect(
          zones[i].bounds.top,
          greaterThanOrEqualTo(zones[i - 1].bounds.bottom),
          reason: '列 $c 的章区重叠',
        );
      }
    }
    final area = Offset.zero & layout.size;
    for (final rect in layout.nodes.values) {
      expect(area.contains(rect.topLeft), isTrue);
      expect(area.contains(rect.bottomRight), isTrue);
    }
  });

  test('同一个章级知识点里按教材顺序从上到下排，行距固定', () {
    for (final p in catalog.all) {
      final list = skills.ofKp(p.id);
      for (var i = 1; i < list.length; i++) {
        final a = layout.nodes[list[i - 1].id]!;
        final b = layout.nodes[list[i].id]!;
        expect(b.top - a.top, SkillLayout.rowHeight, reason: list[i].id);
        expect(b.left, a.left);
      }
    }
  });

  test('一章有两个以上章级知识点时，每段前有小标题；只有一个时没有', () {
    for (final zone in layout.zones) {
      final multi = zone.blocks.length > 1;
      for (final block in zone.blocks) {
        expect(block.labelTop != null, multi, reason: zone.chapter);
      }
    }
    // "七上 第一章 有理数"里有"有理数"和"有理数的运算"两段
    final rational = layout.zones.firstWhere((z) => z.chapter.endsWith('有理数'));
    expect(rational.blocks.map((b) => b.kpId), [
      'm7a-rational',
      'm7a-rational-ops',
    ]);
  });

  test('连线数等于先学关系数，端点都有位置', () {
    final expected = skills.all.fold<int>(
      0,
      (sum, s) => sum + s.requires.length,
    );
    expect(layout.edges.length, expected);
    for (final edge in layout.edges) {
      expect(layout.nodes.containsKey(edge.from), isTrue, reason: edge.from);
      expect(layout.nodes.containsKey(edge.to), isTrue, reason: edge.to);
    }
  });

  test('跨列的连线从前一个的右边连到后一个的左边，同一列的弧画在左边的空隙里', () {
    var cross = 0;
    var same = 0;
    for (final edge in layout.edges) {
      final from = layout.nodes[edge.from]!;
      final to = layout.nodes[edge.to]!;
      final curve = SkillLayout.curveOf(from, to);
      if ((to.center.dx - from.center.dx).abs() > SkillLayout.columnWidth / 2) {
        cross++;
        expect(curve.start.dx, from.right);
        expect(curve.end.dx, to.left);
      } else {
        same++;
        expect(curve.start.dx, from.left);
        expect(curve.end.dx, to.left);
        // 弧的控制点都在胶囊左边，不会压在胶囊上
        expect(curve.control1.dx, lessThan(from.left));
        expect(curve.control2.dx, lessThan(to.left));
        expect(
          from.left - curve.control1.dx,
          lessThanOrEqualTo(SkillLayout.gutter),
        );
      }
    }
    expect(cross, greaterThan(20));
    expect(same, greaterThan(100));
  });
}
