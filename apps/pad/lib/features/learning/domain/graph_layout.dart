import 'dart:math' as math;
import 'dart:ui' show Offset, Rect, Size;

import '../../../shared/domain/enums.dart';
import '../../../shared/domain/knowledge_point.dart';
import 'kp_term.dart';

/// 图谱地图上的一列：一个年级的一个学期（七上、七下……）。
class GraphColumn {
  const GraphColumn({
    required this.grade,
    required this.term,
    required this.index,
    required this.bounds,
  });

  final Grade grade;
  final Term term;
  final int index;

  /// 这一列占的区域（含顶部的列标题）。
  final Rect bounds;
}

/// 同一章的知识点聚成一块"章区"。
class GraphZone {
  const GraphZone({
    required this.chapter,
    required this.column,
    required this.bounds,
    required this.kpIds,
  });

  /// 章节名，例如"七上 第三章 一元一次方程"。
  final String chapter;
  final int column;
  final Rect bounds;
  final List<String> kpIds;
}

/// 前置关系：[from] 是 [to] 的前置（箭头从 from 指向 to）。
class GraphEdge {
  const GraphEdge(this.from, this.to);

  final String from;
  final String to;
}

/// 知识图谱的地图布局：横向按学期分列，章内聚成块，列内按教材顺序从上到下排。
///
/// 纯函数，不依赖界面；坐标是"图谱单位"（缩放为 1 时就是 dp）。章级图谱（31 个点）
/// 在这里算；以后技能级图谱（约 300 个点）用离线脚本生成坐标，随数据下发，接口不变。
class GraphLayout {
  const GraphLayout._({
    required this.positions,
    required this.columns,
    required this.zones,
    required this.edges,
    required this.displayEdges,
    required this.size,
  });

  /// 节点中心。
  final Map<String, Offset> positions;
  final List<GraphColumn> columns;
  final List<GraphZone> zones;

  /// 全部直接前置关系（数据里写了的）。
  final List<GraphEdge> edges;

  /// 画在图上的边：[edges] 去掉能由别的路径推出来的（传递约简）。已经有 A→B→C 时不再画 A→C，
  /// 可达关系不变。只是显示层的规则：详情里的前置列表、补学链的算法和推题都用完整的 [edges] / 目录数据。
  final List<GraphEdge> displayEdges;
  final Size size;

  static const columnWidth = 200.0;
  static const rowHeight = 128.0;
  static const headerHeight = 64.0;
  static const zonePadding = 8.0;
  static const zoneGap = 16.0;
  static const margin = 16.0;

  /// 节点的圆（环）直径，边和节点的接口要对上。
  static const nodeDiameter = 64.0;

  /// 补学清单包含薄弱祖先与目标，不保证相邻项有直接关系。
  /// 只返回清单前置到目标之间实际存在的边（图上画出来的那些），保留健康中间节点。
  List<GraphEdge> remedialEdges(List<String> plan) {
    if (plan.length < 2) return const [];
    final incoming = <String, List<String>>{};
    final outgoing = <String, List<GraphEdge>>{};
    for (final edge in displayEdges) {
      incoming.putIfAbsent(edge.to, () => []).add(edge.from);
      outgoing.putIfAbsent(edge.from, () => []).add(edge);
    }
    final target = plan.last;
    final ancestors = <String>{target};
    final reverseQueue = <String>[target];
    for (var i = 0; i < reverseQueue.length; i++) {
      for (final pre in incoming[reverseQueue[i]] ?? const <String>[]) {
        if (ancestors.add(pre)) reverseQueue.add(pre);
      }
    }
    final seen = <String>{};
    final queue = <String>[
      for (final id in plan.take(plan.length - 1))
        if (ancestors.contains(id) && seen.add(id)) id,
    ];
    final result = <GraphEdge>[];
    for (var i = 0; i < queue.length; i++) {
      if (queue[i] == target) continue;
      for (final edge in outgoing[queue[i]] ?? const <GraphEdge>[]) {
        if (!ancestors.contains(edge.to)) continue;
        result.add(edge);
        if (seen.add(edge.to)) queue.add(edge.to);
      }
    }
    return result;
  }

  static GraphLayout compute(Iterable<KnowledgePoint> points) {
    final all = points.toList();
    final ids = {for (final p in all) p.id};

    // 列：(年级, 学期) 排序后只保留有知识点的
    final keys = {for (final p in all) (p.grade.index, p.term.index)}.toList()
      ..sort((a, b) => a.$1 != b.$1 ? a.$1 - b.$1 : a.$2 - b.$2);

    final positions = <String, Offset>{};
    final zones = <GraphZone>[];
    final columns = <GraphColumn>[];
    var bottom = 0.0;

    for (var c = 0; c < keys.length; c++) {
      final key = keys[c];
      final inColumn = [
        for (final p in all)
          if ((p.grade.index, p.term.index) == key) p,
      ];
      // 同一章的相邻，章的顺序就是目录（教材）顺序
      final chapters = <String, List<KnowledgePoint>>{};
      for (final p in inColumn) {
        chapters.putIfAbsent(p.chapter, () => []).add(p);
      }

      final left = margin + c * columnWidth;
      var y = headerHeight;
      for (final entry in chapters.entries) {
        final top = y;
        y += zonePadding;
        final ids = <String>[];
        for (final p in entry.value) {
          positions[p.id] = Offset(left + columnWidth / 2, y + rowHeight / 2);
          ids.add(p.id);
          y += rowHeight;
        }
        y += zonePadding;
        zones.add(
          GraphZone(
            chapter: entry.key,
            column: c,
            bounds: Rect.fromLTRB(
              left + zonePadding,
              top,
              left + columnWidth - zonePadding,
              y,
            ),
            kpIds: ids,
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
        for (final pre in p.prerequisiteIds)
          if (ids.contains(pre) && pre != p.id) GraphEdge(pre, p.id),
    ];
    return GraphLayout._(
      positions: positions,
      columns: columns,
      zones: zones,
      edges: edges,
      displayEdges: _reduce(edges),
      size: Size(margin * 2 + keys.length * columnWidth, bottom + margin),
    );
  }

  /// 传递约简：边 a→c 在 a 还有别的出边 a→b、且 b 能走到 c 时多余。目录里万一有环，也不会死循环。
  static List<GraphEdge> _reduce(List<GraphEdge> edges) {
    final next = <String, Set<String>>{};
    for (final edge in edges) {
      next.putIfAbsent(edge.from, () => {}).add(edge.to);
    }
    bool reaches(String from, String to, Set<String> seen) {
      if (from == to) return true;
      if (!seen.add(from)) return false;
      return (next[from] ?? const <String>{}).any((n) => reaches(n, to, seen));
    }

    return [
      for (final edge in edges)
        if (!next[edge.from]!.any(
          (via) => via != edge.to && reaches(via, edge.to, {edge.from}),
        ))
          edge,
    ];
  }

  /// 一条前置连线的三次贝塞尔曲线：从前置节点的边缘出发，到后继节点的边缘结束。
  /// 横向跨列时从右边缘到左边缘；同列时从下边缘到上边缘（反过来则上到下）。
  static EdgeCurve curveOf(Offset from, Offset to) {
    const r = nodeDiameter / 2;
    final dx = to.dx - from.dx;
    final dy = to.dy - from.dy;
    if (dx.abs() > columnWidth / 2) {
      final forward = dx > 0;
      final start = Offset(from.dx + (forward ? r : -r), from.dy);
      final end = Offset(to.dx + (forward ? -r : r), to.dy);
      final pull = math.min(dx.abs() / 2, columnWidth);
      return EdgeCurve(
        start,
        Offset(start.dx + (forward ? pull : -pull), start.dy),
        Offset(end.dx + (forward ? -pull : pull), end.dy),
        end,
      );
    }
    final down = dy >= 0;
    final start = Offset(from.dx, from.dy + (down ? r : -r));
    final end = Offset(to.dx, to.dy + (down ? -r : r));
    final pull = math.min(dy.abs() / 2, rowHeight);
    return EdgeCurve(
      start,
      Offset(start.dx, start.dy + (down ? pull : -pull)),
      Offset(end.dx, end.dy + (down ? -pull : pull)),
      end,
    );
  }
}

class EdgeCurve {
  const EdgeCurve(this.start, this.control1, this.control2, this.end);

  final Offset start;
  final Offset control1;
  final Offset control2;
  final Offset end;
}
