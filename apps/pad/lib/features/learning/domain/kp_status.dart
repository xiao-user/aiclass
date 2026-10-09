import 'kp_mastery.dart';
import 'mastery_model.dart';

/// 知识点的状态（给界面用：图谱节点的颜色和图标、练习页的标签）。规则见
/// docs/product/04-learning-system.md 第 4 节，界面不自己判断。
enum KpStatus {
  /// 没有证据。
  notStarted,

  /// 有证据，掌握度还不到"有把握"。
  learning,

  /// 掌握度 ≥ 80%，证据足够。
  solid,

  /// 通过了 30 天那一级复习。
  mastered,

  /// 已经有把握，但复习到期了。
  dueReview,

  /// 最近连续出错，并且某个前置掌握度不足。
  stuck,
}

KpStatus classifyStatus(
  KpMastery? m, {
  required DateTime now,
  required bool weakPrerequisite,
}) {
  if (m == null || !m.hasEvidence) return KpStatus.notStarted;
  if (m.masteredAt != null) return KpStatus.mastered;
  final wrongRecently = m.recent.where((right) => !right).length;
  if (wrongRecently >= 2 && weakPrerequisite) return KpStatus.stuck;
  final review = m.review;
  if (review != null && !review.dueAt.isAfter(now)) return KpStatus.dueReview;
  if (m.n >= MasteryModel.solidEvidence &&
      m.mastery >= MasteryModel.solidMastery) {
    return KpStatus.solid;
  }
  return KpStatus.learning;
}
