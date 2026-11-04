import 'package:flutter/widgets.dart';

import '../../../../design_system/design_system.dart';
import '../../../../l10n/l10n.dart';
import '../../domain/session_encouragement.dart';
import '../../domain/tutor_protocol.dart';
import '../../domain/tutor_session.dart';
import '../tutor_labels.dart';

/// 讲题结束卡：里程碑徽章 + 一句鼓励，用时、提示使用情况、是否独立完成、是否已加入复习计划。
class SessionCompleteCard extends StatelessWidget {
  const SessionCompleteCard({
    super.key,
    required this.session,
    required this.outcome,
    required this.recordedMistake,
    required this.onNextProblem,
    required this.onHome,
    this.nextLabel,
    this.pendingNote,
    this.homeLabel,
    this.showHome = true,
    this.nextIcon = AppIcons.camera,
  });

  final TutorSession session;
  final SessionOutcome outcome;
  final bool? recordedMistake;
  final VoidCallback onNextProblem;
  final VoidCallback onHome;

  /// 主按钮的字和图标：默认是"再拍一道"；拍题讲题页里页面上还有没讲完的题时是"下一题"。
  final String? nextLabel;

  /// 结果尚未到齐时占据主操作位置。
  final Widget? pendingNote;
  final String? homeLabel;
  final bool showHome;
  final IconData nextIcon;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final minutes =
        ((session.completedAt ?? DateTime.now())
                    .difference(session.startedAt)
                    .inSeconds /
                60)
            .ceil();

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // 里程碑：一道题真的讲完了。徽章入场一次，配一句针对过程的鼓励；
        // 没解出来（学生选了"今天先到这里"）不放徽章——它只给真的完成了的
        Row(
          children: [
            if (outcome.solved) ...[
              const MilestoneBadge(diameter: AppIconSizes.xl),
              const SizedBox(width: AppSpacing.s),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    outcome.solved
                        ? l10n.tutorCompleteTitle
                        : l10n.tutorStoppedTitle,
                    style: context.textStyles.titleLarge,
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    l10n.encouragementLabel(outcome.encouragement),
                    style: context.textStyles.bodyLarge?.copyWith(
                      color: context.colors.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.m),
        Wrap(
          spacing: AppSpacing.s,
          runSpacing: AppSpacing.s,
          children: [
            TagChip(
              label: l10n.tutorCompleteMinutes(minutes),
              icon: AppIcons.timer,
            ),
            TagChip(
              label: outcome.hintsUsed == 0
                  ? l10n.tutorCompleteNoHints
                  : l10n.tutorCompleteHints(
                      outcome.hintsUsed,
                      outcome.maxHintLevel,
                    ),
              icon: AppIcons.hint,
            ),
            if (outcome.independent)
              TagChip(
                label: l10n.tutorCompleteIndependent,
                icon: AppIcons.star,
                tone: AppTone.success,
                subtle: true,
              ),
            if (recordedMistake ?? false)
              TagChip(
                label: l10n.tutorCompleteAddedToReview,
                icon: AppIcons.review,
                tone: AppTone.hint,
                subtle: true,
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.l),
        Align(
          alignment: AlignmentDirectional.centerEnd,
          child: Wrap(
            spacing: AppSpacing.m,
            runSpacing: AppSpacing.s,
            children: [
              if (showHome)
                AppButton.secondary(
                  onPressed: onHome,
                  label: homeLabel ?? l10n.tutorBackHome,
                ),
              if (pendingNote != null)
                pendingNote!
              else
                AppButton.primary(
                  onPressed: onNextProblem,
                  icon: nextIcon,
                  label: nextLabel ?? l10n.tutorNextProblem,
                ),
            ],
          ),
        ),
      ],
    );
  }
}
