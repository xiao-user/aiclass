import 'dart:math' as math;
import 'dart:ui' show Offset, Rect, Size;

import '../../../shared/domain/enums.dart';
import '../../../shared/domain/knowledge_point.dart';
import 'kp_term.dart';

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

  final Rect bounds;
}

class GraphZone {
  const GraphZone({
    required this.chapter,
    required this.column,
    required this.bounds,
    required this.kpIds,
  });

  final String chapter;
  final int column;
  final Rect bounds;
  final List<String> kpIds;
}

class GraphEdge {
  const GraphEdge(this.from, this.to);

  final String from;
  final String to;
}

class GraphLayout {
  const GraphLayout._({
    required this.positions,
    required this.columns,
    required this.zones,
    required this.edges,
    required this.displayEdges,
    required this.size,
  });

  final Map<String, Offset> positions;
  final List<GraphColumn> columns;
  final List<GraphZone> zones;

  final List<GraphEdge> edges;

  final List<GraphEdge> displayEdges;
  final Size size;

  static const columnWidth = 200.0;
  static const rowHeight = 128.0;
  static const headerHeight = 64.0;
  static const zonePadding = 8.0;
  static const zoneGap = 16.0;
  static const margin = 16.0;

  static const nodeDiameter = 64.0;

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
