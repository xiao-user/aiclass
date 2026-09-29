import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../app_colors.dart';
import '../app_tone.dart';
import '../tokens.dart';

/// 操作结果提示（底部浮起的提示条）：1～2 行文字，可带一个操作（如"撤销"）。
/// 按语气着色并带图标：颜色之外再用图形表达含义。同一时间只显示一条。
void showAppToast(
  BuildContext context,
  String message, {
  AppTone tone = AppTone.neutral,
  IconData? icon,
  String? actionLabel,
  VoidCallback? onAction,
}) {
  showAppToastOn(
    ScaffoldMessenger.of(context),
    message,
    tone: tone,
    icon: icon,
    actionLabel: actionLabel,
    onAction: onAction,
  );
}

/// 用已经取到的 [ScaffoldMessengerState] 弹出提示条。
/// 页面即将跳转、之后 `context` 不再可用时用这个（先取 messenger，再跳转，再提示）。
/// messenger 在 App 顶层，取主题和尺寸都不依赖即将离开的页面。
void showAppToastOn(
  ScaffoldMessengerState messenger,
  String message, {
  AppTone tone = AppTone.neutral,
  IconData? icon,
  String? actionLabel,
  VoidCallback? onAction,
}) {
  final context = messenger.context;
  final colors = context.tone(tone);
  final textStyle = context.textStyles.bodyLarge?.copyWith(
    color: colors.onContainer,
  );
  final screenWidth = MediaQuery.sizeOf(context).width;
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        width: math.min(AppSizes.toastMaxWidth, screenWidth - AppSpacing.xl),
        backgroundColor: colors.container,
        duration: Duration(seconds: actionLabel == null ? 4 : 6),
        shape: RoundedRectangleBorder(
          borderRadius: AppRadii.control,
          side: BorderSide(color: colors.accent.withValues(alpha: 0.4)),
        ),
        content: Row(
          children: [
            Icon(icon ?? tone.icon, size: AppIconSizes.m, color: colors.accent),
            const SizedBox(width: AppSpacing.m),
            Expanded(child: Text(message, style: textStyle)),
          ],
        ),
        action: actionLabel == null
            ? null
            : SnackBarAction(
                label: actionLabel,
                textColor: colors.onContainer,
                onPressed: onAction ?? () {},
              ),
      ),
      snackBarAnimationStyle: context.motionStyle(AppMotion.overlay),
    );
}
