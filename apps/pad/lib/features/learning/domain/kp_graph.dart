import '../../../shared/domain/enums.dart';
import '../../../shared/domain/knowledge_point.dart';
import 'kp_mastery.dart';
import 'mastery_model.dart';

/// 知识图谱：知识点之间的前置关系，以及沿着它往回追的几个算法。
///
/// 和网关的推题策略（practice/policy.py 里的 Graph）用同一套规则。纯函数，不依赖界面。
class KpGraph {
  KpGraph(Iterable<KnowledgePoint> points)
    : _points = {for (final p in points) p.id: p};

  final Map<String, KnowledgePoint> _points;
  final Map<String, Set<String>> _ancestors = {};
  final Map<String, Set<String>> _descendants = {};

  /// 目录顺序（教材顺序）。
  List<KnowledgePoint> get all => _points.values.toList(growable: false);

  KnowledgePoint? byId(String id) => _points[id];

  bool contains(String id) => _points.containsKey(id);

  /// 知识点属于哪一科（九科在同一张图里，科与科之间没有边）；不认识的按数学算。
  Subject subjectOf(String id) => _points[id]?.subject ?? Subject.math;

  List<String> prerequisites(String id) => [
    for (final p in _points[id]?.prerequisiteIds ?? const <String>[])
      if (_points.containsKey(p)) p,
  ];

  /// 直接后继：把这个点当作前置的知识点（目录顺序）。
  List<String> successors(String id) => [
    for (final p in _points.values)
      if (p.id != id && p.prerequisiteIds.contains(id)) p.id,
  ];

  /// 全部前置（一路往回追）。
  Set<String> ancestors(String id) => _ancestors.putIfAbsent(id, () {
    final seen = <String>{};
    final stack = [...prerequisites(id)];
    while (stack.isNotEmpty) {
      final node = stack.removeLast();
      if (node == id || !seen.add(node)) continue; // 目录里万一有环，别死循环
      stack.addAll(prerequisites(node));
    }
    return seen;
  });

  /// 全部后继（学了它之后才能学的）。
  Set<String> descendants(String id) => _descendants.putIfAbsent(
    id,
    () => {
      for (final p in _points.keys)
        if (p != id && ancestors(p).contains(id)) p,
    },
  );

  /// 卡点：沿前置关系一路往回追，有证据（≥ 2 次作答）证明偏弱（< 60%）的祖先里最弱的那个；
  /// 一样弱时取编号靠前的，结果不随遍历顺序变。
  String? weakAncestor(String id, Map<String, KpMastery> mastery) {
    String? weakest;
    var lowest = double.infinity;
    for (final a in _weakAncestors(id, mastery)) {
      final m = mastery[a]!.mastery;
      if (m < lowest) {
        lowest = m;
        weakest = a;
      }
    }
    return weakest;
  }

  /// 从"最靠前的薄弱前置"到目标的补学顺序：前置排在后继前面，最后是目标本身。
  /// 学生看"学习路径"用：要学好 X，先补什么。
  List<String> remedialChain(String id, Map<String, KpMastery> mastery) {
    final weak = _weakAncestors(id, mastery).toSet();
    final ordered = <String>[];
    final visited = <String>{};
    void emit(String node) {
      if (!visited.add(node)) return;
      for (final a in ancestors(node).where(weak.contains).toList()..sort()) {
        emit(a);
      }
      ordered.add(node);
    }

    for (final w in weak.toList()..sort()) {
      emit(w);
    }
    return [...ordered, id];
  }

  /// 有证据、偏弱的祖先，按编号排序。
  List<String> _weakAncestors(String id, Map<String, KpMastery> mastery) => [
    for (final a in ancestors(id))
      if ((mastery[a]?.n ?? 0) >= 2 &&
          (mastery[a]?.mastery ?? 1) < MasteryModel.weakMastery)
        a,
  ]..sort();
}
