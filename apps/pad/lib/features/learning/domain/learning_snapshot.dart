import '../../../shared/domain/enums.dart';
import 'kp_graph.dart';
import 'kp_mastery.dart';
import 'kp_status.dart';
import 'mastery_model.dart';

class LearningSnapshot {
  LearningSnapshot({
    required this.mastery,
    required this.graph,
    required this.grade,
    required this.now,
    this.model = const MasteryModel(),
  });

  final Map<String, KpMastery> mastery;
  final KpGraph graph;

  final Grade grade;
  final DateTime now;
  final MasteryModel model;

  final Map<String, KpStatus> _statuses = {};

  bool get isEmpty => mastery.values.every((m) => !m.hasEvidence);

  bool isEmptyFor(Subject subject) => mastery.values.every(
    (m) => !m.hasEvidence || graph.subjectOf(m.kpId) != subject,
  );

  double evidenceOf(String kp) => mastery[kp]?.n ?? 0;

  bool hasEvidence(String kp) => mastery[kp]?.hasEvidence ?? false;

  double? masteryOf(String kp) {
    final m = mastery[kp];
    return m != null && m.hasEvidence ? m.mastery : null;
  }

  double estimateOf(String kp) {
    final known = masteryOf(kp);
    if (known != null) return known;
    final point = graph.byId(kp);
    final theta = model.prior(student: grade, point: point?.grade ?? grade);
    return sigmoid(theta);
  }

  KpStatus statusOf(String kp) => _statuses.putIfAbsent(
    kp,
    () => classifyStatus(
      mastery[kp],
      now: now,
      weakPrerequisite: graph.weakAncestor(kp, mastery) != null,
    ),
  );

  List<String> get due => [
    for (final m in mastery.values)
      if (m.masteredAt == null &&
          m.review != null &&
          !m.review!.dueAt.isAfter(now))
        m.kpId,
  ]..sort();

  List<String> dueFor(Subject subject) => [
    for (final kp in due)
      if (graph.subjectOf(kp) == subject) kp,
  ];

  List<String> get stuck => [
    for (final p in graph.all)
      if (statusOf(p.id) == KpStatus.stuck) p.id,
  ];

  KpExplanation explain(String kp) {
    final m = mastery[kp];
    final recent = m?.recent ?? const <bool>[];
    final weak = graph.weakAncestor(kp, mastery);
    final weakMastery = weak == null ? null : masteryOf(weak);
    return KpExplanation(
      status: statusOf(kp),
      evidence: evidenceOf(kp),
      recentTotal: recent.length,
      recentWrong: recent.where((right) => !right).length,
      weakPrerequisite: weak,
      weakPrerequisitePercent: weakMastery == null
          ? null
          : (weakMastery * 100).round(),
    );
  }

  List<KpMastery> forRequest({int limit = 200, Subject? subject}) {
    final items =
        mastery.values
            .where(
              (m) =>
                  m.hasEvidence &&
                  (subject == null || graph.subjectOf(m.kpId) == subject),
            )
            .toList()
          ..sort((a, b) => b.n.compareTo(a.n));
    return items.take(limit).toList(growable: false);
  }

  Map<KpStatus, int> countByStatus({bool Function(String kp)? where}) {
    final counts = {for (final s in KpStatus.values) s: 0};
    for (final p in graph.all) {
      if (where != null && !where(p.id)) continue;
      final s = statusOf(p.id);
      counts[s] = counts[s]! + 1;
    }
    return counts;
  }

  List<MasteryChange> changesSince(
    LearningSnapshot before,
    Iterable<String> kps,
  ) {
    final result = <MasteryChange>[];
    final seen = <String>{};
    for (final kp in kps) {
      if (!seen.add(kp) || !hasEvidence(kp)) continue;
      result.add(
        MasteryChange(
          kpId: kp,
          before: before.masteryOf(kp),
          after: masteryOf(kp)!,
          statusBefore: before.statusOf(kp),
          statusAfter: statusOf(kp),
        ),
      );
    }
    return result;
  }
}

class MasteryChange {
  const MasteryChange({
    required this.kpId,
    required this.before,
    required this.after,
    required this.statusBefore,
    required this.statusAfter,
  });

  final String kpId;

  final double? before;
  final double after;
  final KpStatus statusBefore;
  final KpStatus statusAfter;

  bool get isNew => before == null;

  double get delta => after - (before ?? after);

  bool get statusChanged => statusBefore != statusAfter;

  bool get notable => isNew || delta.abs() >= 0.03 || statusChanged;
}

class KpExplanation {
  const KpExplanation({
    required this.status,
    required this.evidence,
    required this.recentTotal,
    required this.recentWrong,
    this.weakPrerequisite,
    this.weakPrerequisitePercent,
  });

  final KpStatus status;

  final double evidence;

  final int recentTotal;
  final int recentWrong;

  final String? weakPrerequisite;
  final int? weakPrerequisitePercent;

  bool get recentAllRight => recentTotal > 0 && recentWrong == 0;
}
