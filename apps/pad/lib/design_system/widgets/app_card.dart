import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';

import '../app_colors.dart';
import '../app_tone.dart';
import '../hub/hub_block_scope.dart';
import '../layout/surface_scope.dart';
import '../tokens.dart';

class AppCard extends StatelessWidget {
  const AppCard({
    super.key,
    required this.child,
    this.onTap,
    this.padding = AppInsets.card,
    this.tone,
    this.subtle = false,
    this.selected = false,
    this.backgroundColor,
  });

  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry padding;
  final AppTone? tone;

  final bool subtle;
  final bool selected;
  final Color? backgroundColor;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colors;
    final level = context.nestedSurface;
    final toneColors = tone == null ? null : context.tone(tone!);
    final onColor = HubBlockScope.coloredOf(context);
    final toneFill = toneColors == null
        ? null
        : subtle
        ? toneColors.subtle
        : toneColors.container;
    final fill =
        backgroundColor ??
        (onColor
            ? selected
                  ? HubPalette.selectedFill
                  : HubPalette.glassFill
            : selected
            ? scheme.primaryContainer
            : toneFill ?? level.fill(context.appColors));

    Widget content = Padding(padding: padding, child: child);
    if (onColor || toneColors != null) {
      final foreground = onColor
          ? context.hubBlockText
          : toneColors!.onContainer;
      content = IconTheme.merge(
        data: IconThemeData(color: foreground),
        child: DefaultTextStyle.merge(
          style: TextStyle(color: foreground),
          child: content,
        ),
      );
    }
    content = AppSurfaceScope(level: level, child: content);

    ShapeDecoration background(Color color) =>
        ShapeDecoration(color: color, shape: AppShapes.card);

    if (onTap == null) {
      return AnimatedContainer(
        duration: context.motion(AppMotion.fast),
        curve: AppMotion.standard,
        decoration: background(fill),
        clipBehavior: Clip.antiAlias,
        child: content,
      );
    }
    return FTappable.static(
      behavior: HitTestBehavior.opaque,
      onPress: onTap,
      builder: (context, variants, child) {
        final pressed = variants.contains(FTappableVariant.pressed);
        return AnimatedContainer(
          duration: context.motion(AppMotion.instant),
          curve: AppMotion.standard,
          decoration: background(
            pressed
                ? onColor
                      ? HubPalette.glassStrong
                      : context.theme.colors.hover(fill)
                : fill,
          ),
          clipBehavior: Clip.antiAlias,
          child: child,
        );
      },
      child: content,
    );
  }
}
