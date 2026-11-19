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

extension KpStatusStyle on KpStatus {
  AppTone get tone => switch (this) {
    KpStatus.notStarted => AppTone.neutral,
    KpStatus.learning => AppTone.brand,
    KpStatus.solid => AppTone.confident,
    KpStatus.mastered => AppTone.success,
    KpStatus.dueReview => AppTone.hint,
    KpStatus.stuck => AppTone.corrective,
  };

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
