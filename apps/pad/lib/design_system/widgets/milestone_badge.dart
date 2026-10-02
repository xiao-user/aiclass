import 'package:material_ui/material_ui.dart';

import '../app_tone.dart';
import '../tokens.dart';

/// 里程碑徽章：做成了一件真事（讲完一道题、复习完一轮、完成引导）时出现一次。
///
/// 克制：入场时缩放并淡入（[AppMotion.celebrate]，带轻微回弹），外圈扩散一次后消失。
/// 不循环、不发声、不撒花；开启"减少动态效果"时直接静止显示。
/// 使用场景与原则见 docs/product/03-design-system.md 第 5 节。
class MilestoneBadge extends StatelessWidget {
  const MilestoneBadge({
    super.key,
    this.icon = AppIcons.check,
    this.tone = AppTone.success,
    this.diameter = AppIconSizes.hero,
  });

  final IconData icon;
  final AppTone tone;
  final double diameter;

  @override
  Widget build(BuildContext context) {
    final colors = context.tone(tone);
    // 外圈向外扩散，占用的空间要预留出来，否则会把周围的布局顶开
    final ringSpread = diameter * 0.5;
    return ExcludeSemantics(
      child: SizedBox.square(
        dimension: diameter + ringSpread,
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: 1),
          duration: context.motion(AppMotion.celebrate),
          builder: (context, t, _) {
            final appear = AppMotion.standard.transform((t / 0.4).clamp(0, 1));
            final scale = 0.6 + 0.4 * AppMotion.bounce.transform(t);
            final ringT = ((t - 0.2) / 0.8).clamp(0.0, 1.0);
            final ringScale = 1 + 0.5 * AppMotion.enter.transform(ringT);
            // 徽章先出现，外圈稍后才从徽章边缘扩散开
            final ringOpacity = t < 0.2 ? 0.0 : (1 - ringT) * 0.5;
            return Stack(
              alignment: Alignment.center,
              children: [
                Transform.scale(
                  scale: ringScale,
                  child: Opacity(
                    opacity: ringOpacity,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: colors.accent,
                          width: AppSizes.borderStrong,
                        ),
                      ),
                      child: SizedBox.square(dimension: diameter),
                    ),
                  ),
                ),
                Transform.scale(
                  scale: scale,
                  child: Opacity(
                    opacity: appear,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: colors.container,
                        shape: BoxShape.circle,
                      ),
                      child: SizedBox.square(
                        dimension: diameter,
                        child: Icon(
                          icon,
                          size: diameter / 2,
                          color: colors.onContainer,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
