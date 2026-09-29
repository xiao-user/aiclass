import '../../../l10n/l10n.dart';
import '../domain/session_encouragement.dart';

extension TutorLabels on AppLocalizations {
  String encouragementLabel(SessionEncouragement encouragement) =>
      switch (encouragement) {
        SessionEncouragement.noHints => tutorCompleteEncourageNoHints,
        SessionEncouragement.lightHints => tutorCompleteEncourageLightHints,
        SessionEncouragement.helped => tutorCompleteEncourageHelped,
        SessionEncouragement.unsolved => tutorCompleteEncourageUnsolved,
      };
}
