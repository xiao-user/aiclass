import 'package:material_ui/material_ui.dart';

import '../app_colors.dart';
import '../app_tone.dart';
import '../tokens.dart';
import 'app_button.dart';

class AppCallout extends StatelessWidget {
  const AppCallout({
    super.key,
    this.tone = AppTone.neutral,
    this.subtle = false,
    this.icon,
    this.label,
    this.message,
    this.child,
    this.actionLabel,
    this.onAction,
  }) : banner = false,
       hub = false,
       assert((message != null) != (child != null), 'message 和 child 二选一');

  const AppCallout.banner({
    super.key,
    this.tone = AppTone.neutral,
    this.icon,
    this.message,
    this.child,
    this.actionLabel,
    this.onAction,
  }) : banner = true,
       hub = false,
       subtle = false,
       label = null,
       assert((message != null) != (child != null), 'message 和 child 二选一');

  const AppCallout.hub({
    super.key,
    this.icon,
    required this.message,
    this.actionLabel,
    this.onAction,
  }) : tone = AppTone.brand,
       banner = false,
       hub = true,
       subtle = false,
       label = null,
       child = null;

  final AppTone tone;

  final bool subtle;

  final IconData? icon;

  final String? label;
  final String? message;
  final Widget? child;
  final String? actionLabel;
  final VoidCallback? onAction;

  final bool banner;
  final bool hub;

  @override
  Widget build(BuildContext context) {
    final colors = context.tone(tone);
    final foreground = hub ? HubPalette.onHub : colors.onContainer;
    final background = hub
        ? HubPalette.blockFill
        : subtle
        ? colors.subtle
        : colors.container;
    final bodyStyle = banner
        ? context.textStyles.bodyMedium
        : context.textStyles.bodyLarge;
    final lineHeight =
        (bodyStyle?.fontSize ?? AppFontSizes.bodyLarge) *
        (bodyStyle?.height ?? 1.5);

    final content = Row(
      crossAxisAlignment: actionLabel == null
          ? CrossAxisAlignment.start
          : CrossAxisAlignment.center,
      children: [
        SizedBox(
          height: lineHeight,
          child: Center(
            child: Icon(
              icon ?? tone.icon,
              size: AppIconSizes.s,
              color: foreground,
            ),
          ),
        ),
        const SizedBox(width: AppSpacing.s),
        Expanded(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (label != null) ...[
                Text(
                  label!,
                  style: context.textStyles.labelLarge?.copyWith(
                    color: foreground,
                  ),
                ),
                const SizedBox(height: AppSpacing.xs),
              ],
              child ??
                  Text(message!, style: bodyStyle?.copyWith(color: foreground)),
            ],
          ),
        ),
        if (actionLabel != null) ...[
          const SizedBox(width: AppSpacing.s),
          AppButton.text(
            label: actionLabel,
            onPressed: onAction,
            tone: tone,
            size: AppButtonSize.small,
          ),
        ],
      ],
    );

    return DecoratedBox(
      decoration: banner
          ? BoxDecoration(color: background)
          : ShapeDecoration(color: background, shape: AppShapes.control),
      child: Padding(
        padding: banner ? AppInsets.banner : AppInsets.callout,
        child: content,
      ),
    );
  }
}
