import '../../../shared/domain/enums.dart';
import '../../learning/learning.dart';

/// 真正有作答证据的最近学习点；无证据时按当前教材范围取首章。只在 [subject] 这一科里找（图谱一次看一科）。
String? initialGraphChapter(
  LearningSnapshot snapshot, {
  required Grade grade,
  required Term term,
  Subject subject = Subject.math,
}) {
  final points = [
    for (final p in snapshot.graph.all)
      if (p.subject == subject) p,
  ];
  final order = {for (var i = 0; i < points.length; i++) points[i].id: i};
  int priority(String id) => switch (snapshot.statusOf(id)) {
    KpStatus.learning || KpStatus.stuck => 0,
    KpStatus.dueReview => 1,
    KpStatus.solid || KpStatus.mastered => 2,
    KpStatus.notStarted => 3,
  };
  final learned =
      snapshot.mastery.values
          .where((m) => m.hasEvidence && order.containsKey(m.kpId))
          .toList()
        ..sort((a, b) {
          final at = a.lastAt;
          final bt = b.lastAt;
          final byTime = at == null
              ? (bt == null ? 0 : 1)
              : bt == null
              ? -1
              : bt.compareTo(at);
          if (byTime != 0) return byTime;
          final byStatus = priority(a.kpId).compareTo(priority(b.kpId));
          return byStatus != 0
              ? byStatus
              : order[a.kpId]!.compareTo(order[b.kpId]!);
        });
  return learned.firstOrNull?.kpId ??
      points.where((p) => p.grade == grade && p.term == term).firstOrNull?.id ??
      points.where((p) => p.grade == grade).firstOrNull?.id ??
      points.firstOrNull?.id;
}
