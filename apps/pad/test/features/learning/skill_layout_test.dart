import 'dart:convert';
import 'dart:io';

import 'package:aiclass_pad/features/learning/learning.dart';
import 'package:aiclass_pad/shared/data/knowledge_catalog.dart';
import 'package:aiclass_pad/shared/data/skill_catalog.dart';
import 'package:aiclass_pad/shared/domain/knowledge_point.dart';
import 'package:aiclass_pad/shared/domain/skill.dart';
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

  test('局部有理数恰好包含七个细则，原始直接关系分层，分支居中', () {
    final local = SkillLayout.focused(
      point: catalog.byId('m7a-rational')!,
      allSkills: skills.all,
    );
    const prefix = 'm7a-rational.';
    expect(local.nodes.keys.toSet(), {
      '${prefix}positive-negative',
      '${prefix}rational-classify',
      '${prefix}number-line',
      '${prefix}opposite-number',
      '${prefix}absolute-value',
      '${prefix}compare-rational',
      '${prefix}rational-context',
    });
    expect(local.edges.map((e) => (e.from, e.to)).toSet(), {
      ('${prefix}positive-negative', '${prefix}rational-classify'),
      ('${prefix}rational-classify', '${prefix}number-line'),
      ('${prefix}number-line', '${prefix}opposite-number'),
      ('${prefix}opposite-number', '${prefix}absolute-value'),
      ('${prefix}absolute-value', '${prefix}compare-rational'),
      ('${prefix}absolute-value', '${prefix}rational-context'),
    });
    expect(local.size.width, lessThan(1100));
    expect(local.size.height, lessThan(400));
    final absolute = local.nodes['${prefix}absolute-value']!;
    final comparison = local.nodes['${prefix}compare-rational']!;
    final application = local.nodes['${prefix}rational-context']!;
    expect(
      (comparison.top + application.top) / 2,
      absolute.top,
      reason: '两个后继围绕前置的水平轴展开',
    );
  });

  test('每个局部图无重叠、无越界，包含本点和直接前置，不引入新关系', () {
    for (final point in catalog.all) {
      final local = SkillLayout.focused(point: point, allSkills: skills.all);
      final own = skills.ofKp(point.id);
      final expected = {
        ...own.map((s) => s.id),
        for (final s in own) ...s.requires,
      };
      expect(local.nodes.keys.toSet(), expected, reason: point.id);
      // 按原始目录独立构造有向边全集，既检查多画，也检查漏画和方向颠倒。
      final expectedEdges = {
        for (final skill in skills.all.where((s) => expected.contains(s.id)))
          for (final prerequisite in skill.requires)
            if (expected.contains(prerequisite)) (prerequisite, skill.id),
      };
      expect(
        local.edges.map((e) => (e.from, e.to)).toSet(),
        expectedEdges,
        reason: point.id,
      );
      expect(
        local.edges.length,
        expectedEdges.length,
        reason: '${point.id} 重复边',
      );
      final entries = local.nodes.entries.toList();
      for (var i = 0; i < entries.length; i++) {
        final rect = entries[i].value;
        expect(rect.left, greaterThanOrEqualTo(0));
        expect(rect.top, greaterThanOrEqualTo(0));
        expect(rect.right, lessThanOrEqualTo(local.size.width));
        expect(rect.bottom, lessThanOrEqualTo(local.size.height));
        expect(rect.height, greaterThanOrEqualTo(48));
        for (final b in entries.skip(i + 1)) {
          expect(
            rect.overlaps(b.value),
            isFalse,
            reason: '${entries[i].key} / ${b.key}',
          );
        }
      }
      for (final edge in local.edges) {
        expect(skills.byId(edge.to)!.requires, contains(edge.from));
      }
    }
  });

  test('局部图面对缺失引用和循环仍有限、无重叠，不递归扩张前置', () {
    final local = SkillLayout.focused(
      point: catalog.byId('m7a-rational')!,
      allSkills: [
        const Skill(
          name: 'fixture',
          definition: 'fixture',
          id: 'a',
          kpId: 'm7a-rational',
          requires: ['b', 'missing'],
        ),
        const Skill(
          name: 'fixture',
          definition: 'fixture',
          id: 'b',
          kpId: 'other',
          requires: ['a', 'c'],
        ),
        const Skill(
          name: 'fixture',
          definition: 'fixture',
          id: 'c',
          kpId: 'other',
        ),
      ],
    );
    expect(local.nodes.keys.toSet(), {'a', 'b'});
    expect(local.nodes['a']!.overlaps(local.nodes['b']!), isFalse);
    expect(local.edges.map((e) => (e.from, e.to)).toSet(), {
      ('a', 'b'),
      ('b', 'a'),
    });
    expect(local.size.width.isFinite && local.size.height.isFinite, isTrue);
  });

  test('31 个局部图合起来保留全部有向前置边，包括跨章关系', () {
    final seen = <(String, String)>{};
    for (final point in catalog.all) {
      final local = SkillLayout.focused(point: point, allSkills: skills.all);
      seen.addAll(local.edges.map((edge) => (edge.from, edge.to)));
    }
    expect(seen, {
      for (final skill in skills.all)
        for (final prerequisite in skill.requires) (prerequisite, skill.id),
    });
  });

  /// 有「先要会」时，本章细则的第一列：「先要会」块（行宽 + 两侧内边距）的右边。
  const ownLeftWithForeign =
      SkillLayout.margin +
      SkillLayout.foreignRowWidth +
      2 * SkillLayout.zonePadding;

  /// 一章的细则要先学、但属于别的章的那些细则（目录顺序）。
  List<String> foreignOf(String kpId) {
    final own = skills.ofKp(kpId);
    final ownIds = {for (final s in own) s.id};
    final needed = {for (final s in own) ...s.requires};
    return [
      for (final s in skills.all)
        if (needed.contains(s.id) && !ownIds.contains(s.id)) s.id,
    ];
  }

  test('局部图：别章的先学放在最左边的「先要会」块里，按章分段；本章的细则从第二列起', () {
    var withForeign = 0;
    for (final point in catalog.all) {
      final local = SkillLayout.focused(point: point, allSkills: skills.all);
      final ownIds = {for (final s in skills.ofKp(point.id)) s.id};
      final foreign = foreignOf(point.id);
      final ownLeft = ownIds
          .map((id) => local.nodes[id]!.left)
          .reduce((a, b) => a < b ? a : b);
      if (foreign.isEmpty) {
        expect(local.zones, isEmpty, reason: point.id);
        expect(ownLeft, SkillLayout.margin, reason: point.id);
        continue;
      }
      withForeign++;
      final zone = local.zones.single;
      expect(zone.prerequisites, isTrue, reason: point.id);
      expect(zone.chapter, isEmpty);
      // 按章分段：章的先后 = 目录里的先后，段内也是目录顺序，合起来正好是全部别章的先学
      final chapters = <String>[];
      for (final id in foreign) {
        final kpId = skills.byId(id)!.kpId;
        if (!chapters.contains(kpId)) chapters.add(kpId);
      }
      expect(zone.blocks.map((b) => b.kpId).toList(), chapters);
      expect([for (final b in zone.blocks) ...b.skillIds], foreign);
      var blockBottom = zone.bounds.top;
      for (final block in zone.blocks) {
        final first = local.nodes[block.skillIds.first]!;
        expect(
          block.labelTop! + SkillLayout.blockLabelHeight,
          lessThanOrEqualTo(first.top),
          reason: '${point.id}：章名在它的第一个细则上面',
        );
        expect(block.labelTop, greaterThanOrEqualTo(blockBottom));
        for (final id in block.skillIds) {
          final rect = local.nodes[id]!;
          // 别章的先学是紧凑的一行（不是球形节点）：一样宽、同一列、一个挨一个
          expect(SkillLayout.isForeignRow(rect), isTrue, reason: id);
          expect(rect.left, SkillLayout.margin, reason: id);
          expect(rect.width, SkillLayout.foreignRowWidth, reason: id);
          expect(rect.height, SkillLayout.foreignRowHeight, reason: id);
          expect(rect.top, greaterThanOrEqualTo(blockBottom), reason: id);
          blockBottom = rect.bottom;
          expect(
            zone.bounds.contains(rect.topLeft) &&
                zone.bounds.contains(rect.bottomRight),
            isTrue,
            reason: '${point.id} / $id 在「先要会」块外',
          );
          expect(rect.right, lessThanOrEqualTo(ownLeft), reason: id);
        }
      }
      for (final id in ownIds) {
        expect(
          SkillLayout.isForeignRow(local.nodes[id]!),
          isFalse,
          reason: '$id 是本章的细则，仍是球形节点',
        );
      }
      // 本章细则从「先要会」的右边起：别章的先学不占本章的层
      expect(ownLeft, ownLeftWithForeign, reason: point.id);
      expect(zone.bounds.right, lessThanOrEqualTo(ownLeft), reason: point.id);
      expect(zone.bounds.bottom, lessThanOrEqualTo(local.size.height));
    }
    expect(withForeign, greaterThan(20), reason: '真实数据里大多数章有别章的先学');
  });

  test('局部图：多项式乘法只有一个来自「整式」的先学块，其余细则的层不受它影响', () {
    final point = catalog.byId('m8a-polynomial-mult')!;
    final local = SkillLayout.focused(point: point, allSkills: skills.all);
    final block = local.zones.single.blocks.single;
    expect(block.kpId, 'm7a-algebraic-expr');
    expect(block.skillIds, hasLength(2));
    // 本章里不需要本章别的细则的那些，都排在第一个本章列上
    for (final s in skills.ofKp(point.id)) {
      final ownRequires = s.requires.where(
        (id) => skills.byId(id)!.kpId == point.id,
      );
      if (ownRequires.isEmpty) {
        expect(local.nodes[s.id]!.left, ownLeftWithForeign, reason: s.id);
      }
    }
  });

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
    expect(layout.edges.map((e) => (e.from, e.to)).toSet(), {
      for (final skill in skills.all)
        for (final prerequisite in skill.requires) (prerequisite, skill.id),
    });
    for (final edge in layout.edges) {
      expect(layout.nodes.containsKey(edge.from), isTrue, reason: edge.from);
      expect(layout.nodes.containsKey(edge.to), isTrue, reason: edge.to);
    }
  });

  test('连线从球体边缘连接，方向沿前置关系，列内布线避开名称', () {
    for (final edge in layout.edges) {
      final from = layout.nodes[edge.from]!;
      final to = layout.nodes[edge.to]!;
      final curve = SkillLayout.curveOf(from, to);
      final a = Offset(from.center.dx, from.top + 32);
      final b = Offset(to.center.dx, to.top + 32);
      expect((curve.start - a).distance, closeTo(24, .001));
      expect((curve.end - b).distance, closeTo(24, .001));
      if ((a.dx - b.dx).abs() < 1) {
        expect(curve.control1.dx, lessThan(from.left));
        expect(curve.control2.dx, lessThan(to.left));
      } else {
        expect(curve.start.dx, greaterThan(a.dx));
        expect(curve.end.dx, lessThan(b.dx));
      }
    }
  });

  test('局部图：「先要会」的连线从行的右边中点出发；进入本章细则的球体左边，同列的两行之间绕到右边', () {
    var toOwn = 0, between = 0;
    for (final point in catalog.all) {
      final local = SkillLayout.focused(point: point, allSkills: skills.all);
      for (final edge in local.edges) {
        final from = local.nodes[edge.from]!;
        final to = local.nodes[edge.to]!;
        if (!SkillLayout.isForeignRow(from)) continue;
        final curve = SkillLayout.curveOf(from, to, local: true);
        final reason = '${point.id}：${edge.from} → ${edge.to}';
        expect(curve.start, Offset(from.right, from.center.dy), reason: reason);
        if (SkillLayout.isForeignRow(to)) {
          between++;
          expect(curve.end, Offset(to.right, to.center.dy), reason: reason);
          expect(curve.control1.dx, greaterThan(from.right), reason: reason);
          expect(curve.control2.dx, greaterThan(to.right), reason: reason);
        } else {
          toOwn++;
          final orb = SkillLayout.orbCenter(to);
          expect(
            curve.end,
            orb - const Offset(SkillLayout.orbRadius, 0),
            reason: reason,
          );
          expect(curve.end.dx, greaterThan(curve.start.dx), reason: reason);
        }
        // 整条线画在布局里面，不被裁掉
        for (final point in [
          curve.start,
          curve.control1,
          curve.control2,
          curve.end,
        ]) {
          expect(point.dx, inInclusiveRange(0, local.size.width));
          expect(point.dy, inInclusiveRange(0, local.size.height));
        }
      }
    }
    expect(toOwn, greaterThan(50), reason: '大多数章有别章的先学连进本章');
    expect(between, greaterThan(0), reason: '也有别章的先学互相要先学');
  });

  test('八层长链在右侧换行后向左推进，换行线不扫过其他节点', () {
    final chain = [
      for (var i = 0; i < 8; i++)
        Skill(
          id: 's$i',
          kpId: points.first.id,
          name: '第$i层',
          definition: 'fixture',
          requires: i == 0 ? [] : ['s${i - 1}'],
        ),
    ];
    final result = SkillLayout.focused(point: points.first, allSkills: chain);
    final first = result.nodes['s0']!;
    final fifth = result.nodes['s5']!;
    final sixth = result.nodes['s6']!;
    final last = result.nodes['s7']!;
    expect(fifth.left, greaterThan(first.left));
    expect(sixth.left, fifth.left);
    expect(sixth.top, greaterThan(fifth.bottom));
    expect(last.left, lessThan(sixth.left));
    final edge = SkillLayout.curveOf(fifth, sixth, local: true);
    for (var i = 1; i < 40; i++) {
      final t = i / 40, u = 1 - t;
      final sample =
          edge.start * (u * u * u) +
          edge.control1 * (3 * u * u * t) +
          edge.control2 * (3 * u * t * t) +
          edge.end * (t * t * t);
      for (final item in result.nodes.entries.where(
        (e) => e.key != 's5' && e.key != 's6',
      )) {
        expect(item.value.contains(sample), isFalse, reason: item.key);
      }
    }
    final again = SkillLayout.focused(point: points.first, allSkills: chain);
    expect(result.nodes, again.nodes, reason: '重新打开不随机重排');
  });
}
