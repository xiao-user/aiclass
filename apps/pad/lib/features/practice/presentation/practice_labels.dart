import 'package:flutter/widgets.dart';

import '../../../design_system/design_system.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../domain/practice_models.dart';

extension PracticeLabels on AppLocalizations {
  /// 「这道题有问题」的理由。
  String practiceReportReasonLabel(ProblemReportReason reason) =>
      switch (reason) {
        ProblemReportReason.wrongAnswer => practiceReportWrongAnswer,
        ProblemReportReason.unclear => practiceReportUnclear,
        ProblemReportReason.display => practiceReportDisplay,
        ProblemReportReason.other => practiceReportOther,
      };

  /// 逐题模式的一组为什么提前结束（结果页）；做满了是 null，不用说。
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

  /// 把网关给的理由码翻译成人话。[nameOf] 把知识点编号变成名字。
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

/// 一组练习的样子：标签的语气和图标。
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
