import 'package:aiclass_pad/features/graph/domain/graph_flow_plan.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('第 1 到第 5 个节点按真实边依次传播，长度决定匀速时间', () {
    final plan = GraphFlowPlan.compute(
      const [
        GraphFlowEdge('1', '2', 100),
        GraphFlowEdge('2', '3', 200),
        GraphFlowEdge('3', '4', 100),
        GraphFlowEdge('4', '5', 300),
        GraphFlowEdge('5', '6', 100),
        GraphFlowEdge('other', 'unrelated', 90),
      ],
      {'5'},
      speed: 100,
    );
    expect(plan.legs.map((l) => '${l.edge.from}>${l.edge.to}'), [
      '1>2',
      '2>3',
      '3>4',
      '4>5',
    ]);
    expect(plan.legs.map((l) => l.start), [0, 1, 3, 4]);
    expect(plan.legs.map((l) => l.end), [1, 3, 4, 7]);
    expect(plan.travelSeconds, 7);
    for (final leg in plan.legs) {
      expect(leg.edge.length / (leg.end - leg.start), 100);
    }
  });

  test('分支并行，汇合等待较长前置路径到达后再继续', () {
    final plan = GraphFlowPlan.compute(
      const [
        GraphFlowEdge('a', 'b', 100),
        GraphFlowEdge('a', 'c', 300),
        GraphFlowEdge('b', 'd', 100),
        GraphFlowEdge('c', 'd', 100),
        GraphFlowEdge('d', 'target', 100),
      ],
      {'target'},
      speed: 100,
    );
    final starts = {
      for (final l in plan.legs) '${l.edge.from}>${l.edge.to}': l.start,
    };
    expect(starts['a>b'], 0);
    expect(starts['a>c'], 0);
    expect(starts['b>d'], 1);
    expect(starts['c>d'], 3);
    expect(starts['d>target'], 4);
    expect(plan.travelSeconds, 5);
  });

  test('选择根节点或断开的节点不编造流光；非法环安全退出', () {
    const edges = [GraphFlowEdge('a', 'b', 100)];
    expect(GraphFlowPlan.compute(edges, {'a'}, speed: 100).legs, isEmpty);
    expect(GraphFlowPlan.compute(edges, {'other'}, speed: 100).legs, isEmpty);
    expect(
      GraphFlowPlan.compute(
        const [GraphFlowEdge('a', 'b', 100), GraphFlowEdge('b', 'a', 100)],
        {'b'},
        speed: 100,
      ).legs,
      isEmpty,
    );
  });
}
