import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';

import '../app_colors.dart';
import '../feedback/app_feedback.dart';
import '../tokens.dart';

/// 主导航的一项。
class AppNavDestination {
  const AppNavDestination({
    required this.icon,
    required this.selectedIcon,
    required this.label,
    this.badgeCount = 0,
  });

  final IconData icon;
  final IconData selectedIcon;
  final String label;

  /// 大于 0 时图标右上角显示数字角标（品牌蓝，不用红色：红点会把"有 2 道要复习"变成催促）。
  final int badgeCount;
}

/// 图标右上角的数字角标。
class AppCountBadge extends StatelessWidget {
  const AppCountBadge({super.key, required this.count, required this.child});

  final int count;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (count <= 0) return child;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        child,
        PositionedDirectional(
          top: -AppSpacing.s,
          end: -AppSpacing.m,
          child: FBadge(
            style: const FBadgeStyleDelta.delta(
              padding: EdgeInsetsGeometryDelta.value(
                EdgeInsets.symmetric(horizontal: AppSpacing.s, vertical: 2),
              ),
            ),
            child: Text('$count'),
          ),
        ),
      ],
    );
  }
}

/// 一个导航项：图标放在指示器（选中时的浅底胶囊）里，下面或旁边是文字。
class _NavItem extends StatelessWidget {
  const _NavItem({
    required this.destination,
    required this.selected,
    required this.onTap,
    required this.horizontal,
    required this.indicatorWidth,
  });

  final AppNavDestination destination;
  final bool selected;
  final VoidCallback onTap;

  /// true：图标和文字横排在指示器里（展开的侧边栏）；false：图标在指示器里，文字在下面。
  final bool horizontal;
  final double indicatorWidth;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colors;
    final foreground = selected
        ? scheme.onPrimaryContainer
        : scheme.onSurfaceVariant;
    final icon = AppCountBadge(
      count: destination.badgeCount,
      child: Icon(
        selected ? destination.selectedIcon : destination.icon,
        color: foreground,
      ),
    );
    final label = Text(
      destination.label,
      textAlign: TextAlign.center,
      style: context.textStyles.labelLarge?.copyWith(
        color: selected ? scheme.onSurface : scheme.onSurfaceVariant,
      ),
    );

    return FTappable.static(
      selected: selected,
      selectable: true,
      semanticsLabel: destination.label,
      onPress: onTap,
      builder: (context, variants, _) {
        final pressed = variants.contains(FTappableVariant.pressed);
        Color indicator = selected
            ? scheme.primaryContainer
            : Colors.transparent;
        if (pressed) {
          indicator = selected
              ? context.theme.colors.hover(scheme.primaryContainer)
              : scheme.surfaceContainerHigh;
        }
        final pill = AnimatedContainer(
          duration: context.motion(AppMotion.fast),
          curve: AppMotion.standard,
          width: indicatorWidth,
          height: horizontal ? AppSizes.buttonLarge : AppSizes.buttonSmall,
          decoration: ShapeDecoration(
            color: indicator,
            shape: const StadiumBorder(),
          ),
          padding: horizontal
              ? const EdgeInsets.symmetric(horizontal: AppSpacing.l)
              : null,
          alignment: horizontal
              ? AlignmentDirectional.centerStart
              : Alignment.center,
          child: horizontal
              ? Row(
                  children: [
                    icon,
                    const SizedBox(width: AppSpacing.m),
                    Expanded(
                      child: Text(
                        destination.label,
                        style: context.textStyles.labelLarge?.copyWith(
                          color: selected
                              ? scheme.onSurface
                              : scheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                )
              : icon,
        );
        if (horizontal) return pill;
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            pill,
            const SizedBox(height: AppSpacing.xs),
            label,
          ],
        );
      },
    );
  }
}

/// 宽窗（medium 及以上）的左侧导航栏。[extended] 时图标旁边带文字，否则文字在图标下面。
class AppNavRail extends StatelessWidget {
  const AppNavRail({
    super.key,
    required this.destinations,
    required this.selectedIndex,
    required this.onSelected,
    this.leading,
    this.extended = false,
  });

  /// 展开形态的宽度。
  static const double extendedWidth = 256;

  final List<AppNavDestination> destinations;
  final int selectedIndex;
  final ValueChanged<int> onSelected;

  /// 顶部的大按钮（拍题）。
  final Widget? leading;
  final bool extended;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colors;
    final width = extended ? extendedWidth : AppSizes.railWidth;
    return ColoredBox(
      color: scheme.surfaceContainerLow,
      child: SizedBox(
        width: width,
        // 底色铺满整个高度（侧边栏放在 Row 里，约束是松的，不写高度它就只有内容那么高）
        height: double.infinity,
        child: SafeArea(
          right: false,
          child: SingleChildScrollView(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.m),
              child: Column(
                children: [
                  if (leading != null)
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        vertical: AppSpacing.l,
                      ),
                      child: leading,
                    ),
                  for (var i = 0; i < destinations.length; i++)
                    Padding(
                      padding: const EdgeInsets.only(bottom: AppSpacing.m),
                      child: _NavItem(
                        destination: destinations[i],
                        selected: i == selectedIndex,
                        onTap: () {
                          context.feedback.fire(FeedbackEvent.tab);
                          onSelected(i);
                        },
                        horizontal: extended,
                        indicatorWidth: extended
                            ? width - 2 * AppSpacing.m
                            : AppSizes.buttonLarge + AppSpacing.m,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 窄窗（compact）的底部导航栏。
class AppNavBar extends StatelessWidget {
  const AppNavBar({
    super.key,
    required this.destinations,
    required this.selectedIndex,
    required this.onSelected,
  });

  final List<AppNavDestination> destinations;
  final int selectedIndex;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colors;
    return ColoredBox(
      color: scheme.surfaceContainerLow,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.s,
            vertical: AppSpacing.s,
          ),
          child: Row(
            children: [
              for (var i = 0; i < destinations.length; i++)
                Expanded(
                  child: _NavItem(
                    destination: destinations[i],
                    selected: i == selectedIndex,
                    onTap: () {
                      context.feedback.fire(FeedbackEvent.tab);
                      onSelected(i);
                    },
                    horizontal: false,
                    indicatorWidth: AppSizes.buttonLarge + AppSpacing.m,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
