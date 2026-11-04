import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';

import '../app_colors.dart';
import '../layout/surface_scope.dart';
import '../tokens.dart';

/// 分段选择的一段。
class AppSegment<T> {
  const AppSegment({required this.value, required this.label});

  final T value;
  final String label;
}

/// 分段选择（几个互斥的选项排成一排）：字号档位、服务模式等。
/// 高度 [AppSizes.buttonMedium]。整条是一个"轨道"，底色取所在层的下一层（03 第 2.7 节），
/// 没有外框，也没有段间竖线；选中的一段是品牌浅底并带对勾。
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

  /// 弹性系数里给内边距和对勾留的"字数"。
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
                // 窄窗口、字号放大时每一段可以收窄（文字省略），不把整条撑出屏幕
                Flexible(
                  // 按文字多少分配：放得下时各段是自然宽度，放不下时文字多的段多分一点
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
