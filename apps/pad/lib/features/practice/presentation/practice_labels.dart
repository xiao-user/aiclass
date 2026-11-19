import 'package:flutter/widgets.dart';

import '../../../design_system/design_system.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../domain/practice_models.dart';

extension PracticeLabels on AppLocalizations {
  String practiceReportReasonLabel(ProblemReportReason reason) =>
      switch (reason) {
        ProblemReportReason.wrongAnswer => practiceReportWrongAnswer,
        ProblemReportReason.unclear => practiceReportUnclear,
        ProblemReportReason.display => practiceReportDisplay,
        ProblemReportReason.other => practiceReportOther,
      };

  String? practiceStopLabel(AdaptiveStopReason? reason) => switch (reason) {
    null || AdaptiveStopReason.size => null,
    AdaptiveStopReason.mastered => practiceStopMastered,
    AdaptiveStopReason.spinning => practiceStopSpinning,
    AdaptiveStopReason.tooHard => practiceStopTooHard,
    AdaptiveStopReason.exhausted => practiceStopExhausted,
    AdaptiveStopReason.offline => practiceStopOffline,
  };

  String practiceKindLabel(PracticeSetKind kind) => switch (kind) {
    PracticeSetKind.mixed => practiceKindMixed,
    PracticeSetKind.challenge => practiceKindChallenge,
    PracticeSetKind.chapter => practiceKindChapter,
    PracticeSetKind.diagnostic => practiceKindDiagnostic,
  };

  String planReasonText(
    PlanReason reason,
    String Function(String id) nameOf, {
    String Function(String id)? skillNameOf,
    int? diagnosticCount,
  }) {
    final kp = reason.kp == null ? '' : nameOf(reason.kp!);
    final other = reason.otherKp == null ? '' : nameOf(reason.otherKp!);
    final skill = reason.skill == null
        ? ''
        : (skillNameOf ?? nameOf)(reason.skill!);
    return switch (reason.code) {
      ReasonCode.weak =>
        reason.mastery == null
            ? planReasonWeakNoPercent(kp)
            : planReasonWeak(kp, reason.mastery!),
      ReasonCode.prerequisite =>
        reason.mastery == null || reason.otherMastery == null
            ? planReasonPrerequisiteShort(kp, other)
            : planReasonPrerequisite(
                kp,
                reason.mastery!,
                other,
                reason.otherMastery!,
              ),
      ReasonCode.probe => planReasonProbe(kp),
      ReasonCode.review => planReasonReview(kp),
      ReasonCode.challenge =>
        reason.mastery == null
            ? planReasonChallengeNoPercent(kp)
            : planReasonChallenge(kp, reason.mastery!),
      ReasonCode.diagnostic => planReasonDiagnostic,
      ReasonCode.skill => planReasonSkill(skill, kp),
      ReasonCode.confirm => planReasonConfirm(skill),
      ReasonCode.diagnosis => planReasonDiagnosis(reason.text ?? ''),
    };
  }
}

extension PracticeKindStyle on PracticeSetKind {
  AppTone get tone => switch (this) {
    PracticeSetKind.mixed => AppTone.brand,
    PracticeSetKind.challenge => AppTone.summary,
    PracticeSetKind.chapter => AppTone.brand,
    PracticeSetKind.diagnostic => AppTone.hint,
  };

  IconData get icon => switch (this) {
    PracticeSetKind.mixed => AppIcons.growth,
    PracticeSetKind.challenge => AppIcons.challenge,
    PracticeSetKind.chapter => AppIcons.knowledge,
    PracticeSetKind.diagnostic => AppIcons.diagnosis,
  };
}
