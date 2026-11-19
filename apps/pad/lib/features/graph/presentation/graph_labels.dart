import '../../../l10n/generated/app_localizations.dart';
import '../../learning/learning.dart';

extension GraphLabels on AppLocalizations {
  String kpWhy(KpExplanation why, String Function(String id) nameOf) {
    final weak = why.weakPrerequisite;
    final percent = why.weakPrerequisitePercent;
    return switch (why.status) {
      KpStatus.notStarted => graphWhyNotStarted,
      KpStatus.learning =>
        weak != null && percent != null
            ? graphWhyLearningWeak(nameOf(weak), percent)
            : graphWhyLearning(why.recentTotal, why.recentWrong),
      KpStatus.solid =>
        why.recentAllRight
            ? graphWhySolidClean(why.recentTotal)
            : graphWhySolid(why.recentTotal, why.recentWrong),
      KpStatus.mastered => graphWhyMastered,
      KpStatus.dueReview => graphWhyDue,
      KpStatus.stuck =>
        weak != null && percent != null
            ? graphWhyStuck(
                why.recentTotal,
                why.recentWrong,
                nameOf(weak),
                percent,
              )
            : graphWhyStuckNoPrereq(why.recentTotal, why.recentWrong),
    };
  }

  String graphNodeSemantics(String name, KpStatus status, double? mastery) =>
      mastery == null
      ? graphNodeLabelNew(name, kpStatusLabel(status))
      : graphNodeLabel(name, kpStatusLabel(status), (mastery * 100).round());
}
