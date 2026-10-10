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
/// 一个细则一行（一颗小胶囊），先学关系画成连线（同一列的绕成弧，画在胶囊左边的空隙里）。
class SkillLayout {
  const SkillLayout._({
    required this.nodes,
    required this.columns,
    required this.zones,
    required this.edges,
    required this.size,
  });

  /// 每个细则的胶囊区域。
  final Map<String, Rect> nodes;
  final List<GraphColumn> columns;
  final List<SkillZone> zones;

  /// 先学关系：from 是 to 的先学。
  final List<GraphEdge> edges;
  final Size size;

  static const columnWidth = 236.0;
  static const rowHeight = 48.0;
  static const nodeHeight = 40.0;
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
  /// 跨列：从前一个胶囊的右边连到后一个的左边；同一列：从左边出发，绕一个弧回到左边。
  static EdgeCurve curveOf(Rect from, Rect to) {
    final dx = to.center.dx - from.center.dx;
    if (dx.abs() > columnWidth / 2) {
      final forward = dx > 0;
      final start = Offset(forward ? from.right : from.left, from.center.dy);
      final end = Offset(forward ? to.left : to.right, to.center.dy);
      final pull = math.min((end.dx - start.dx).abs() / 2, columnWidth);
      return EdgeCurve(
        start,
        Offset(start.dx + (forward ? pull : -pull), start.dy),
        Offset(end.dx + (forward ? -pull : pull), end.dy),
        end,
      );
    }
    final down = to.center.dy >= from.center.dy;
    final span = (to.center.dy - from.center.dy).abs();
    final bulge = math.min(6 + span * 0.1, gutter - 6);
    final lift = math.min(span * 0.25, 12.0) * (down ? 1 : -1);
    final start = Offset(from.left, from.center.dy);
    final end = Offset(to.left, to.center.dy);
    return EdgeCurve(
      start,
      Offset(start.dx - bulge, start.dy + lift),
      Offset(end.dx - bulge, end.dy - lift),
      end,
    );
  }
}
