import '../../../shared/domain/enums.dart';
import 'kp_graph.dart';
import 'kp_mastery.dart';
import 'kp_status.dart';
import 'mastery_model.dart';

/// 某一时刻整张图谱上的学情。练习页、图谱页和推题请求都从这里取数，规则只写在一处。
///
/// 纯数据加计算，不依赖存储和界面；[now] 是创建快照时的时间（到期判断用）。
class LearningSnapshot {
  LearningSnapshot({
    required this.mastery,
    required this.graph,
    required this.grade,
    required this.now,
    this.model = const MasteryModel(),
  });

  /// 只含有作答证据的知识点。
  final Map<String, KpMastery> mastery;
  final KpGraph graph;

  /// 学生当前的年级。
  final Grade grade;
  final DateTime now;
  final MasteryModel model;

  final Map<String, KpStatus> _statuses = {};

  /// 没有任何证据：新学生，练习首页走「摸底小测」。
  bool get isEmpty => mastery.values.every((m) => !m.hasEvidence);

  /// 这一科还没有任何证据（九科的学情在同一张表里，按科目看）。
  bool isEmptyFor(Subject subject) => mastery.values.every(
    (m) => !m.hasEvidence || graph.subjectOf(m.kpId) != subject,
  );

  double evidenceOf(String kp) => mastery[kp]?.n ?? 0;

  bool hasEvidence(String kp) => mastery[kp]?.hasEvidence ?? false;

  /// 有证据时的掌握度（0～1）；没练过返回 null，界面显示"未学"而不是编一个数。
  double? masteryOf(String kp) {
    final m = mastery[kp];
    return m != null && m.hasEvidence ? m.mastery : null;
  }

  /// 没练过的知识点按年级先验估计，只用来排序，不给学生看数字。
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

  /// 复习到期的知识点（达到过"有把握"、还没通过最后一级的）。九科都在里面；只要一科的用 [dueFor]。
  List<String> get due => [
    for (final m in mastery.values)
      if (m.masteredAt == null &&
          m.review != null &&
          !m.review!.dueAt.isAfter(now))
        m.kpId,
  ]..sort();

  /// 一科里复习到期的知识点。
  List<String> dueFor(Subject subject) => [
    for (final kp in due)
      if (graph.subjectOf(kp) == subject) kp,
  ];

  /// 卡点：状态为"卡点"的知识点。
  List<String> get stuck => [
    for (final p in graph.all)
      if (statusOf(p.id) == KpStatus.stuck) p.id,
  ];

  /// 这个知识点为什么是现在的状态：结构化的理由，界面套模板翻译成人话。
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

  /// 给推题请求用的紧凑学情（只列有证据的），最多 [limit] 个，证据多的优先。给了 [subject] 只列这一科的
  /// （网关一次只给一科推题，别的科的证据占名额还用不上）。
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

  /// 各状态的知识点数量（图谱顶部的汇总）。
  Map<KpStatus, int> countByStatus({bool Function(String kp)? where}) {
    final counts = {for (final s in KpStatus.values) s: 0};
    for (final p in graph.all) {
      if (where != null && !where(p.id)) continue;
      final s = statusOf(p.id);
      counts[s] = counts[s]! + 1;
    }
    return counts;
  }

  /// 和 [before] 相比，这些知识点的变化（结果页的"掌握度变化"）。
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

/// 一个知识点在一组练习前后的变化。
class MasteryChange {
  const MasteryChange({
    required this.kpId,
    required this.before,
    required this.after,
    required this.statusBefore,
    required this.statusAfter,
  });

  final String kpId;

  /// 练之前的掌握度；null 表示这个知识点是第一次有证据。
  final double? before;
  final double after;
  final KpStatus statusBefore;
  final KpStatus statusAfter;

  bool get isNew => before == null;

  double get delta => after - (before ?? after);

  bool get statusChanged => statusBefore != statusAfter;

  /// 变化够大才值得在结果页单独说（避免"+1%"这种噪声）。
  bool get notable => isNew || delta.abs() >= 0.03 || statusChanged;
}

/// 一个知识点现在的状态背后的原因（结构化，界面翻译成"最近 5 次错了 3 次；前置只有 55%"）。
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

  /// 作答证据量。
  final double evidence;

  /// 最近几次（最多 5 次）一共几次、错了几次。
  final int recentTotal;
  final int recentWrong;

  /// 拖后腿的前置（有证据、偏弱的那个）和它的掌握度百分比。
  final String? weakPrerequisite;
  final int? weakPrerequisitePercent;

  bool get recentAllRight => recentTotal > 0 && recentWrong == 0;
}
