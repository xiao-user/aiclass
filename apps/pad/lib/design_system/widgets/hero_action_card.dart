import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';

import '../app_colors.dart';
import '../tokens.dart';

/// 首页主操作卡：全 App 最大的可点元素。浅色下是品牌蓝实心；
/// 深色下改用柔和的品牌容器色——晚上写作业时，一大块亮蓝会很刺眼。
/// 按压时轻微缩小（主题里的按压动画，[AppMotion.instant]）。
class HeroActionCard extends StatelessWidget {
  const HeroActionCard({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colors;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final background = dark ? scheme.primaryContainer : scheme.primary;
    final foreground = dark ? scheme.onPrimaryContainer : scheme.onPrimary;
    return FTappable(
      onPress: onTap,
      builder: (context, variants, child) {
        final pressed = variants.contains(FTappableVariant.pressed);
        return DecoratedBox(
          decoration: ShapeDecoration(
            color: pressed
                ? context.theme.colors.hover(background)
                : background,
            shape: const RoundedRectangleBorder(borderRadius: AppRadii.panel),
          ),
          child: child,
        );
      },
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: AppSizes.heroActionHeight),
        child: Padding(
          padding: AppInsets.cardRoomy,
          child: Row(
            children: [
              Icon(icon, size: AppIconSizes.xxl, color: foreground),
              const SizedBox(width: AppSpacing.xl),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: context.textStyles.headlineSmall?.copyWith(
                        color: foreground,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      subtitle,
                      style: context.textStyles.bodyLarge?.copyWith(
                        color: foreground,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(AppIcons.arrowForward, color: foreground),
            ],
          ),
        ),
      ),
    );
  }
}
