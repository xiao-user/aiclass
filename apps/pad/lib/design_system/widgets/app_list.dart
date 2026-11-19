import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';

import '../app_colors.dart';
import '../layout/surface_scope.dart';
import '../tokens.dart';

class AppListTile extends StatelessWidget {
  const AppListTile({
    super.key,
    required this.title,
    this.subtitle,
    this.leading,
    this.trailing,
    this.onTap,
    this.selected = false,
    this.flush = false,
  });

  final Widget title;
  final Widget? subtitle;
  final Widget? leading;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool selected;
  final bool flush;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colors;
    final text = context.textStyles;
    final muted = scheme.onSurfaceVariant;

    final row = Row(
      children: [
        if (leading != null) ...[
          IconTheme.merge(
            data: IconThemeData(color: muted, size: AppIconSizes.m),
            child: leading!,
          ),
          const SizedBox(width: AppSpacing.l),
        ],
        Expanded(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              DefaultTextStyle.merge(
                style: text.bodyLarge?.copyWith(color: scheme.onSurface),
                child: title,
              ),
              if (subtitle != null)
                DefaultTextStyle.merge(
                  style: text.bodyMedium?.copyWith(color: muted),
                  child: subtitle!,
                ),
            ],
          ),
        ),
        if (trailing != null) ...[
          const SizedBox(width: AppSpacing.m),
          IconTheme.merge(
            data: IconThemeData(color: muted, size: AppIconSizes.m),
            child: DefaultTextStyle.merge(
              style: text.bodyMedium?.copyWith(color: muted),
              child: trailing!,
            ),
          ),
        ],
      ],
    );

    final content = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: AppSizes.buttonLarge),
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: flush ? 0 : AppSpacing.l,
          vertical: AppSpacing.s,
        ),
        child: row,
      ),
    );

    ShapeDecoration fill(Color? color) =>
        ShapeDecoration(color: color, shape: AppShapes.control);
    final pressedFill = context.theme.colors.hover(
      context.surfaceLevel.fill(context.appColors),
    );

    if (onTap == null) {
      return DecoratedBox(
        decoration: fill(selected ? scheme.primaryContainer : null),
        child: content,
      );
    }
    return FTappable.static(
      selected: selected,
      onPress: onTap,
      builder: (context, variants, child) => DecoratedBox(
        decoration: fill(
          selected
              ? scheme.primaryContainer
              : variants.contains(FTappableVariant.pressed)
              ? pressedFill
              : null,
        ),
        child: child,
      ),
      child: content,
    );
  }
}

class AppSwitchTile extends StatelessWidget {
  const AppSwitchTile({
    super.key,
    required this.value,
    required this.onChanged,
    required this.title,
    this.subtitle,
    this.leading,
    this.flush = false,
  });

  final bool value;
  final ValueChanged<bool>? onChanged;
  final Widget title;
  final Widget? subtitle;

  final Widget? leading;
  final bool flush;

  @override
  Widget build(BuildContext context) {
    return AppListTile(
      flush: flush,
      leading: leading,
      title: title,
      subtitle: subtitle,
      trailing: IgnorePointer(
        child: FSwitch(
          value: value,
          onChange: onChanged,
          enabled: onChanged != null,
        ),
      ),
      onTap: onChanged == null ? null : () => onChanged!(!value),
    );
  }
}

class AppCheckboxTile extends StatelessWidget {
  const AppCheckboxTile({
    super.key,
    required this.value,
    required this.onChanged,
    required this.title,
    this.subtitle,
  });

  final bool value;
  final ValueChanged<bool>? onChanged;
  final Widget title;
  final Widget? subtitle;

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: AppSizes.minTouchTarget),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.s),
        child: FCheckbox(
          value: value,
          onChange: onChanged,
          enabled: onChanged != null,
          label: title,
          description: subtitle,
        ),
      ),
    );
  }
}
