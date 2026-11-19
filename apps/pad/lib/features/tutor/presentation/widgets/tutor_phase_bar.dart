import 'package:flutter/widgets.dart';

import '../../../../design_system/design_system.dart';
import '../../../../l10n/l10n.dart';
import '../../domain/tutor_protocol.dart';
import '../tutor_labels.dart';

class TutorPhaseBar extends StatelessWidget {
  const TutorPhaseBar({
    super.key,
    required this.phase,
    this.progress,
    this.studyHeader = false,
  });

  final TutorPhase phase;

  final TutorProgress? progress;
  final bool studyHeader;

  static const phases = [
    TutorPhase.understand,
    TutorPhase.strategy,
    TutorPhase.solve,
    TutorPhase.answer,
    TutorPhase.summary,
    TutorPhase.variant,
  ];

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final reported = progress;
    final finished =
        phase == TutorPhase.completed || phase == TutorPhase.variant;
    final String name;
    final String semantics;
    final List<SegmentState> segments;
    if (reported == null) {
      final current = phase == TutorPhase.completed
          ? phases.length
          : phases.indexOf(phase);
      name = l10n.phaseLabel(phase);
      semantics = phase == TutorPhase.completed
          ? l10n.tutorProgressDone
          : l10n.tutorProgress(current + 1, phases.length, name);
      segments = [
        for (var i = 0; i < phases.length; i++)
          if (i < current)
            SegmentState.success
          else if (i == current)
            SegmentState.current
          else
            SegmentState.pending,
      ];
    } else {
      final total = reported.total < 1 ? 1 : reported.total;
      final done = finished ? total : reported.done.clamp(0, total);
      name = finished
          ? l10n.phaseLabel(phase)
          : l10n.tutorProgressSteps(done, total);
      semantics = phase == TutorPhase.completed
          ? l10n.tutorProgressDone
          : l10n.tutorProgressStepsSemantics(done, total);
      segments = [
        for (var i = 0; i < total; i++)
          if (i < done)
            SegmentState.success
          else if (i == done)
            SegmentState.current
          else
            SegmentState.pending,
      ];
    }
    return Semantics(
      container: true,
      excludeSemantics: true,
      label: semantics,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: studyHeader ? double.infinity : AppSizes.contentNarrow,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              name,
              style: context.textStyles.titleSmall?.copyWith(
                color: studyHeader ? HubPalette.onHub : null,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: AppSpacing.xs),
            SegmentedProgress(
              trackColor: studyHeader ? AppStudyColors.pending : null,
              currentColor: studyHeader ? AppStudyColors.current : null,
              successColor: studyHeader ? HubPalette.onHub : null,
              segments: segments,
            ),
          ],
        ),
      ),
    );
  }
}
