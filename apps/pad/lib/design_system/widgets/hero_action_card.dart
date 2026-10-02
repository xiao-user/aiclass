import 'package:flutter/material.dart';

import '../app_colors.dart';
import '../tokens.dart';

/// 首页主操作卡：全 App 最大的可点元素。浅色下是品牌蓝实心；
/// 深色下改用柔和的品牌容器色——晚上写作业时，一大块亮蓝会很刺眼。
/// 按压时轻微缩小（[AppMotion.instant]）。
class HeroActionCard extends StatefulWidget {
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
  State<HeroActionCard> createState() => _HeroActionCardState();
}

class _HeroActionCardState extends State<HeroActionCard> {
  bool _pressed = false;

  void _setPressed(bool value) {
    if (_pressed != value) setState(() => _pressed = value);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = context.colors;
    final dark = context.theme.brightness == Brightness.dark;
    final background = dark ? scheme.primaryContainer : scheme.primary;
    final foreground = dark ? scheme.onPrimaryContainer : scheme.onPrimary;
    return Listener(
      onPointerDown: (_) => _setPressed(true),
      onPointerUp: (_) => _setPressed(false),
      onPointerCancel: (_) => _setPressed(false),
      child: AnimatedScale(
        scale: _pressed ? 0.98 : 1,
        duration: context.motion(AppMotion.instant),
        curve: AppMotion.standard,
        child: Material(
          color: background,
          shape: const RoundedRectangleBorder(borderRadius: AppRadii.panel),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: widget.onTap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                minHeight: AppSizes.heroActionHeight,
              ),
              child: Padding(
                padding: AppInsets.cardRoomy,
                child: Row(
                  children: [
                    Icon(
                      widget.icon,
                      size: AppIconSizes.xxl,
                      color: foreground,
                    ),
                    const SizedBox(width: AppSpacing.xl),
                    Expanded(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            widget.title,
                            style: context.textStyles.headlineSmall?.copyWith(
                              color: foreground,
                            ),
                          ),
                          const SizedBox(height: AppSpacing.xs),
                          Text(
                            widget.subtitle,
                            style: context.textStyles.bodyLarge?.copyWith(
                              color: foreground,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Icon(Icons.arrow_forward_rounded, color: foreground),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
