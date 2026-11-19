import '../../review/domain/review_scheduler.dart';
import '../../tutor/domain/tutor_protocol.dart';
import '../../tutor/domain/tutor_session.dart';
import 'mistake_entry.dart';

abstract final class MistakeRules {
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
          diagnosis: _diagnosisOf(outcome) ?? entry.diagnosis,
          focusSkill: _focusSkillOf(outcome) ?? entry.focusSkill,
          tutorRecap: _recapOf(outcome) ?? entry.tutorRecap,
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
      diagnosis: _diagnosisOf(outcome),
      focusSkill: _focusSkillOf(outcome),
      tutorRecap: _recapOf(outcome),
      finalAnswer: outcome.finalAnswer,
      methodPoints: outcome.methodPoints,
      createdAt: now,
      review: scheduler.initial(now),
    );
  }

  static String? _diagnosisOf(SessionOutcome outcome) {
    final text = outcome.diagnosis?.trim();
    return text == null || text.isEmpty ? null : text;
  }

  static String? _focusSkillOf(SessionOutcome outcome) {
    final id = outcome.focusSkill?.trim();
    return id == null || id.isEmpty ? null : id;
  }

  static String? _recapOf(SessionOutcome outcome) {
    final text = outcome.recap?.trim();
    return text == null || text.isEmpty ? null : text;
  }
}
