import 'package:flutter/material.dart';

import '../app_tone.dart';
import '../tokens.dart';
import 'app_button.dart';

/// 弹窗的视觉：标题、可选图标、说明、内容、按钮行。
///
/// 路由弹窗用 [AppDialog]（经 [showAppDialog] 弹出）；不是路由的浮层
/// （如护眼提醒盖在整个 App 上）直接用这个，外观完全一致。
///
/// 进入时轻微放大（96% → 100%），[AppMotion.normal] + [AppMotion.enter]；
/// 淡入淡出由外层路由或浮层负责。
class AppDialogPanel extends StatelessWidget {
  const AppDialogPanel({
    super.key,
    required this.title,
    this.message,
    this.content,
    this.icon,
    this.tone = AppTone.brand,
    this.actions = const [],
    this.maxWidth = AppSizes.dialogNarrow,
  });

  final String title;

  /// 说明文字。需要更复杂的内容时用 [content]。
  final String? message;
  final Widget? content;

  /// 弹窗顶部的语气图标（居中，标题也随之居中）。
  final IconData? icon;
  final AppTone tone;

  /// 从左到右排列，最后一个是最重要的动作。
  final List<Widget> actions;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final toneColors = context.tone(tone);
    final centered = icon != null;

    final body = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: centered
          ? CrossAxisAlignment.center
          : CrossAxisAlignment.start,
      children: [
        if (icon != null) ...[
          DecoratedBox(
            decoration: BoxDecoration(
              color: toneColors.container,
              shape: BoxShape.circle,
            ),
            child: SizedBox.square(
              dimension: AppIconSizes.xxl,
              child: Icon(
                icon,
                size: AppIconSizes.l,
                color: toneColors.onContainer,
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.l),
        ],
        Text(
          title,
          style: theme.textTheme.titleLarge,
          textAlign: centered ? TextAlign.center : TextAlign.start,
        ),
        if (message != null) ...[
          const SizedBox(height: AppSpacing.m),
          Text(
            message!,
            style: theme.textTheme.bodyLarge?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
            textAlign: centered ? TextAlign.center : TextAlign.start,
          ),
        ],
        if (content != null) ...[
          const SizedBox(height: AppSpacing.l),
          Flexible(child: content!),
        ],
        if (actions.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.xl),
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: Wrap(
              alignment: WrapAlignment.end,
              spacing: AppSpacing.m,
              runSpacing: AppSpacing.s,
              children: actions,
            ),
          ),
        ],
      ],
    );

    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0.96, end: 1),
      duration: context.motion(AppMotion.normal),
      curve: AppMotion.enter,
      builder: (context, scale, child) =>
          Transform.scale(scale: scale, child: child),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: Material(
          color: theme.dialogTheme.backgroundColor,
          elevation: theme.dialogTheme.elevation ?? 3,
          shadowColor: theme.shadowColor,
          surfaceTintColor: Colors.transparent,
          shape: const RoundedRectangleBorder(borderRadius: AppRadii.panel),
          clipBehavior: Clip.antiAlias,
          child: Padding(padding: AppInsets.dialog, child: body),
        ),
      ),
    );
  }
}

/// 路由弹窗。用 [showAppDialog] 弹出，不要直接 `showDialog`。
class AppDialog extends StatelessWidget {
  const AppDialog({
    super.key,
    required this.title,
    this.message,
    this.content,
    this.icon,
    this.tone = AppTone.brand,
    this.actions = const [],
    this.maxWidth = AppSizes.dialogNarrow,
  });

  final String title;
  final String? message;
  final Widget? content;
  final IconData? icon;
  final AppTone tone;
  final List<Widget> actions;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      shadowColor: Colors.transparent,
      elevation: 0,
      child: AppDialogPanel(
        title: title,
        message: message,
        content: content,
        icon: icon,
        tone: tone,
        actions: actions,
        maxWidth: maxWidth,
      ),
    );
  }
}

/// 弹出弹窗：统一的遮罩（来自主题）、进入 / 退出动画，并尊重"减少动态效果"。
Future<T?> showAppDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool barrierDismissible = true,
}) {
  return showDialog<T>(
    context: context,
    barrierDismissible: barrierDismissible,
    animationStyle: context.motionStyle(AppMotion.overlay),
    builder: builder,
  );
}

/// 确认 / 取消一件事。点遮罩或取消都返回 false。
///
/// [destructive] 用于不可恢复的操作：确认按钮是红色实心，取消是文字按钮。
/// 需要自己安排按钮（例如"继续 / 结束"这种没有明确取消含义的选择）时，
/// 改用 [showAppDialog] + [AppDialog]。
Future<bool> showAppConfirm({
  required BuildContext context,
  required String title,
  required String confirmLabel,
  required String cancelLabel,
  String? message,
  bool destructive = false,
  IconData? icon,
}) async {
  final result = await showAppDialog<bool>(
    context: context,
    builder: (context) => AppDialog(
      title: title,
      message: message,
      icon: icon,
      tone: destructive ? AppTone.danger : AppTone.brand,
      actions: [
        AppButton.text(
          label: cancelLabel,
          onPressed: () => Navigator.pop(context, false),
        ),
        if (destructive)
          AppButton.danger(
            label: confirmLabel,
            size: AppButtonSize.medium,
            onPressed: () => Navigator.pop(context, true),
          )
        else
          AppButton.primary(
            label: confirmLabel,
            size: AppButtonSize.medium,
            onPressed: () => Navigator.pop(context, true),
          ),
      ],
    ),
  );
  return result ?? false;
}

/// 底部面板（草稿纸等）。外观来自主题：顶部大圆角、统一遮罩。
Future<T?> showAppSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool isScrollControlled = false,
  bool enableDrag = true,
  bool showDragHandle = false,
}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: isScrollControlled,
    enableDrag: enableDrag,
    showDragHandle: showDragHandle,
    sheetAnimationStyle: context.motionStyle(AppMotion.overlay),
    builder: builder,
  );
}
