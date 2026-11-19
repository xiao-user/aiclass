import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';

import '../app_colors.dart';
import '../tokens.dart';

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
