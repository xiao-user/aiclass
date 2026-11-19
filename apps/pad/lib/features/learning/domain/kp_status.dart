import 'kp_mastery.dart';
import 'mastery_model.dart';

enum KpStatus { notStarted, learning, solid, mastered, dueReview, stuck }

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
