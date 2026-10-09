import 'package:flutter/widgets.dart';

import '../../../../design_system/design_system.dart';
import '../../../../l10n/l10n.dart';
import '../../domain/practice_models.dart';
import '../practice_labels.dart';

/// 练习首页上的一张卡片：这一组是什么、为什么推荐、多少题多久、要不要开始。
///
/// [primary] 的那张是这一屏唯一的主按钮，带品牌浅底；其余是次要按钮。
class PracticeSetCard extends StatelessWidget {
  const PracticeSetCard({
    super.key,
    required this.plan,
    required this.title,
    required this.reasons,
    required this.mastery,
    required this.onStart,
    this.primary = false,
  });

  final PracticeSetPlan plan;

  /// 标题：重点知识点的名字，或者"先做一组 6 题的小测"。
  final String title;

  /// 为什么推荐（已经翻译成人话）。
  final List<String> reasons;

  /// 重点知识点现在的掌握度；null 表示还没练过。
  final double? mastery;
  final VoidCallback onStart;
  final bool primary;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final kind = plan.kind;
    final predicted = (plan.predictedSuccess * 100).round();

    final info = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (primary)
          // 主卡片本身是品牌浅底，标签换成图标 + 文字，避免同色糊在一起
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                kind.icon,
                size: AppIconSizes.s,
                color: context.tone(kind.tone).onContainer,
              ),
              const SizedBox(width: AppSpacing.xs),
              Text(
                l10n.practiceKindLabel(kind),
                style: context.textStyles.labelLarge?.copyWith(
                  color: context.tone(kind.tone).onContainer,
                ),
              ),
            ],
          )
        else
          TagChip(
            label: l10n.practiceKindLabel(kind),
            icon: kind.icon,
            tone: kind.tone,
          ),
        const SizedBox(height: AppSpacing.s),
        Text(
          title,
          style: primary
              ? context.textStyles.headlineSmall
              : context.textStyles.titleLarge,
        ),
        for (final reason in reasons.take(primary ? 2 : 1)) ...[
          const SizedBox(height: AppSpacing.xs),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: AppSpacing.xs),
                child: Icon(
                  AppIcons.hint,
                  size: AppIconSizes.xs,
                  color: context.colors.onSurfaceVariant,
                ),
              ),
              const SizedBox(width: AppSpacing.xs),
              Expanded(
                child: Text(
                  reason,
                  style: context.textStyles.bodyMedium?.copyWith(
                    color: context.colors.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
        ],
        const SizedBox(height: AppSpacing.s),
        Text(
          '${l10n.practiceCardMeta(plan.size, plan.estimatedMinutes)}'
          ' · ${l10n.practicePredicted(predicted)}',
          style: context.textStyles.labelLarge?.copyWith(
            color: context.colors.onSurfaceVariant,
          ),
        ),
      ],
    );

    // 摸底小测不是针对某一个知识点，不画掌握度环，用图标
    final Widget ring = kind == PracticeSetKind.diagnostic
        ? Container(
            width: AppSizes.masteryRing,
            height: AppSizes.masteryRing,
            decoration: BoxDecoration(
              color: context.tone(kind.tone).container,
              shape: BoxShape.circle,
            ),
            child: Icon(
              kind.icon,
              size: AppIconSizes.xl,
              color: context.tone(kind.tone).onContainer,
            ),
          )
        : MasteryRing(
            value: mastery,
            size: primary ? AppSizes.masteryRing : AppSizes.masteryRingSmall,
            emptyLabel: l10n.kpStatusNotStarted,
            tone: kind.tone,
          );

    final button = primary
        ? AppButton.primary(label: l10n.practiceStart, onPressed: onStart)
        : AppButton.secondary(label: l10n.practiceStart, onPressed: onStart);

    return AppCard(
      tone: primary ? AppTone.brand : null,
      padding: AppInsets.cardRoomy,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: info),
              const SizedBox(width: AppSpacing.l),
              ring,
            ],
          ),
          const SizedBox(height: AppSpacing.l),
          Align(alignment: AlignmentDirectional.centerEnd, child: button),
        ],
      ),
    );
  }
}
