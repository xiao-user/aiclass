import 'package:flutter/widgets.dart';

import '../../../../design_system/design_system.dart';
import '../../../../l10n/l10n.dart';
import '../../domain/practice_models.dart';

/// 题目下面的提示：已经要过的提示（琥珀色卡片，标"提示 L1 / L2"，模型生成的带"AI 生成"标识），
/// 正在取时的"正在想提示…"，以及还有下一级时的「再给一点提示」。
class PracticeHintStack extends StatelessWidget {
  const PracticeHintStack({
    super.key,
    required this.hints,
    required this.loading,
    this.onMore,
  });

  final List<PracticeHint> hints;
  final bool loading;

  /// 还有下一级、并且现在能要时才有：点了去要下一条。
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
            // 每条提示出现时升起一次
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
