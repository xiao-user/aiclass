import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';

import '../app_colors.dart';
import '../app_tone.dart';
import '../tokens.dart';
import 'app_button.dart';

/// Quiet white controls on a colored study header.
class AppStudyHeaderButton extends StatelessWidget {
  const AppStudyHeaderButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.iconOnly = false,
    this.size = AppButtonSize.medium,
  }) : assert(!iconOnly || icon != null);

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool iconOnly;
  final AppButtonSize size;

  @override
  Widget build(BuildContext context) {
    final style = AppButtonStyles.resolve(
      forui: context.theme,
      scheme: context.colors.copyWith(
        primary: HubPalette.onHub,
        primaryContainer: AppStudyColors.headerSurface,
      ),
      colors: context.appColors.copyWith(brandFill: HubPalette.onHub),
      textStyle: context.textStyles.labelLarge!,
      kind: AppButtonKind.tonal,
      tone: AppTone.brand,
      constraints: BoxConstraints(
        minWidth: size.height,
        minHeight: size.height,
      ),
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.m),
      iconSize: AppIconSizes.m,
      shape: AppShapes.pill,
    );
    final button = iconOnly
        ? FButton.icon(
            style: style,
            semanticsLabel: label,
            onPress: onPressed,
            child: Icon(icon),
          )
        : FButton(
            style: style,
            onPress: onPressed,
            mainAxisSize: MainAxisSize.min,
            prefix: icon == null ? null : Icon(icon),
            child: Text(label),
          );
    return AppTouchTarget(
      visualHeight: size.height,
      onTap: onPressed,
      child: iconOnly
          ? FTooltip(tipBuilder: (context, _) => Text(label), child: button)
          : button,
    );
  }
}
