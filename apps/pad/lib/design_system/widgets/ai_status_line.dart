import 'package:flutter/widgets.dart';

import '../app_colors.dart';
import '../motion/ai_sparkle.dart';
import '../motion/grapheme_reveal.dart';
import '../motion/shimmer.dart';
import '../tokens.dart';

class AiStatusLine extends StatelessWidget {
  const AiStatusLine({
    super.key,
    required this.label,
    this.running = true,
    this.style,
    this.sparkleSize = AppIconSizes.s,
    this.doneIcon = AppIcons.check,
  });

  final String label;

  final bool running;

  final TextStyle? style;
  final double sparkleSize;

  final IconData doneIcon;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final textStyle = style ?? context.textStyles.bodySmall;
    return Row(
      children: [
        SizedBox.square(
          dimension: sparkleSize,
          child: running
              ? AiSparkle(size: sparkleSize)
              : Icon(
                  doneIcon,
                  size: sparkleSize,
                  color: colors.onSurfaceVariant,
                ),
        ),
        const SizedBox(width: AppSpacing.s),
        Expanded(
          child: Shimmer(
            active: running,
            child: GraphemeRevealText.text(
              label,
              style: textStyle?.copyWith(color: colors.onSurface),
            ),
          ),
        ),
      ],
    );
  }
}
