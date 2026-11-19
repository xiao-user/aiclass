import '../../../l10n/l10n.dart';
import '../domain/session_encouragement.dart';
import '../domain/tutor_protocol.dart';

extension TutorLabels on AppLocalizations {
  String encouragementLabel(SessionEncouragement encouragement) =>
      switch (encouragement) {
        SessionEncouragement.noHints => tutorCompleteEncourageNoHints,
        SessionEncouragement.lightHints => tutorCompleteEncourageLightHints,
        SessionEncouragement.helped => tutorCompleteEncourageHelped,
        SessionEncouragement.unsolved => tutorCompleteEncourageUnsolved,
      };

  String activityLabel(TutorActivity item) {
    if (item.summary?.isNotEmpty ?? false) return item.summary!;
    if (item.operation == 'validation') return tutorActivityValidation;
    if (item.operation == 'tool') return tutorActivityTool;
    if (item.operation == 'prepare' && item.skill == 'tutor.local') {
      return tutorActivityLocal;
    }
    return switch (item.skill) {
      'tutor.plan' => tutorActivityPrepare,
      'problem.solve' || 'tutor.solve' => tutorActivitySolve,
      'tutor.judge' => tutorActivityJudge,
      'tutor.decide' => tutorActivityDecide,
      'tutor.review_question' => tutorActivityReview,
      'tutor.hint' ||
      'tutor.wrapup' ||
      'explain.script' ||
      'tutor.respond' ||
      'tutor.explain' => tutorActivityRespond,
      'ask.turn' => askActivityThink,
      _ => tutorActivityGeneric,
    };
  }

  String activityLine(TutorActivity item) => switch (item.state) {
    'failed' => '${activityLabel(item)} · $tutorActivityFailed',
    'background' => '${activityLabel(item)} · $tutorActivityBackground',
    _ => activityLabel(item),
  };

  String phaseLabel(TutorPhase phase) => switch (phase) {
    TutorPhase.understand => tutorPhaseUnderstand,
    TutorPhase.strategy => tutorPhaseStrategy,
    TutorPhase.solve => tutorPhaseSolve,
    TutorPhase.answer => tutorPhaseAnswer,
    TutorPhase.summary => tutorPhaseSummary,
    TutorPhase.variant => tutorPhaseVariant,
    TutorPhase.completed => tutorPhaseCompleted,
  };
}
