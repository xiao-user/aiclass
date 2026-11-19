import 'tutor_protocol.dart';

enum SessionEncouragement { noHints, lightHints, helped, unsolved }

extension SessionOutcomeEncouragement on SessionOutcome {
  SessionEncouragement get encouragement {
    if (!solved || !evidenceEligible) return SessionEncouragement.unsolved;
    if (hintsUsed == 0) return SessionEncouragement.noHints;
    return maxHintLevel < 3
        ? SessionEncouragement.lightHints
        : SessionEncouragement.helped;
  }
}
