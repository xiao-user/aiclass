import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';

import '../app_colors.dart';
import '../forui/forui_overlays.dart';
import '../motion/spring.dart';
import '../tokens.dart';
import 'app_button.dart';

class AppToolTray extends StatelessWidget {
  const AppToolTray({
    super.key,
    this.leading,
    required this.tools,
    this.trailing,
    this.actions,
    this.pinActions = true,
  });

  final Widget? leading;
  final List<AppTrayTool> tools;
  final Widget? trailing;

  final Widget? actions;
  final bool pinActions;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colors;
    const shape = AppShapes.pill;
    Widget scrollable({bool includeActions = false}) => SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.l),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (leading != null) ...[
            leading!,
            const SizedBox(width: AppSpacing.l),
          ],
          ...tools,
          if (trailing != null) ...[
            const SizedBox(width: AppSpacing.l),
            trailing!,
          ],
          if (includeActions && actions != null) ...[
            const SizedBox(width: AppSpacing.s),
            actions!,
          ],
        ],
      ),
    );
    return DecoratedBox(
      decoration: ShapeDecoration(
        color: AppForuiOverlays.surface(scheme),
        shape: shape,
        shadows: AppForuiOverlays.shadow(scheme),
      ),
      child: ClipPath(
        clipper: const ShapeBorderClipper(shape: shape),
        child: SizedBox(
          height: AppSizes.toolTrayHeight,
          child: actions == null || !pinActions
              ? scrollable(includeActions: true)
              : Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(child: scrollable()),
                    Padding(
                      padding: const EdgeInsets.only(right: AppSpacing.l),
                      child: actions!,
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}

class AppTrayTool extends StatelessWidget {
  const AppTrayTool({
    super.key,
    required this.image,
    required this.imageSize,
    required this.label,
    required this.selected,
    required this.onPressed,
  });

  final ImageProvider image;

  final Size imageSize;

  final String label;
  final bool selected;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final peek =
        AppSizes.toolTrayPeek + (selected ? AppSizes.toolTrayRaise : 0);
    return FTappable.static(
      semanticsLabel: label,
      selected: selected,
      selectable: true,
      behavior: HitTestBehavior.opaque,
      onPress: onPressed,
      child: SizedBox(
        width: AppSizes.toolTrayToolWidth,
        height: AppSizes.toolTrayHeight,
        child: Stack(
          children: [
            AnimatedPositioned(
              duration: context.springDuration(AppSprings.snappy),
              curve: AppSprings.snappy.curve,
              left: (AppSizes.toolTrayToolWidth - imageSize.width) / 2,
              top: AppSizes.toolTrayHeight - peek,
              width: imageSize.width,
              height: imageSize.height,
              child: Image(
                image: image,
                fit: BoxFit.fill,
                excludeFromSemantics: true,
                gaplessPlayback: true,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class AppTrayButton extends StatelessWidget {
  const AppTrayButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.loading = false,
    this.size = AppButtonSize.medium,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;
  final bool loading;
  final AppButtonSize size;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colors;
    final enabled = onPressed != null && !loading;
    return FTappable.static(
      semanticsLabel: tooltip,
      behavior: HitTestBehavior.opaque,
      onPress: enabled ? onPressed : null,
      builder: (context, variants, _) {
        final pressed = variants.contains(FTappableVariant.pressed);
        return SizedBox.square(
          dimension: size.height < AppSizes.minTouchTarget
              ? AppSizes.minTouchTarget
              : size.height,
          child: Center(
            child: DecoratedBox(
              decoration: ShapeDecoration(
                shape: const CircleBorder(),
                color: scheme.onSurface.withValues(
                  alpha: !enabled
                      ? 0.05
                      : pressed
                      ? 0.16
                      : 0.1,
                ),
              ),
              child: SizedBox.square(
                dimension: size.height,
                child: loading
                    ? Center(
                        child: SizedBox.square(
                          dimension: AppIconSizes.s,
                          child: CircularProgressIndicator(
                            color: scheme.onSurfaceVariant,
                            strokeWidth: AppSizes.borderStrong,
                          ),
                        ),
                      )
                    : Icon(
                        icon,
                        size: AppIconSizes.s,
                        color: enabled
                            ? scheme.onSurfaceVariant
                            : AppButtonStyles.disabledForeground(scheme),
                      ),
              ),
            ),
          ),
        );
      },
    );
  }
}
