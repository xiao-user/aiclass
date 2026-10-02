import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';

import '../app_colors.dart';
import '../app_tone.dart';
import '../tokens.dart';

/// 统一的卡片容器：圆角、可点击时有按下反馈。
///
/// - 默认（[tone] 为空）：白底 + 细边框
/// - 传了 [tone]：该语气的浅底，无边框；卡片里的文字和图标默认取该语气的深色
/// - [selected]：选中态，边框加粗为品牌蓝
class AppCard extends StatelessWidget {
  const AppCard({
    super.key,
    required this.child,
    this.onTap,
    this.padding = AppInsets.card,
    this.tone,
    this.selected = false,
  });

  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry padding;
  final AppTone? tone;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colors;
    final toneColors = tone == null ? null : context.tone(tone!);
    final BorderSide side;
    if (selected) {
      side = BorderSide(color: scheme.primary, width: AppSizes.borderStrong);
    } else if (toneColors != null) {
      side = BorderSide.none;
    } else {
      side = BorderSide(color: scheme.outlineVariant);
    }
    final fill = toneColors?.container ?? scheme.surfaceContainerLowest;

    Widget content = Padding(padding: padding, child: child);
    if (toneColors != null) {
      content = IconTheme.merge(
        data: IconThemeData(color: toneColors.onContainer),
        child: DefaultTextStyle.merge(
          style: TextStyle(color: toneColors.onContainer),
          child: content,
        ),
      );
    }

    // 底色在内容下面，描边画在内容上面，内容按圆角裁切：
    // 里面有满铺的东西（草稿纸、图片、按下的行）时，圆角和边框才不会被盖住
    ShapeDecoration background(Color color) => ShapeDecoration(
      color: color,
      shape: const RoundedRectangleBorder(borderRadius: AppRadii.card),
    );
    final border = ShapeDecoration(
      shape: RoundedRectangleBorder(borderRadius: AppRadii.card, side: side),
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
      onPress: onTap,
      builder: (context, variants, child) {
        final pressed = variants.contains(FTappableVariant.pressed);
        return AnimatedContainer(
          duration: context.motion(AppMotion.instant),
          curve: AppMotion.standard,
          decoration: background(
            pressed ? context.theme.colors.hover(fill) : fill,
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
