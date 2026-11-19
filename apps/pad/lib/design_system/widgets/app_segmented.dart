import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';

import '../app_colors.dart';
import '../layout/surface_scope.dart';
import '../tokens.dart';

class AppSegment<T> {
  const AppSegment({required this.value, required this.label});

  final T value;
  final String label;
}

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

  static const _flexPadding = 4;

  @override
  Widget build(BuildContext context) {
    final track = context.nestedFill;
    return DecoratedBox(
      decoration: ShapeDecoration(color: track, shape: AppShapes.control),
      child: ClipRSuperellipse(
        borderRadius: AppRadii.control,
        child: IntrinsicHeight(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < segments.length; i++)
                Flexible(
                  flex: segments[i].label.length + _flexPadding,
                  child: _Segment(
                    label: segments[i].label,
                    selected: segments[i].value == selected,
                    track: track,
                    onTap: () => onChanged(segments[i].value),
                  ),
                ),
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
    required this.track,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final Color track;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colors;
    final fill = selected ? scheme.primaryContainer : track;
    final foreground = selected ? scheme.primary : scheme.onSurface;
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
        child: Center(
          widthFactor: 1,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (selected) ...[
                Icon(AppIcons.check, size: AppIconSizes.s, color: foreground),
                const SizedBox(width: AppSpacing.xs),
              ],
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.textStyles.labelLarge?.copyWith(
                    color: foreground,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
