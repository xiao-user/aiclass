import '../../../shared/domain/enums.dart';
import '../../../shared/domain/knowledge_point.dart';
import 'kp_mastery.dart';
import 'mastery_model.dart';

class KpGraph {
  KpGraph(Iterable<KnowledgePoint> points)
    : _points = {for (final p in points) p.id: p};

  final Map<String, KnowledgePoint> _points;
  final Map<String, Set<String>> _ancestors = {};
  final Map<String, Set<String>> _descendants = {};

  List<KnowledgePoint> get all => _points.values.toList(growable: false);

  KnowledgePoint? byId(String id) => _points[id];

  bool contains(String id) => _points.containsKey(id);

  Subject subjectOf(String id) => _points[id]?.subject ?? Subject.math;

  List<String> prerequisites(String id) => [
    for (final p in _points[id]?.prerequisiteIds ?? const <String>[])
      if (_points.containsKey(p)) p,
  ];

  List<String> successors(String id) => [
    for (final p in _points.values)
      if (p.id != id && p.prerequisiteIds.contains(id)) p.id,
  ];

  Set<String> ancestors(String id) => _ancestors.putIfAbsent(id, () {
    final seen = <String>{};
    final stack = [...prerequisites(id)];
    while (stack.isNotEmpty) {
      final node = stack.removeLast();
      if (node == id || !seen.add(node)) continue;
      stack.addAll(prerequisites(node));
    }
    return seen;
  });

  Set<String> descendants(String id) => _descendants.putIfAbsent(
    id,
    () => {
      for (final p in _points.keys)
        if (p != id && ancestors(p).contains(id)) p,
    },
  );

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

  List<String> _weakAncestors(String id, Map<String, KpMastery> mastery) => [
    for (final a in ancestors(id))
      if ((mastery[a]?.n ?? 0) >= 2 &&
          (mastery[a]?.mastery ?? 1) < MasteryModel.weakMastery)
        a,
  ]..sort();
}
