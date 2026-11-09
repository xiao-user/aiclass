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
          // 学生选的错因优先；讲题时发现的误解、讲完时的点评换成最近这次的，这次没有就保留原来的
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

  /// 讲题结果里的误解描述，空白算没有。
  static String? _diagnosisOf(SessionOutcome outcome) {
    final text = outcome.diagnosis?.trim();
    return text == null || text.isEmpty ? null : text;
  }

  /// 误解落到的细分知识点，空白算没有。
  static String? _focusSkillOf(SessionOutcome outcome) {
    final id = outcome.focusSkill?.trim();
    return id == null || id.isEmpty ? null : id;
  }

  /// 讲完时的点评（收尾的话），空白算没有。
  static String? _recapOf(SessionOutcome outcome) {
    final text = outcome.recap?.trim();
    return text == null || text.isEmpty ? null : text;
  }
}
