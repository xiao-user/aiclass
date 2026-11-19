import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';

import '../app_colors.dart';
import '../app_tone.dart';
import '../forui/forui_overlays.dart';
import '../tokens.dart';
import 'app_button.dart';

class AppFab extends StatelessWidget {
  const AppFab.extended({
    super.key,
    required this.icon,
    required this.label,
    required this.onPressed,
    this.elevated = true,
    this.size = AppButtonSize.medium,
  }) : tooltip = null,
       _kind = _FabKind.extended,
       _quiet = false;

  const AppFab.quiet({
    super.key,
    required this.icon,
    required this.label,
    required this.onPressed,
    this.elevated = true,
    this.size = AppButtonSize.medium,
  }) : tooltip = null,
       _kind = _FabKind.extended,
       _quiet = true;

  const AppFab.large({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.elevated = false,
    this.size = AppButtonSize.large,
  }) : label = null,
       _kind = _FabKind.large,
       _quiet = false;

  const AppFab.small({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.elevated = true,
    this.size = AppButtonSize.small,
  }) : label = null,
       _kind = _FabKind.small,
       _quiet = false;

  final IconData icon;
  final String? label;
  final String? tooltip;
  final VoidCallback onPressed;
  final _FabKind _kind;
  final bool _quiet;

  final bool elevated;
  final AppButtonSize size;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final style = AppButtonStyles.resolve(
      forui: context.theme,
      scheme: scheme,
      colors: theme.extension<AppColors>()!,
      textStyle: theme.textTheme.titleMedium!,
      kind: _quiet ? AppButtonKind.tonal : AppButtonKind.filled,
      tone: AppTone.brand,
      constraints: switch (_kind) {
        _FabKind.large || _FabKind.small => BoxConstraints.tightFor(
          width: size.height,
          height: size.height,
        ),
        _FabKind.extended => BoxConstraints(
          minWidth: AppSizes.buttonMinWidth,
          minHeight: size.height,
        ),
      },
      padding: EdgeInsets.symmetric(horizontal: size.horizontalPadding),
      iconSize: size.iconSize,
      iconPadding: EdgeInsets.zero,
      shape: _kind == _FabKind.small ? AppShapes.control : AppShapes.card,
      shadows: elevated ? AppForuiOverlays.shadow(scheme) : null,
    );
    if (_kind != _FabKind.extended) {
      return AppTouchTarget(
        visualHeight: size.height,
        onTap: onPressed,
        child: FButton.icon(
          style: style,
          semanticsLabel: tooltip,
          semanticsTooltip: tooltip,
          onPress: onPressed,
          child: Icon(icon),
        ),
      );
    }
    return AppTouchTarget(
      visualHeight: size.height,
      onTap: onPressed,
      child: FButton(
        style: style,
        mainAxisSize: MainAxisSize.min,
        onPress: onPressed,
        prefix: Icon(icon),
        child: Text(label!),
      ),
    );
  }
}

enum _FabKind { extended, large, small }
