import 'package:material_ui/material_ui.dart';

import '../app_tone.dart';
import '../tokens.dart';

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
