import 'package:flutter/widgets.dart';

import '../../../../design_system/design_system.dart';
import '../../../../l10n/l10n.dart';
import '../../domain/tutor_protocol.dart';
import '../tutor_labels.dart';

/// 顶栏里的进度条：每一格是备课写好的一个步骤，学生真的做对一步，这一格才变色；
/// 上面一行字写"已完成 2 / 4 步"（原题做对后写"变式巩固"，讲完写"讲完了"）。
///
/// 进度由网关按证据报告（[progress]），不看当前在哪个阶段：AI 可以跳过或回退阶段。
/// 网关没有报告进度时（旧版网关、旧会话）退回按阶段显示：6 格对应 6 个阶段。
/// 做对的格子成功色，当前这格品牌蓝淡底，没到的灰色；讲完全部填满。
class TutorPhaseBar extends StatelessWidget {
  const TutorPhaseBar({
    super.key,
    required this.phase,
    this.progress,
    this.studyHeader = false,
  });

  final TutorPhase phase;

  /// 网关报告的讲题进度；为空就退回按 [phase] 画 6 格。
  final TutorProgress? progress;
  final bool studyHeader;

  /// 退回按阶段显示时的阶段，按顺序。`completed` 不占格子，表示全部走完。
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
    // 做完原题（进入变式）和讲完：全部填满，不管中间是不是逐步做的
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
