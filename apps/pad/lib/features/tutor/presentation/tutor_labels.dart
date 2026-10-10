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
