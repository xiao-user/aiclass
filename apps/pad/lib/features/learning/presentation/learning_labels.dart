import 'package:flutter/widgets.dart';

import '../../../design_system/design_system.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../domain/kp_status.dart';

extension LearningLabels on AppLocalizations {
  String kpStatusLabel(KpStatus status) => switch (status) {
    KpStatus.notStarted => kpStatusNotStarted,
    KpStatus.learning => kpStatusLearning,
    KpStatus.solid => kpStatusSolid,
    KpStatus.mastered => kpStatusMastered,
    KpStatus.dueReview => kpStatusDueReview,
    KpStatus.stuck => kpStatusStuck,
  };
}

/// 知识点状态在界面上的样子（图谱节点、练习页的标签）：语气 + 图标，对错之外也不只靠颜色。
extension KpStatusStyle on KpStatus {
  AppTone get tone => switch (this) {
    KpStatus.notStarted => AppTone.neutral,
    KpStatus.learning => AppTone.brand,
    KpStatus.solid => AppTone.confident,
    KpStatus.mastered => AppTone.success,
    KpStatus.dueReview => AppTone.hint,
    KpStatus.stuck => AppTone.corrective,
  };

  /// 在枢纽页上用的色相（章节块）。
  HubHue get hue => switch (this) {
    KpStatus.notStarted => HubHue.gray,
    KpStatus.learning => HubHue.blue,
    KpStatus.solid => HubHue.mint,
    KpStatus.mastered => HubHue.green,
    KpStatus.dueReview => HubHue.amber,
    KpStatus.stuck => HubHue.red,
  };

  IconData get icon => switch (this) {
    KpStatus.notStarted => AppIcons.notStarted,
    KpStatus.learning => AppIcons.growth,
    KpStatus.solid => AppIcons.success,
    KpStatus.mastered => AppIcons.award,
    KpStatus.dueReview => AppIcons.review,
    KpStatus.stuck => AppIcons.alert,
  };
}
