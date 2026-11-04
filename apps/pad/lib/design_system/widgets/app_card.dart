import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';

import '../app_colors.dart';
import '../app_tone.dart';
import '../hub/hub_block_scope.dart';
import '../layout/surface_scope.dart';
import '../tokens.dart';

/// 统一的卡片容器：就是一个"块"（03 第 2.7 节）。圆角、可点击时有按下反馈，**不描边**。
///
/// - 默认（[tone] 为空）：取所在层的下一层底色——放在画布上是块层，放在块里是嵌入层；
///   卡片与卡片之间靠间距分开，不靠线
/// - 传了 [tone]：该语气的浅底；卡片里的文字和图标默认取该语气的深色。
///   [subtle] 为 true 时用更淡的一档（Radix 2 阶，03 第 2.1 节「淡底」）：AI 输出里按类型分的块用它
/// - [selected]：品牌浅底（不描边）
/// - [backgroundColor] 可指定主题语义底色
///
/// 卡片里的东西（输入框、筛选块、列表组）按卡片这一层再往下取底色，页面不用管。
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

  /// 配合 [tone]：用语气的淡底（更浅一档）；没有 [tone] 时不起作用。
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

    // 内容按圆角裁切：里面有满铺的东西（草稿纸、图片、按下的行）时，圆角也不会被盖住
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
