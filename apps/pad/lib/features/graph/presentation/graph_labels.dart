import '../../../l10n/generated/app_localizations.dart';
import '../../learning/learning.dart';

extension GraphLabels on AppLocalizations {
  /// 这个知识点为什么是现在的状态，一句人话。[nameOf] 把知识点编号变成名字。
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

  /// 读屏用的节点说明："二次函数，学习中，掌握度 62%"。
  String graphNodeSemantics(String name, KpStatus status, double? mastery) =>
      mastery == null
      ? graphNodeLabelNew(name, kpStatusLabel(status))
      : graphNodeLabel(name, kpStatusLabel(status), (mastery * 100).round());
}
