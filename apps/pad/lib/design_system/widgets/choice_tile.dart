import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';

import '../app_colors.dart';
import '../feedback/app_feedback.dart';
import '../motion/press_depth.dart';
import '../tokens.dart';

/// 大卡片式单选项（年级、教材版本、选一张图片）。比下拉框更适合手指点选。
/// 和选项块一样有分量：底边、按下去会下沉，点一下有一声轻轻的"嗒"。
class ChoiceTile extends StatelessWidget {
  const ChoiceTile({
    super.key,
    required this.title,
    required this.selected,
    required this.onTap,
    this.leading,
    this.subtitle,
  });

  final Widget title;
  final bool selected;
  final VoidCallback? onTap;
  final Widget? leading;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colors;
    final fill = selected
        ? scheme.primaryContainer
        : scheme.surfaceContainerLowest;
    final border = selected ? scheme.primary : scheme.outlineVariant;
    final side = BorderSide(color: border, width: AppSizes.borderStrong);
    return FTappable.static(
      selected: selected,
      selectable: true,
      onPress: onTap == null
          ? null
          : () {
              context.feedback.fire(FeedbackEvent.select);
              onTap!();
            },
      builder: (context, variants, child) {
        final pressed = variants.contains(FTappableVariant.pressed);
        return PressDepth(
          enabled: onTap != null,
          edgeColor: edgeOf(border),
          child: AnimatedContainer(
            duration: context.motion(AppMotion.fast),
            curve: AppMotion.standard,
            decoration: ShapeDecoration(
              color: pressed ? context.theme.colors.hover(fill) : fill,
              shape: RoundedRectangleBorder(
                borderRadius: AppRadii.control,
                side: side,
              ),
            ),
            child: child,
          ),
        );
      },
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: AppSizes.buttonLarge),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.l,
            vertical: AppSpacing.m,
          ),
          child: Row(
            children: [
              if (leading != null) ...[
                leading!,
                const SizedBox(width: AppSpacing.m),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    DefaultTextStyle.merge(
                      style: context.textStyles.titleMedium?.copyWith(
                        color: selected
                            ? scheme.onPrimaryContainer
                            : scheme.onSurface,
                      ),
                      child: title,
                    ),
                    if (subtitle != null)
                      Text(
                        subtitle!,
                        style: context.textStyles.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                  ],
                ),
              ),
              if (selected) Icon(AppIcons.success, color: scheme.primary),
            ],
          ),
        ),
      ),
    );
  }
}
