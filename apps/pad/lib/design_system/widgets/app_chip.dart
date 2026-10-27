import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';

import '../app_colors.dart';
import '../hub/hub_block_scope.dart';
import '../layout/content_scaffold.dart';
import '../tokens.dart';

/// 胶囊形的筛选块 / 选项 / 快捷回复。
///
/// - [selected]：选中态，品牌浅底，前面带对勾
/// - [onPressed] 为空：只是展示（例如放在 `AppMenuButton` 里，点击由菜单处理）
/// - [icon]：前面的图标（选中时换成对勾）；[trailing]：后面的内容（例如下拉箭头）
class AppChip extends StatelessWidget {
  const AppChip({
    super.key,
    required this.label,
    this.icon,
    this.trailing,
    this.selected = false,
    this.onPressed,
    this.compact = false,
    this.flat = false,
  });

  final String label;
  final IconData? icon;
  final Widget? trailing;
  final bool selected;
  final VoidCallback? onPressed;
  final bool compact;
  final bool flat;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colors;
    final onColor = HubBlockScope.coloredOf(context);
    final fill = onColor
        ? selected
              ? HubPalette.selectedFill
              : HubPalette.glassFill
        : selected
        ? scheme.primaryContainer
        : scheme.surfaceContainerLowest;
    final foreground = onColor
        ? context.hubBlockText
        : selected
        ? scheme.primary
        : scheme.onSurface;
    final shown = selected ? AppIcons.check : icon;

    Widget chip(Color color) => DecoratedBox(
      decoration: ShapeDecoration(
        color: color,
        shape: StadiumBorder(
          side: onColor || flat || AppSoftSurfaceScope.of(context)
              ? BorderSide.none
              : BorderSide(
                  color: selected ? scheme.primary : scheme.outlineVariant,
                ),
        ),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: AppSizes.chipHeight),
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: compact ? AppSpacing.s : AppSpacing.m,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (shown != null) ...[
                Icon(shown, size: AppIconSizes.s, color: foreground),
                const SizedBox(width: AppSpacing.xs),
              ],
              Flexible(
                child: Text(
                  label,
                  style:
                      (compact
                              ? context.textStyles.labelMedium
                              : context.textStyles.labelLarge)
                          ?.copyWith(color: foreground),
                ),
              ),
              if (trailing != null) ...[
                const SizedBox(width: AppSpacing.xs),
                trailing!,
              ],
            ],
          ),
        ),
      ),
    );

    if (onPressed == null) return chip(fill);
    return AppTouchHeight(
      child: FTappable.static(
        selected: selected,
        selectable: true,
        onPress: onPressed,
        builder: (context, variants, _) => chip(
          variants.contains(FTappableVariant.pressed)
              ? onColor
                    ? HubPalette.glassStrong
                    : context.theme.colors.hover(fill)
              : fill,
        ),
      ),
    );
  }
}

/// 把子元素的触控高度补足到 [AppSizes.minTouchTarget]（视觉不变）。
class AppTouchHeight extends StatelessWidget {
  const AppTouchHeight({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(minHeight: AppSizes.minTouchTarget),
    child: Center(widthFactor: 1, heightFactor: 1, child: child),
  );
}
