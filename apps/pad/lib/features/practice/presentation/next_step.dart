import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/utils/clock.dart';
import '../../../shared/domain/enums.dart';
import '../../learning/learning.dart';
import '../data/practice_providers.dart';
import '../domain/practice_models.dart';
import '../domain/practice_session.dart';

sealed class NextStep {
  const NextStep();
}

final class ResumeStep extends NextStep {
  const ResumeStep(this.session);

  final PracticeSession session;
}

final class QuotaStep extends NextStep {
  const QuotaStep(this.limit);

  final int limit;
}

final class PlanStep extends NextStep {
  const PlanStep(this.plan);

  final PracticeSetPlan plan;
}

final class ChapterStartStep extends NextStep {
  const ChapterStartStep(this.kpId);

  final String kpId;
}

final currentChapterProvider = Provider<String?>((ref) {
  final catalog = ref.watch(subjectCatalogProvider);
  if (catalog == null) return null;
  final snapshot = ref.watch(learningSnapshotProvider).value;
  return currentChapter(
    catalog.all,
    grade: ref.watch(studentGradeProvider),
    term: termOfMonth(ref.watch(clockProvider).now().month),
    mastered: snapshot == null
        ? null
        : (kp) => snapshot.statusOf(kp) == KpStatus.mastered,
  );
});

final nextStepProvider = Provider<NextStep?>((ref) {
  final resumable = ref.watch(resumableSessionProvider).value;
  if (resumable != null) return ResumeStep(resumable);

  final quota = ref.watch(practiceQuotaProvider);
  if (quota.reached) return QuotaStep(quota.limit);

  final recommendations = ref.watch(recommendationsProvider);
  final plans = recommendations.value ?? const [];
  final plan =
      plans
          .where((s) => s.reasons.firstOrNull?.code == ReasonCode.diagnosis)
          .firstOrNull ??
      plans
          .where(
            (s) =>
                s.kind == PracticeSetKind.mixed ||
                s.kind == PracticeSetKind.diagnostic,
          )
          .firstOrNull;
  if (plan != null) return PlanStep(plan);
  if (ref.watch(practiceSubjectProvider) == Subject.math ||
      !recommendations.hasValue ||
      recommendations.isLoading) {
    return null;
  }
  final kp = ref.watch(currentChapterProvider);
  return kp == null ? null : ChapterStartStep(kp);
});
