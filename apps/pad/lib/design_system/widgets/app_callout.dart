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
///
/// [subtle] 为 true 时底色用语气的淡底（Radix 2 阶，03 第 2.1 节「淡底」）：
/// AI 输出里按类型分的块（讲解里的提问 / 提示 / 反馈 / 方法总结，练习提示卡）用它；
/// 类型靠图标和标题说清，不靠浓的底色。横幅和枢纽版没有这个选项。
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

  /// 枢纽页内的冷蓝提示面，内容和行动仍沿用普通提示块的交互。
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

  /// 底色用语气的淡底（更浅一档）。
  final bool subtle;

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
    // 图标放在第一行文字的正中：用文字的行高作为图标所在格子的高度
    final lineHeight =
        (bodyStyle?.fontSize ?? AppFontSizes.bodyLarge) *
        (bodyStyle?.height ?? 1.5);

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
              color: foreground,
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
