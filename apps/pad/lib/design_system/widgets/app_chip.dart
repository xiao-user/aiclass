import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';

import '../app_colors.dart';
import '../hub/hub_block_scope.dart';
import '../layout/surface_scope.dart';
import '../tokens.dart';

class AppChip extends StatelessWidget {
  const AppChip({
    super.key,
    required this.label,
    this.icon,
    this.trailing,
    this.selected = false,
    this.onPressed,
    this.compact = false,
  });

  final String label;
  final IconData? icon;
  final Widget? trailing;
  final bool selected;
  final VoidCallback? onPressed;
  final bool compact;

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
        : context.nestedFill;
    final foreground = onColor
        ? context.hubBlockText
        : selected
        ? scheme.primary
        : scheme.onSurface;
    final shown = selected ? AppIcons.check : icon;

    Widget chip(Color color) => DecoratedBox(
      decoration: ShapeDecoration(color: color, shape: AppShapes.pill),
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

class AppTouchHeight extends StatelessWidget {
  const AppTouchHeight({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(minHeight: AppSizes.minTouchTarget),
    child: Center(widthFactor: 1, heightFactor: 1, child: child),
  );
}
