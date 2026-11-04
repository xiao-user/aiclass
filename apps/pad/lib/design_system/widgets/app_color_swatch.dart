import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';

import '../app_colors.dart';
import '../tokens.dart';

/// 圆形色块选择（草稿纸的笔色）。选中的色块变大，外面多一圈品牌蓝描边。
/// 触控区域 [AppSizes.minTouchTarget] 见方，[label] 给读屏用（颜色之外也要有文字）。
class AppColorSwatch extends StatelessWidget {
  const AppColorSwatch({
    super.key,
    required this.color,
    required this.selected,
    required this.onTap,
    required this.label,
  });

  final Color color;
  final bool selected;
  final VoidCallback onTap;
  final String label;

  @override
  Widget build(BuildContext context) {
    final size = selected ? AppIconSizes.m : AppIconSizes.s;
    return FTappable.static(
      semanticsLabel: label,
      selected: selected,
      onPress: onTap,
      child: SizedBox.square(
        dimension: AppSizes.minTouchTarget,
        child: Center(
          child: AnimatedContainer(
            duration: context.motion(AppMotion.fast),
            curve: AppMotion.standard,
            width: size,
            height: size,
            decoration: BoxDecoration(
              color: color,
              shape: BoxShape.circle,
              border: Border.all(
                color: selected
                    ? context.colors.primary
                    : AppPalette.transparent,
                width: AppSpacing.xs,
                strokeAlign: BorderSide.strokeAlignOutside,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
