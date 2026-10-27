import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';

import '../app_colors.dart';
import '../app_tone.dart';
import '../hub/hub_block_scope.dart';
import '../layout/content_scaffold.dart';
import '../tokens.dart';

/// 统一的卡片容器：圆角、可点击时有按下反馈。
///
/// - 默认（[tone] 为空）：白底 + 细边框
/// - 传了 [tone]：该语气的浅底，无边框；卡片里的文字和图标默认取该语气的深色
/// - [selected]：默认品牌描边；[flat] 时改用品牌浅底
/// - [flat]：无描边表面；[backgroundColor] 可指定主题语义底色
class AppCard extends StatelessWidget {
  const AppCard({
    super.key,
    required this.child,
    this.onTap,
    this.padding = AppInsets.card,
    this.tone,
    this.selected = false,
    this.flat = false,
    this.backgroundColor,
  });

  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry padding;
  final AppTone? tone;
  final bool selected;
  final bool flat;
  final Color? backgroundColor;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colors;
    final flatSurface = flat || AppSoftSurfaceScope.of(context);
    final toneColors = tone == null ? null : context.tone(tone!);
    final onColor = HubBlockScope.coloredOf(context);
    final BorderSide side;
    if (onColor || flatSurface) {
      side = BorderSide.none;
    } else if (selected) {
      side = BorderSide(color: scheme.primary, width: AppSizes.borderStrong);
    } else if (toneColors != null) {
      side = BorderSide.none;
    } else {
      side = BorderSide(color: scheme.outlineVariant);
    }
    final fill =
        backgroundColor ??
        (onColor
            ? selected
                  ? HubPalette.selectedFill
                  : HubPalette.glassFill
            : flatSurface && selected
            ? scheme.primaryContainer
            : toneColors?.container ?? scheme.surfaceContainerLowest);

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

    // 底色在内容下面，描边画在内容上面，内容按圆角裁切：
    // 里面有满铺的东西（草稿纸、图片、按下的行）时，圆角和边框才不会被盖住
    ShapeDecoration background(Color color) =>
        ShapeDecoration(color: color, shape: AppShapes.card);
    final border = ShapeDecoration(
      shape: AppShapes.of(AppRadii.card, side: side),
    );

    if (onTap == null) {
      return AnimatedContainer(
        duration: context.motion(AppMotion.fast),
        curve: AppMotion.standard,
        decoration: background(fill),
        foregroundDecoration: border,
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
          foregroundDecoration: border,
          clipBehavior: Clip.antiAlias,
          child: child,
        );
      },
      child: content,
    );
  }
}
