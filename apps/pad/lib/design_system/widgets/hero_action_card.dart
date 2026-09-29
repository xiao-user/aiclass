import 'package:flutter/material.dart';

import '../app_colors.dart';
import '../tokens.dart';

/// 首页主操作卡：全 App 最大的可点元素，品牌蓝实心。按压时轻微缩小（[AppMotion.instant]）。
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
    return Listener(
      onPointerDown: (_) => _setPressed(true),
      onPointerUp: (_) => _setPressed(false),
      onPointerCancel: (_) => _setPressed(false),
      child: AnimatedScale(
        scale: _pressed ? 0.98 : 1,
        duration: context.motion(AppMotion.instant),
        curve: AppMotion.standard,
        child: Material(
          color: scheme.primary,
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
                      color: scheme.onPrimary,
                    ),
                    const SizedBox(width: AppSpacing.xl),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            widget.title,
                            style: context.textStyles.headlineSmall?.copyWith(
                              color: scheme.onPrimary,
                            ),
                          ),
                          const SizedBox(height: AppSpacing.xs),
                          Text(
                            widget.subtitle,
                            style: context.textStyles.bodyLarge?.copyWith(
                              color: scheme.onPrimary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Icon(Icons.arrow_forward_rounded, color: scheme.onPrimary),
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
