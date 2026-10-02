import 'package:material_ui/material_ui.dart';

import '../app_colors.dart';
import '../app_tone.dart';
import '../tokens.dart';
import 'app_card.dart';

/// 统计块：图标 + 数字 + 说明。[highlight] 时整块换成语气的浅底，用来突出一个数字
/// （例如"本周新掌握"用成功语气，回应北极星指标）。
class StatTile extends StatelessWidget {
  const StatTile({
    super.key,
    required this.icon,
    required this.value,
    required this.label,
    this.tone = AppTone.brand,
    this.highlight = false,
  });

  final IconData icon;
  final String value;
  final String label;
  final AppTone tone;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colors;
    final colors = context.tone(tone);
    final textColor = highlight ? colors.onContainer : scheme.onSurface;
    final labelColor = highlight ? colors.onContainer : scheme.onSurfaceVariant;
    return AppCard(
      tone: highlight ? tone : null,
      child: Row(
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              // 高亮时卡片本身已是语气浅底，图标底换成白色才分得开
              color: highlight
                  ? scheme.surfaceContainerLowest
                  : colors.container,
              shape: BoxShape.circle,
            ),
            child: SizedBox.square(
              dimension: AppIconSizes.xl,
              child: Icon(
                icon,
                size: AppIconSizes.m,
                color: colors.onContainer,
              ),
            ),
          ),
          const SizedBox(width: AppSpacing.m),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  value,
                  style: context.textStyles.headlineSmall?.copyWith(
                    color: textColor,
                  ),
                ),
                Text(
                  label,
                  style: context.textStyles.bodyMedium?.copyWith(
                    color: labelColor,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
