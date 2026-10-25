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
    this.prerequisites = false,
  });

  /// 章节名，例如"七上 第三章 一元一次方程"。局部图的 [prerequisites] 块没有章名（空串）。
  final String chapter;
  final int column;
  final Rect bounds;
  final List<SkillBlock> blocks;

  /// 局部图最左边的「先要会」块：别的章里、本章细则要先学的细则，按章分段（每段前有章名和状态）。
  final bool prerequisites;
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

  /// 局部图「先要会」里的一行：别章的先学细则只是背景，排成一个胶囊高的紧凑行（不是球形节点），
  /// 一章有七八个这样的先学时也装得进可视区域。行高同最小触控高度。
  static const foreignRowHeight = 48.0;

  /// 一行的宽度：九个字的名称能排在一行里。
  static const foreignRowWidth = 184.0;

  /// 「先要会」里同一列的两行之间的连线，向右绕出去多远。
  static const foreignBulge = 24.0;

  /// [node] 是「先要会」里的一行（比球形节点矮）。
  static bool isForeignRow(Rect node) => node.height < nodeHeight;

  /// 球体的视觉中心，名称位于下方；与设计系统 48 dp 球体 + 8 dp 外晕对齐。
  static Offset orbCenter(Rect node) => Offset(node.center.dx, node.top + 32);
  static const orbRadius = 24.0;

  /// 局部图：当前章的细则，加上它们的直接先学。不把目录顺序当作先学关系。
  ///
  /// 别的章里的先学细则不混在本章的层里，单独放在最左边一块「先要会」里，按章分段（[SkillZone.prerequisites]）；
  /// 本章的细则按真实的先学关系分层，有「先要会」时从第二列开始排。
  /// 环或缺失引用不会无限递归，无法排序的点保留目录顺序，放在最后一层。
  static SkillLayout focused({
    required KnowledgePoint point,
    required Iterable<Skill> allSkills,
  }) {
    final all = {for (final s in allSkills) s.id: s};
    final own = all.values.where((s) => s.kpId == point.id).toList();
    final ownIds = {for (final s in own) s.id};
    final foreignIds = {
      for (final s in own) ...s.requires.where(all.containsKey),
    }..removeAll(ownIds);
    final ids = {...ownIds, ...foreignIds};

    // 本章细则分层：只看本章细则之间的先学关系，别章的先学另外放。
    final levels = <String, int>{};
    final pending = [...own];
    while (pending.isNotEmpty) {
      final ready = pending
          .where(
            (s) => s.requires.where(ownIds.contains).every(levels.containsKey),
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
                .where(ownIds.contains)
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
    for (final id in all.keys.where(ownIds.contains)) {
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
    final ownColumns = own.isEmpty ? 0 : math.min(maxLevel + 1, focusedColumns);
    final hasForeign = foreignIds.isNotEmpty;
    // 本章细则的第一列：有「先要会」时在它的右边
    final ownLeft = hasForeign
        ? margin + foreignRowWidth + 2 * zonePadding
        : margin;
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
            ownLeft + column * focusedColumnWidth,
            top + row * rowHeight,
            focusedNodeWidth,
            nodeHeight,
          );
        }
      }
      bandTop += height + focusedBandGap;
    }
    var bottom = own.isEmpty ? margin : bandTop - focusedBandGap;

    // 最左边的「先要会」：别章的先学细则，按章分段（章的先后 = 目录里细则的先后），段内也按目录序。
    final zones = <SkillZone>[];
    if (hasForeign) {
      final byKp = <String, List<String>>{};
      for (final id in all.keys.where(foreignIds.contains)) {
        byKp.putIfAbsent(all[id]!.kpId, () => []).add(id);
      }
      var y = margin + zonePadding + titleHeight;
      final blocks = <SkillBlock>[];
      for (final entry in byKp.entries) {
        final labelTop = y;
        y += blockLabelHeight;
        for (final id in entry.value) {
          nodes[id] = Rect.fromLTWH(
            margin,
            y,
            foreignRowWidth,
            foreignRowHeight,
          );
          y += foreignRowHeight;
        }
        blocks.add(
          SkillBlock(
            kpId: entry.key,
            labelTop: labelTop,
            skillIds: entry.value,
          ),
        );
      }
      y += zonePadding;
      zones.add(
        SkillZone(
          chapter: '',
          column: 0,
          bounds: Rect.fromLTRB(
            margin - zonePadding,
            margin,
            margin + foreignRowWidth + zonePadding,
            y,
          ),
          blocks: blocks,
          prerequisites: true,
        ),
      );
      bottom = math.max(bottom, y);
    }

    final right = ownColumns == 0
        ? margin + (hasForeign ? foreignRowWidth : focusedNodeWidth)
        : ownLeft + (ownColumns - 1) * focusedColumnWidth + focusedNodeWidth;
    return SkillLayout._(
      nodes: nodes,
      columns: const [],
      zones: zones,
      edges: [
        for (final id in ids)
          for (final from in all[id]!.requires)
            if (ids.contains(from) && from != id) GraphEdge(from, id),
      ],
      size: Size(right + margin, bottom + margin),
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
  /// 「先要会」里的行（[isForeignRow]）的端点在行的左右边中点，同列的连线绕到右边。
  static EdgeCurve curveOf(Rect from, Rect to, {bool local = false}) {
    Offset anchor(Rect node, int direction) => isForeignRow(node)
        ? Offset(direction > 0 ? node.right : node.left, node.center.dy)
        : orbCenter(node) + Offset(orbRadius * direction, 0);
    final dx = orbCenter(to).dx - orbCenter(from).dx;
    if (dx.abs() > focusedColumnWidth / 2) {
      final direction = dx > 0 ? 1 : -1;
      final start = anchor(from, direction);
      final end = anchor(to, -direction);
      final pull = (end.dx - start.dx).abs() / 2;
      return EdgeCurve(
        start,
        start + Offset(pull * direction, 0),
        end - Offset(pull * direction, 0),
        end,
      );
    }
    // 换行沿当前侧边绕行；全目录的同列边仍在左侧。「先要会」在最左边，弧只能绕右边。
    final foreign = isForeignRow(from) || isForeignRow(to);
    final right =
        foreign ||
        (local &&
            from.center.dx >
                margin + focusedColumnWidth * (focusedColumns / 2));
    final direction = right ? 1 : -1;
    final start = anchor(from, direction);
    final end = anchor(to, direction);
    final bulge = foreign
        ? foreignBulge
        : local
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
