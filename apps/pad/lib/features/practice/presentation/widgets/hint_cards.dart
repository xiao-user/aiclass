import 'package:flutter/widgets.dart';

import '../../../../design_system/design_system.dart';
import '../../../../l10n/l10n.dart';
import '../../domain/practice_models.dart';

class PracticeHintStack extends StatelessWidget {
  const PracticeHintStack({
    super.key,
    required this.hints,
    required this.loading,
    this.onMore,
  });

  final List<PracticeHint> hints;
  final bool loading;

  final VoidCallback? onMore;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final tone = context.tone(AppTone.hint);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final hint in hints)
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.m),
            child: StaggerIn(
              key: ValueKey(hint.level),
              index: 0,
              child: AppCallout(
                tone: AppTone.hint,
                subtle: true,
                label: l10n.practiceHintLabel(hint.level),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    MathText(
                      hint.hint,
                      style: context.textStyles.bodyLarge?.copyWith(
                        color: tone.onContainer,
                      ),
                    ),
                    if (hint.ai) ...[
                      const SizedBox(height: AppSpacing.s),
                      AiBadge(label: l10n.aiGeneratedLabel),
                    ],
                  ],
                ),
              ),
            ),
          ),
        if (loading)
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.m),
            child: Row(
              children: [
                const AppSpinner(size: AppIconSizes.s),
                const SizedBox(width: AppSpacing.m),
                Text(
                  l10n.practiceHintLoading,
                  style: context.textStyles.bodyMedium?.copyWith(
                    color: context.colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        if (onMore != null && !loading)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: AppButton.text(
              icon: AppIcons.hint,
              label: l10n.practiceHintMore,
              onPressed: onMore,
            ),
          ),
      ],
    );
  }
}
