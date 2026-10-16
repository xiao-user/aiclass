import 'package:flutter/widgets.dart';

import '../app_colors.dart';
import '../motion/ai_sparkle.dart';
import '../motion/grapheme_reveal.dart';
import '../motion/shimmer.dart';
import '../tokens.dart';

/// AI "正在做什么"的一行：左边星光（做完是 ✓ 或 [doneIcon]），右边一句话。
///
/// 进行中的文字有一道光扫过；[label] 换成下一句时，新的一句逐字显示（前后一样的开头不重播）。
/// 讲题页的思考行、对话区的状态行、全屏过程页的每一步共用。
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

  /// 还在做：星光闪、文字扫光。做完是 ✓ 和静止的文字。
  final bool running;

  /// 文字样式；颜色不起作用（扫光决定颜色）。默认 `bodySmall`。
  final TextStyle? style;
  final double sparkleSize;

  /// 不在进行时左边的图标：默认 ✓；没有正常做完的（失败、转到后台）换一个。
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
