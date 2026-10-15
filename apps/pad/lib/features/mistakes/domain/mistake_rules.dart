import '../../review/domain/review_scheduler.dart';
import '../../tutor/domain/tutor_protocol.dart';
import '../../tutor/domain/tutor_session.dart';
import 'mistake_entry.dart';

/// 错题自动入本的规则，见 docs/product/features/mistakes.md。
abstract final class MistakeRules {
  /// 用到 L3 及以上提示、答错过、没做出来、或者变式题没做对，都要加入错题本。
  static bool shouldRecord(SessionOutcome outcome) =>
      outcome.evidenceEligible &&
      (!outcome.solved ||
          outcome.maxHintLevel >= 3 ||
          outcome.wrongAttempts > 0 ||
          (outcome.variantOutcome == null && outcome.variantCorrect == false));

  static MistakeEntry enrich(MistakeEntry entry, SessionOutcome outcome) =>
      !outcome.evidenceEligible
      ? entry
      : entry.copyWith(
          finalAnswer: entry.finalAnswer?.trim().isNotEmpty == true
              ? entry.finalAnswer
              : outcome.finalAnswer,
          methodPoints: entry.methodPoints.isNotEmpty
              ? entry.methodPoints
              : outcome.methodPoints,
          knowledgePointIds: {
            ...entry.knowledgePointIds,
            ...outcome.knowledgePointIds,
          }.toList(),
          errorCause: entry.errorCause ?? outcome.suggestedErrorCause,
        );

  static bool shouldRecordVariant(VariantOutcome outcome) =>
      outcome.evidenceEligible &&
      (outcome.correct != true ||
          outcome.maxHintLevel >= 3 ||
          outcome.wrongAttempts > 0);

  static MistakeEntry fromVariant(
    TutorSession session,
    VariantOutcome outcome, {
    required DateTime now,
    ReviewScheduler scheduler = const ReviewScheduler(),
  }) => MistakeEntry(
    id: 'tutor:${session.id}:variant',
    problem: outcome.problem,
    source: MistakeSource.tutor,
    knowledgePointIds: outcome.problem.knowledgePointIds,
    finalAnswer: outcome.finalAnswer,
    methodPoints: outcome.methodPoints,
    createdAt: now,
    review: scheduler.initial(now),
  );

  static MistakeEntry fromSession(
    TutorSession session,
    SessionOutcome outcome, {
    required DateTime now,
    ReviewScheduler scheduler = const ReviewScheduler(),
  }) {
    return MistakeEntry(
      id: 'tutor:${session.id}',
      problem: session.problem,
      source: MistakeSource.tutor,
      sessionId: session.id,
      knowledgePointIds: outcome.knowledgePointIds.isNotEmpty
          ? outcome.knowledgePointIds
          : session.problem.knowledgePointIds,
      errorCause: outcome.suggestedErrorCause,
      finalAnswer: outcome.finalAnswer,
      methodPoints: outcome.methodPoints,
      createdAt: now,
      review: scheduler.initial(now),
    );
  }
}
