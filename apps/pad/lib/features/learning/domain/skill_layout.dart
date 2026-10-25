import 'dart:math' as math;
import 'dart:ui' show Offset, Rect, Size;

import '../../../shared/domain/enums.dart';
import '../../../shared/domain/knowledge_point.dart';
import '../../../shared/domain/skill.dart';
import 'graph_layout.dart';
import 'kp_term.dart';

/// 细则地图上的一块章区：这一章里所有章级知识点的细分知识点，从上到下排。
class SkillZone {
  const SkillZone({
    required this.chapter,
    required this.column,
    required this.bounds,
    required this.blocks,
  });

  /// 章节名，例如"七上 第三章 一元一次方程"。
  final String chapter;
  final int column;
  final Rect bounds;
  final List<SkillBlock> blocks;
}

/// 章区里一个章级知识点的那一段。一章有两个以上章级知识点时，每段前有一行小标题（[labelTop]）。
class SkillBlock {
  const SkillBlock({
    required this.kpId,
    required this.labelTop,
    required this.skillIds,
  });

  final String kpId;
  final double? labelTop;
  final List<String> skillIds;
}

/// 「展开细则」时的地图布局：31 个章级节点换成它们下面的细分知识点。
///
/// 和 [GraphLayout] 一样是纯函数：横向按学期分列，章区聚在一起；每个章区里按教材顺序
/// 一个细则一行（球体与下方名称），先学关系画成连线（同一列的绕成弧，画在胶囊左边的空隙里）。
class SkillLayout {
  const SkillLayout._({
    required this.nodes,
    required this.columns,
    required this.zones,
    required this.edges,
    required this.size,
  });

  /// 每个细则的热区，包含球体与下方名称。
  final Map<String, Rect> nodes;
  final List<GraphColumn> columns;
  final List<SkillZone> zones;

  /// 先学关系：from 是 to 的先学。
  final List<GraphEdge> edges;
  final Size size;

  static const columnWidth = 236.0;
  static const rowHeight = 128.0;
  static const nodeHeight = 112.0;
  static const headerHeight = 64.0;
  static const zonePadding = 8.0;
  static const zoneGap = 16.0;
  static const margin = 16.0;

  /// 章区顶部放章名的一行。
  static const titleHeight = 28.0;

  /// 一章里有两个以上章级知识点时，每段前放它名字的一行。
  static const blockLabelHeight = 26.0;

  /// 章区左边留给连线弧的空隙。
  static const gutter = 28.0;
  static const nodeRightInset = 8.0;

  static const focusedColumns = 6;
  static const focusedColumnWidth = 172.0;
  static const focusedNodeWidth = 144.0;
  static const focusedBandGap = 32.0;

  /// 球体的视觉中心，名称位于下方；与设计系统 48 dp 球体 + 8 dp 外晕对齐。
  static Offset orbCenter(Rect node) => Offset(node.center.dx, node.top + 32);
  static const orbRadius = 24.0;

  /// 局部图仅包含当前知识点及其直接前置；不把目录顺序当作先学关系。
  /// 环或缺失引用不会无限递归，无法排序的点保留目录顺序，放在最后一层。
  static SkillLayout focused({
    required KnowledgePoint point,
    required Iterable<Skill> allSkills,
    Iterable<String> includeKps = const [],
  }) {
    final all = {for (final s in allSkills) s.id: s};
    final scope = {point.id, ...includeKps};
    final own = all.values.where((s) => scope.contains(s.kpId)).toList();
    final ids = {
      for (final s in own) s.id,
      for (final s in own) ...s.requires.where(all.containsKey),
    };
    final pending = all.values.where((s) => ids.contains(s.id)).toList();
    final levels = <String, int>{};
    while (pending.isNotEmpty) {
      final ready = pending
          .where(
            (s) => s.requires.where(ids.contains).every(levels.containsKey),
          )
          .toList();
      if (ready.isEmpty) {
        final last = levels.values.fold(0, math.max) + 1;
        for (final s in pending) {
          levels[s.id] = last;
        }
        break;
      }
      for (final s in ready) {
        levels[s.id] =
            s.requires
                .where(ids.contains)
                .fold(-1, (level, id) => math.max(level, levels[id]!)) +
            1;
      }
      pending.removeWhere(ready.contains);
    }
    // 每层保留真实前置顺序。分支按前置在上一层的位置排序，再用目录序稳定打破并列。
    final order = {
      for (var i = 0; i < all.length; i++) all.keys.elementAt(i): i,
    };
    final layers = <int, List<String>>{};
    for (final id in all.keys.where(ids.contains)) {
      layers.putIfAbsent(levels[id]!, () => []).add(id);
    }
    final rank = <String, double>{};
    final sortedLevels = layers.keys.toList()..sort();
    for (final level in sortedLevels) {
      double barycenter(String id) {
        final parents = all[id]!.requires.where(rank.containsKey).toList();
        return parents.isEmpty
            ? order[id]!.toDouble()
            : parents.fold(0.0, (sum, p) => sum + rank[p]!) / parents.length;
      }

      layers[level]!.sort((a, b) {
        final compare = barycenter(a).compareTo(barycenter(b));
        return compare != 0 ? compare : order[a]!.compareTo(order[b]!);
      });
      for (var i = 0; i < layers[level]!.length; i++) {
        rank[layers[level]![i]] = (i + .5) / layers[level]!.length;
      }
    }
    final maxLevel = levels.values.fold(0, math.max);
    final columnCount = math.min(maxLevel + 1, focusedColumns);
    final nodes = <String, Rect>{};
    var bandTop = margin;
    for (var band = 0; band <= maxLevel ~/ focusedColumns; band++) {
      final inBand = sortedLevels
          .where((level) => level ~/ focusedColumns == band)
          .toList();
      if (inBand.isEmpty) continue;
      final rows = inBand.fold(
        1,
        (n, level) => math.max(n, layers[level]!.length),
      );
      final height = (rows - 1) * rowHeight + nodeHeight;
      for (final level in inBand) {
        final list = layers[level]!;
        final column = band.isEven
            ? level % focusedColumns
            : focusedColumns - 1 - level % focusedColumns;
        final top =
            bandTop +
            (height - ((list.length - 1) * rowHeight + nodeHeight)) / 2;
        for (var row = 0; row < list.length; row++) {
          nodes[list[row]] = Rect.fromLTWH(
            margin + column * focusedColumnWidth,
            top + row * rowHeight,
            focusedNodeWidth,
            nodeHeight,
          );
        }
      }
      bandTop += height + focusedBandGap;
    }

    return SkillLayout._(
      nodes: nodes,
      columns: const [],
      zones: const [],
      edges: [
        for (final id in ids)
          for (final from in all[id]!.requires)
            if (ids.contains(from) && from != id) GraphEdge(from, id),
      ],
      size: Size(
        margin * 2 + (columnCount - 1) * focusedColumnWidth + focusedNodeWidth,
        bandTop - focusedBandGap + margin,
      ),
    );
  }

  static SkillLayout compute(
    Iterable<KnowledgePoint> points,
    List<Skill> Function(String kpId) skillsOf,
  ) {
    final all = points.toList();
    final keys = {for (final p in all) (p.grade.index, p.term.index)}.toList()
      ..sort((a, b) => a.$1 != b.$1 ? a.$1 - b.$1 : a.$2 - b.$2);

    final nodes = <String, Rect>{};
    final zones = <SkillZone>[];
    final columns = <GraphColumn>[];
    var bottom = 0.0;

    for (var c = 0; c < keys.length; c++) {
      final key = keys[c];
      final chapters = <String, List<KnowledgePoint>>{};
      for (final p in all) {
        if ((p.grade.index, p.term.index) == key) {
          chapters.putIfAbsent(p.chapter, () => []).add(p);
        }
      }

      final left = margin + c * columnWidth;
      const nodeWidth = columnWidth - 2 * zonePadding - gutter - nodeRightInset;
      var y = headerHeight;
      for (final entry in chapters.entries) {
        final top = y;
        y += zonePadding + titleHeight;
        final blocks = <SkillBlock>[];
        for (final p in entry.value) {
          final skills = skillsOf(p.id);
          if (skills.isEmpty) continue;
          double? labelTop;
          if (entry.value.length > 1) {
            labelTop = y;
            y += blockLabelHeight;
          }
          final ids = <String>[];
          for (final s in skills) {
            nodes[s.id] = Rect.fromLTWH(
              left + zonePadding + gutter,
              y + (rowHeight - nodeHeight) / 2,
              nodeWidth,
              nodeHeight,
            );
            ids.add(s.id);
            y += rowHeight;
          }
          blocks.add(SkillBlock(kpId: p.id, labelTop: labelTop, skillIds: ids));
        }
        y += zonePadding;
        zones.add(
          SkillZone(
            chapter: entry.key,
            column: c,
            bounds: Rect.fromLTRB(
              left + zonePadding,
              top,
              left + columnWidth - zonePadding,
              y,
            ),
            blocks: blocks,
          ),
        );
        y += zoneGap;
      }
      bottom = math.max(bottom, y - zoneGap);
      columns.add(
        GraphColumn(
          grade: Grade.values[key.$1],
          term: Term.values[key.$2],
          index: c,
          bounds: Rect.fromLTRB(left, 0, left + columnWidth, y),
        ),
      );
    }

    final edges = [
      for (final p in all)
        for (final s in skillsOf(p.id))
          for (final r in s.requires)
            if (nodes.containsKey(r) && nodes.containsKey(s.id) && r != s.id)
              GraphEdge(r, s.id),
    ];
    return SkillLayout._(
      nodes: nodes,
      columns: columns,
      zones: zones,
      edges: edges,
      size: Size(margin * 2 + keys.length * columnWidth, bottom + margin),
    );
  }

  /// 一条先学连线的三次贝塞尔曲线，箭头朝向后学的。
  /// 端点在球体上，跨层连接左右边缘；换行/同列使用侧向弧线。
  static EdgeCurve curveOf(Rect from, Rect to, {bool local = false}) {
    final a = orbCenter(from);
    final b = orbCenter(to);
    final dx = b.dx - a.dx;
    if (dx.abs() > focusedColumnWidth / 2) {
      final direction = dx > 0 ? 1 : -1;
      final start = a + Offset(orbRadius * direction, 0);
      final end = b - Offset(orbRadius * direction, 0);
      final pull = (end.dx - start.dx).abs() / 2;
      return EdgeCurve(
        start,
        start + Offset(pull * direction, 0),
        end - Offset(pull * direction, 0),
        end,
      );
    }
    // 换行沿当前侧边绕行；全目录的同列边仍在左侧。
    final right =
        local &&
        from.center.dx > margin + focusedColumnWidth * (focusedColumns / 2);
    final direction = right ? 1 : -1;
    final start = a + Offset(orbRadius * direction, 0);
    final end = b + Offset(orbRadius * direction, 0);
    final bulge = local
        ? focusedNodeWidth / 2 - orbRadius + 16
        : from.width / 2 - orbRadius + gutter;
    return EdgeCurve(
      start,
      start + Offset(bulge * direction, 0),
      end + Offset(bulge * direction, 0),
      end,
    );
  }
}
