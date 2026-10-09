import 'package:flutter/widgets.dart';

import '../../../../design_system/design_system.dart';
import '../../../../l10n/l10n.dart';
import '../../domain/practice_session.dart';

/// 没做完的一组：继续（主）或放弃。
class ResumeCard extends StatelessWidget {
  const ResumeCard({
    super.key,
    required this.session,
    required this.title,
    required this.onResume,
    required this.onDiscard,
  });

  final PracticeSession session;
  final String title;
  final VoidCallback onResume;
  final VoidCallback onDiscard;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AppCard(
      tone: AppTone.brand,
      padding: AppInsets.cardRoomy,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            l10n.practiceResumeTitle,
            style: context.textStyles.headlineSmall,
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            '$title · ${l10n.practiceResumeProgress(session.answers.length, session.size)}',
            style: context.textStyles.bodyLarge,
          ),
          const SizedBox(height: AppSpacing.l),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              AppButton.text(
                label: l10n.practiceResumeDiscard,
                onPressed: onDiscard,
              ),
              const SizedBox(width: AppSpacing.m),
              AppButton.primary(
                label: l10n.practiceResumeAction,
                onPressed: onResume,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// 今天到期的错题复习：本地的，不需要网络。
class ReviewCard extends StatelessWidget {
  const ReviewCard({super.key, required this.count, required this.onStart});

  final int count;
  final VoidCallback onStart;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AppCard(
      padding: AppInsets.cardRoomy,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TagChip(
            label: l10n.practiceReviewCardTitle,
            icon: AppIcons.review,
            tone: AppTone.hint,
          ),
          const SizedBox(height: AppSpacing.s),
          Text(
            l10n.practiceReviewCardMessage(count),
            style: context.textStyles.titleMedium,
          ),
          const SizedBox(height: AppSpacing.l),
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: AppButton.secondary(
              label: l10n.reviewStart,
              onPressed: onStart,
            ),
          ),
        ],
      ),
    );
  }
}
