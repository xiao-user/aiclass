/// 一条真实可见连接的弧长，单位与画布一致。
class GraphFlowEdge {
  const GraphFlowEdge(this.from, this.to, this.length);
  final String from, to;
  final double length;
}

class GraphFlowLeg {
  const GraphFlowLeg(this.edge, this.start, this.end);
  final GraphFlowEdge edge;
  final double start, end;
}

/// 从前置根节点到选中目标的传播时间表，分支并行、汇合等待。
/// 不把教材编号相邻项当成边；遇到环返回空计划，避免无限遍历。
class GraphFlowPlan {
  const GraphFlowPlan(this.legs, this.travelSeconds);
  final List<GraphFlowLeg> legs;
  final double travelSeconds;

  factory GraphFlowPlan.compute(
    Iterable<GraphFlowEdge> edges,
    Set<String> targets, {
    required double speed,
  }) {
    if (targets.isEmpty || speed <= 0) return const GraphFlowPlan([], 0);
    final valid = edges
        .where((e) => e.length.isFinite && e.length > 0)
        .toList();
    final incoming = <String, List<GraphFlowEdge>>{};
    for (final edge in valid) {
      (incoming[edge.to] ??= []).add(edge);
    }
    final ancestors = <String>{...targets};
    final pending = [...targets];
    while (pending.isNotEmpty) {
      for (final edge in incoming[pending.removeLast()] ?? <GraphFlowEdge>[]) {
        if (ancestors.add(edge.from)) pending.add(edge.from);
      }
    }
    final relevant = valid
        .where((e) => ancestors.contains(e.from) && ancestors.contains(e.to))
        .toList();
    final nodes = <String>{
      for (final e in relevant) ...[e.from, e.to],
    };
    final indegree = {for (final id in nodes) id: 0};
    final outgoing = <String, List<GraphFlowEdge>>{};
    for (final e in relevant) {
      indegree[e.to] = indegree[e.to]! + 1;
      (outgoing[e.from] ??= []).add(e);
    }
    final ready = [
      for (final id in nodes)
        if (indegree[id] == 0) id,
    ];
    final arrival = {for (final id in nodes) id: 0.0};
    final legs = <GraphFlowLeg>[];
    var visited = 0;
    for (var i = 0; i < ready.length; i++) {
      final id = ready[i];
      visited++;
      for (final e in outgoing[id] ?? <GraphFlowEdge>[]) {
        final end = arrival[id]! + e.length / speed;
        legs.add(GraphFlowLeg(e, arrival[id]!, end));
        if (end > arrival[e.to]!) arrival[e.to] = end;
        indegree[e.to] = indegree[e.to]! - 1;
        if (indegree[e.to] == 0) ready.add(e.to);
      }
    }
    if (visited != nodes.length) return const GraphFlowPlan([], 0);
    var travel = 0.0;
    for (final target in targets) {
      if ((arrival[target] ?? 0) > travel) travel = arrival[target]!;
    }
    return GraphFlowPlan(List.unmodifiable(legs), travel);
  }
}
