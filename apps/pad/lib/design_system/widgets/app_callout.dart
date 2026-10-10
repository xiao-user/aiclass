import 'package:material_ui/material_ui.dart';

import '../app_colors.dart';
import '../app_tone.dart';
import '../tokens.dart';
import 'app_button.dart';

/// 页面内的提示块：提示、反馈、方法总结、变式题等；[AppCallout.banner] 是撑满一行的横幅
/// （离线、网络出错、还在吗）。
///
/// 内容用 [message] 传文字，或用 [child] 传自定义内容（如公式）。
/// 图标默认取语气的图标：颜色之外再用图形表达含义。
class AppCallout extends StatelessWidget {
  const AppCallout({
    super.key,
    this.tone = AppTone.neutral,
    this.icon,
    this.label,
    this.message,
    this.child,
    this.actionLabel,
    this.onAction,
  }) : banner = false,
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
       label = null,
       assert((message != null) != (child != null), 'message 和 child 二选一');

  final AppTone tone;

  /// 为空时用语气的默认图标。
  final IconData? icon;

  /// 内容上方的小标题，例如"提示 L2"。
  final String? label;
  final String? message;
  final Widget? child;
  final String? actionLabel;
  final VoidCallback? onAction;

  /// 横幅：撑满一行、无圆角。
  final bool banner;

  @override
  Widget build(BuildContext context) {
    final colors = context.tone(tone);
    final bodyStyle = banner
        ? context.textStyles.bodyMedium
        : context.textStyles.bodyLarge;
    // 图标放在第一行文字的正中：用文字的行高作为图标所在格子的高度
    final lineHeight = (bodyStyle?.fontSize ?? 16) * (bodyStyle?.height ?? 1.5);

    final content = Row(
      // 没有按钮时，图标贴着第一行文字；带按钮时整行垂直居中
      // （按钮的触控区域有 48 dp 高，贴顶对齐会让文字和按钮错开）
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
              color: colors.onContainer,
            ),
          ),
        ),
        const SizedBox(width: AppSpacing.s),
        Expanded(
          child: Column(
            // 放进有高度限制的父级时，也只占内容的高度
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (label != null) ...[
                Text(
                  label!,
                  style: context.textStyles.labelLarge?.copyWith(
                    color: colors.onContainer,
                  ),
                ),
                const SizedBox(height: AppSpacing.xs),
              ],
              child ??
                  Text(
                    message!,
                    style: bodyStyle?.copyWith(color: colors.onContainer),
                  ),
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
          ? BoxDecoration(color: colors.container)
          : ShapeDecoration(color: colors.container, shape: AppShapes.control),
      child: Padding(
        padding: banner ? AppInsets.banner : AppInsets.callout,
        child: content,
      ),
    );
  }
}
