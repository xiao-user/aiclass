import 'package:material_ui/material_ui.dart';

import '../app_colors.dart';
import '../app_tone.dart';
import '../tokens.dart';
import 'app_card.dart';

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
