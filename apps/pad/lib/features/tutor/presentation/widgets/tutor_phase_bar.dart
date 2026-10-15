import 'package:flutter/widgets.dart';

import '../../../../design_system/design_system.dart';
import '../../../../l10n/l10n.dart';
import '../../domain/tutor_protocol.dart';
import '../tutor_labels.dart';

/// 顶栏里的步骤条：6 格对应教学流程的 6 个阶段，上面一行字写当前是哪一步。
/// 走过的格子成功色，当前这格品牌蓝淡底，没到的灰色；讲完全部填满。
class TutorPhaseBar extends StatelessWidget {
  const TutorPhaseBar({
    super.key,
    required this.phase,
    this.studyHeader = false,
  });

  final TutorPhase phase;
  final bool studyHeader;

  /// 步骤条上的阶段，按顺序。`completed` 不占格子，表示全部走完。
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
    final finished = phase == TutorPhase.completed;
    final current = finished ? phases.length : phases.indexOf(phase);
    final name = l10n.phaseLabel(phase);
    return Semantics(
      container: true,
      excludeSemantics: true,
      label: finished
          ? l10n.tutorProgressDone
          : l10n.tutorProgress(current + 1, phases.length, name),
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
              segments: [
                for (var i = 0; i < phases.length; i++)
                  if (i < current)
                    SegmentState.success
                  else if (i == current)
                    SegmentState.current
                  else
                    SegmentState.pending,
              ],
            ),
          ],
        ),
      ),
    );
  }
}
