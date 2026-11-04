import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';

import '../app_colors.dart';
import '../app_tone.dart';
import '../hub/hub_block_scope.dart';
import '../tokens.dart';

/// 小标签：知识点、错因、状态等。按 [tone] 着色，默认中性灰。
///
/// [subtle] 为 true 时底色用语气的淡底（Radix 2 阶，03 第 2.1 节「淡底」）：
/// 诊断里的错因 / 状态标签、讲题结束卡的标签用它；图标和文字不变。
class TagChip extends StatelessWidget {
  const TagChip({
    super.key,
    required this.label,
    this.icon,
    this.tone = AppTone.neutral,
    this.subtle = false,
  });

  final String label;
  final IconData? icon;
  final AppTone tone;
  final bool subtle;

  @override
  Widget build(BuildContext context) {
    final colors = context.tone(tone);
    final onColor = HubBlockScope.coloredOf(context);
    final foreground = onColor
        ? context.hubBlockText
        : tone == AppTone.brand
        ? colors.accent
        : colors.onContainer;
    return FBadge.raw(
      variant: FBadgeVariant.secondary,
      style: FBadgeStyleDelta.delta(
        decoration: DecorationDelta.shapeDelta(
          color: onColor
              ? HubPalette.glassFill
              : subtle
              ? colors.subtle
              : colors.container,
          shape: AppShapes.pill,
        ),
      ),
      builder: (context, style) => Padding(
        padding: AppInsets.tag,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: AppIconSizes.xs, color: foreground),
              const SizedBox(width: AppSpacing.xs),
            ],
            Flexible(
              child: Text(
                label,
                style: context.textStyles.labelMedium?.copyWith(
                  color: foreground,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 步骤序号：品牌浅底的圆点，里面是数字，与一行正文等高。
class StepNumber extends StatelessWidget {
  const StepNumber({super.key, required this.number});

  final int number;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colors;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.primaryContainer,
        shape: BoxShape.circle,
      ),
      child: SizedBox.square(
        dimension: AppSizes.stepBadge,
        child: Center(
          child: Text(
            '$number',
            style: context.textStyles.labelMedium?.copyWith(
              color: scheme.primary,
            ),
          ),
        ),
      ),
    );
  }
}

/// 区块标题，可带右侧操作。
class SectionHeader extends StatelessWidget {
  const SectionHeader({super.key, required this.title, this.trailing});

  final String title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.m),
      child: Row(
        children: [
          Expanded(child: Text(title, style: context.textStyles.titleLarge)),
          ?trailing,
        ],
      ),
    );
  }
}

/// "AI 生成"标识：独立 AI 内容卡片使用；带练对话使用底部常驻标识。
class AiBadge extends StatelessWidget {
  const AiBadge({super.key, required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final color = context.appColors.aiBadge;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(AppIcons.ai, size: AppIconSizes.xs, color: color),
        const SizedBox(width: AppSpacing.xs),
        Text(
          label,
          style: context.textStyles.labelSmall?.copyWith(color: color),
        ),
      ],
    );
  }
}
