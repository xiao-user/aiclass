import 'package:flutter/material.dart';

import '../app_colors.dart';
import '../app_tone.dart';
import '../tokens.dart';

/// 统一的卡片容器：圆角、可点击时带水波纹。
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
    return Material(
      color: toneColors?.container ?? scheme.surfaceContainerLowest,
      animationDuration: context.motion(AppMotion.fast),
      shape: RoundedRectangleBorder(borderRadius: AppRadii.card, side: side),
      clipBehavior: Clip.antiAlias,
      child: InkWell(onTap: onTap, child: content),
    );
  }
}
