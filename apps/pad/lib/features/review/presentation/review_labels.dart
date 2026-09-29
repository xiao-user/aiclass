import '../../../l10n/generated/app_localizations.dart';
import '../domain/review_state.dart';

extension ReviewLabels on AppLocalizations {
  String reviewOutcomeLabel(ReviewOutcome outcome) => switch (outcome) {
    ReviewOutcome.independent => reviewOutcomeIndependent,
    ReviewOutcome.withHelp => reviewOutcomeWithHelp,
    ReviewOutcome.wrong => reviewOutcomeWrong,
  };
}
