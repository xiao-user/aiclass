import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';

import '../app_colors.dart';
import '../tokens.dart';

/// 分段选择的一段。
class AppSegment<T> {
  const AppSegment({required this.value, required this.label});

  final T value;
  final String label;
}

/// 分段选择（几个互斥的选项排成一排）：字号档位、服务模式等。
/// 高度 [AppSizes.buttonMedium]，选中的一段是品牌浅底 + 品牌描边。
class AppSegmented<T> extends StatelessWidget {
  const AppSegmented({
    super.key,
    required this.segments,
    required this.selected,
    required this.onChanged,
  });

  final List<AppSegment<T>> segments;
  final T selected;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colors;
    return DecoratedBox(
      // 描边画在每一段的上面，否则被各段的底色盖住
      position: DecorationPosition.foreground,
      decoration: ShapeDecoration(
        shape: RoundedRectangleBorder(
          borderRadius: AppRadii.control,
          side: BorderSide(color: scheme.outline),
        ),
      ),
      child: ClipRRect(
        borderRadius: AppRadii.control,
        child: IntrinsicHeight(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < segments.length; i++) ...[
                if (i > 0)
                  ColoredBox(
                    color: scheme.outline,
                    child: const SizedBox(width: AppSizes.borderThin),
                  ),
                _Segment(
                  label: segments[i].label,
                  selected: segments[i].value == selected,
                  onTap: () => onChanged(segments[i].value),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _Segment extends StatelessWidget {
  const _Segment({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colors;
    final fill = selected ? scheme.primaryContainer : scheme.surface;
    final foreground = selected ? scheme.onPrimaryContainer : scheme.onSurface;
    return FTappable.static(
      selected: selected,
      selectable: true,
      onPress: onTap,
      builder: (context, variants, _) => AnimatedContainer(
        duration: context.motion(AppMotion.fast),
        curve: AppMotion.standard,
        constraints: const BoxConstraints(minHeight: AppSizes.buttonMedium),
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.l),
        color: variants.contains(FTappableVariant.pressed)
            ? context.theme.colors.hover(fill)
            : fill,
        alignment: Alignment.center,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (selected) ...[
              Icon(AppIcons.check, size: AppIconSizes.s, color: foreground),
              const SizedBox(width: AppSpacing.xs),
            ],
            Text(
              label,
              style: context.textStyles.labelLarge?.copyWith(color: foreground),
            ),
          ],
        ),
      ),
    );
  }
}
