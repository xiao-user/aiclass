import 'package:flutter/widgets.dart';
import 'package:forui/forui.dart';

import '../app_colors.dart';
import '../feedback/app_feedback.dart';
import '../tokens.dart';
import 'hub_block.dart';

/// 真实统计与导航的中性面板，不增加装饰色或虚构图表。
class HubSummaryPanel extends StatelessWidget {
  const HubSummaryPanel({super.key, required this.builder});
  final Widget Function(BuildContext, BoxConstraints) builder;

  @override
  Widget build(BuildContext context) =>
      HubBlock(hue: HubHue.blue, neutral: true, builder: builder);
}

/// 面板内的简洁导航/信息行。整行可点，实际摘要仍由原来的题目渲染器提供。
class HubSummaryRow extends StatelessWidget {
  const HubSummaryRow({
    super.key,
    required this.title,
    this.icon,
    this.subtitle,
    this.value,
    this.onTap,
    this.showChevron = true,
    this.detail,
    this.detailMaxLines = 2,
  });
  final String title;
  final IconData? icon;
  final String? subtitle;
  final String? value;
  final VoidCallback? onTap;
  final bool showChevron;
  final Widget? detail;
  final int detailMaxLines;

  @override
  Widget build(BuildContext context) {
    Widget content(bool pressed) => DecoratedBox(
      decoration: ShapeDecoration(
        color: pressed ? HubPalette.pressedOverlay : null,
        shape: AppShapes.card,
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            ConstrainedBox(
              constraints: const BoxConstraints(
                minHeight: AppSizes.minTouchTarget - AppSpacing.s,
              ),
              child: Row(
                children: [
                  if (icon != null) ...[
                    Icon(
                      AppIcons.filled(icon!),
                      size: AppIconSizes.m,
                      color: HubPalette.onHub,
                    ),
                    const SizedBox(width: AppSpacing.m),
                  ],
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: context.textStyles.titleMedium?.copyWith(
                            color: HubPalette.onHub,
                          ),
                        ),
                        if (subtitle != null) ...[
                          const SizedBox(height: AppSpacing.xs),
                          Text(
                            subtitle!,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: context.textStyles.bodySmall?.copyWith(
                              color: HubPalette.onHubSecondary,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (value != null) ...[
                    const SizedBox(width: AppSpacing.s),
                    Text(
                      value!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.textStyles.bodySmall?.copyWith(
                        color: HubPalette.onHubSecondary,
                      ),
                    ),
                  ],
                  if (onTap != null && showChevron) ...[
                    const SizedBox(width: AppSpacing.s),
                    const Icon(
                      AppIcons.chevronRight,
                      size: AppIconSizes.s,
                      color: HubPalette.onHubMuted,
                    ),
                  ],
                ],
              ),
            ),
            if (detail != null) ...[
              const SizedBox(height: AppSpacing.xs),
              SizedBox(
                height:
                    MediaQuery.textScalerOf(context)
                        .scale(AppFontSizes.bodyMedium) *
                    1.55 *
                    detailMaxLines,
                child: detail,
              ),
            ],
          ],
        ),
      ),
    );
    if (onTap == null) return content(false);
    return FTappable.static(
      semanticsLabel: [title, ?subtitle, ?value].join('，'),
      onPress: () {
        context.feedback.fire(FeedbackEvent.press);
        onTap!();
      },
      builder: (context, variants, _) =>
          content(variants.contains(FTappableVariant.pressed)),
    );
  }
}

/// 面板内真实数量，读屏完整读出数量和指标。
class HubMetric extends StatelessWidget {
  const HubMetric({super.key, required this.value, required this.label});
  final String value;
  final String label;

  @override
  Widget build(BuildContext context) => Semantics(
    label: '$value $label',
    excludeSemantics: true,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: context.textStyles.headlineSmall?.copyWith(
            color: HubPalette.onHub,
          ),
        ),
        const SizedBox(height: AppSpacing.xs),
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: context.textStyles.labelMedium?.copyWith(
            color: HubPalette.onHubSecondary,
          ),
        ),
      ],
    ),
  );
}
