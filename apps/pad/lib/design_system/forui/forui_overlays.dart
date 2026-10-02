// 令牌直接写出来，即使碰巧和 forui 的默认值一样：令牌变了，主题才会跟着变
// ignore_for_file: avoid_redundant_argument_values
import 'dart:ui' show ImageFilter;

import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';

import '../tokens.dart';

/// 浮层（弹窗、底部面板、提示条）的 forui 样式：外观来自令牌，动画来自 `AppMotion`。
///
/// 规范见 docs/product/03-design-system.md 第 3.2 节、第 2.6 节。
abstract final class AppForuiOverlays {
  /// 弹窗、面板、菜单的底色：浅色是白，深色比页面亮一档（越高越亮）。
  static Color surface(ColorScheme scheme) =>
      scheme.brightness == Brightness.dark
      ? scheme.surfaceContainerHigh
      : scheme.surfaceContainerLowest;

  /// 悬浮层的阴影（层级 02 第 2.7 节：不用重阴影，elevation 2～3）。
  static List<BoxShadow> shadow(ColorScheme scheme) => [
    BoxShadow(
      color: scheme.shadow.withValues(alpha: 0.14),
      blurRadius: 12,
      offset: const Offset(0, 4),
    ),
  ];

  /// 遮罩：只压暗，不做模糊（专注：不让背景的光影抢注意力）。
  static ImageFilter scrim(BuildContext context, double animation) =>
      ColorFilter.mode(
        Color.lerp(
          const Color(0x00000000),
          context.theme.colors.barrier,
          animation,
        )!,
        BlendMode.srcOver,
      );

  static FDialogRouteStyle dialogRoute() => const FDialogRouteStyle(
    barrierFilter: scrim,
    motion: FDialogRouteMotion(
      entranceDuration: AppMotion.normal,
      exitDuration: AppMotion.fast,
      barrierCurve: AppMotion.standard,
    ),
  );

  static FDialogStyle dialog({
    required ColorScheme scheme,
    required FColors colors,
    required FTypography typography,
  }) {
    return FDialogStyle(
      decoration: ShapeDecoration(
        color: surface(scheme),
        shape: const RoundedRectangleBorder(borderRadius: AppRadii.panel),
        shadows: shadow(scheme),
      ),
      titleTextStyle: typography.body.xl.copyWith(
        fontWeight: FontWeight.w600,
        color: colors.foreground,
      ),
      bodyTextStyle: typography.body.md.copyWith(color: colors.mutedForeground),
      slidePressHapticFeedback: const FHapticFeedback().selectionClick,
      insetPadding: const EdgeInsets.all(AppSpacing.xl),
      motion: const FDialogMotion(
        expandCurve: AppMotion.enter,
        collapseCurve: AppMotion.exit,
        fadeInCurve: AppMotion.enter,
        fadeOutCurve: AppMotion.exit,
        scaleTween: FImmutableTween(begin: 0.96, end: 1),
      ),
    );
  }

  /// 进度条：8 dp 高的胶囊，值变化时平滑填充（`slow` + `standard`）。
  static FDeterminateProgressStyle determinateProgress({
    required ColorScheme scheme,
  }) {
    return FDeterminateProgressStyle(
      trackDecoration: ShapeDecoration(
        color: scheme.surfaceContainerHigh,
        shape: const RoundedRectangleBorder(borderRadius: AppRadii.pill),
      ),
      fillDecoration: ShapeDecoration(
        color: scheme.primary,
        shape: const RoundedRectangleBorder(borderRadius: AppRadii.pill),
      ),
      constraints: const BoxConstraints.tightFor(
        height: AppSizes.progressBarHeight,
      ),
      motion: const FDeterminateProgressMotion(
        duration: AppMotion.slow,
        curve: AppMotion.standard,
      ),
    );
  }

  /// 分隔线：1 dp 细线，颜色是 `outlineVariant`，自己不带外边距（forui 默认上下 / 左右各留 16）。
  static FDividerStyles dividers({required ColorScheme scheme}) {
    final style = FDividerStyle(
      color: scheme.outlineVariant,
      padding: EdgeInsets.zero,
      width: AppSizes.borderThin,
    );
    return FDividerStyles(
      FVariants<
        FDividerAxisVariantConstraint,
        FDividerAxisVariant,
        FDividerStyle,
        FDividerStyleDelta
      >.all(style),
    );
  }

  /// 输入框：白底 + 和描边按钮同色的 1 dp 细边框，聚焦时 2 dp 品牌蓝。
  /// （曾经是无边框的浅灰填充，放在同样浅灰的底部输入区里完全看不见。）
  static FTextFieldSizeStyles textFields({
    required ColorScheme scheme,
    required TextStyle bodyLarge,
    required FColors colors,
    required FTypography typography,
    required FStyle style,
  }) {
    final inherit = FTextFieldSizeStyles.inherit(
      colors: colors,
      typography: typography,
      style: style,
      touch: true,
    );

    OutlineInputBorder border(
      Color color, [
      double width = AppSizes.borderThin,
    ]) => OutlineInputBorder(
      borderRadius: AppRadii.control,
      borderSide: BorderSide(color: color, width: width),
    );

    FTextFieldStyle tweak(FTextFieldStyle base, double minHeight) {
      final body = bodyLarge;
      return base.copyWith(
        color:
            FVariants<
              FTextFieldVariantConstraint,
              FTextFieldVariant,
              Color?,
              Delta
            >(
              scheme.surfaceContainerLowest,
              variants: {
                [FTextFieldVariantConstraint.disabled]: colors.disable(
                  scheme.surfaceContainerLowest,
                ),
              },
            ),
        border:
            FVariants<
              FTextFieldVariantConstraint,
              FTextFieldVariant,
              InputBorder,
              Delta
            >(
              border(scheme.outline),
              variants: {
                [FTextFieldVariantConstraint.focused]: border(
                  scheme.primary,
                  AppSizes.borderStrong,
                ),
                [FTextFieldVariantConstraint.disabled]: border(
                  colors.disable(scheme.outline),
                ),
                [FTextFieldVariantConstraint.error]: border(scheme.error),
                [
                  FTextFieldVariantConstraint.error.and(
                    FTextFieldVariantConstraint.focused,
                  ),
                ]: border(
                  scheme.error,
                  AppSizes.borderStrong,
                ),
              },
            ),
        contentTextStyle:
            FVariants<
              FTextFieldVariantConstraint,
              FTextFieldVariant,
              TextStyle,
              TextStyleDelta
            >.from(
              body.copyWith(color: scheme.onSurface),
              variants: {
                [FTextFieldVariantConstraint.disabled]: TextStyleDelta.delta(
                  color: colors.disable(scheme.onSurface),
                ),
              },
            ),
        hintTextStyle:
            FVariants<
              FTextFieldVariantConstraint,
              FTextFieldVariant,
              TextStyle,
              TextStyleDelta
            >.from(
              body.copyWith(color: scheme.onSurfaceVariant),
              variants: {
                [FTextFieldVariantConstraint.disabled]: TextStyleDelta.delta(
                  color: colors.disable(scheme.onSurfaceVariant),
                ),
              },
            ),
        cursorColor: scheme.primary,
        constraints: BoxConstraints(minHeight: minHeight),
        contentPadding: const EdgeInsetsGeometryDelta.value(
          EdgeInsets.symmetric(
            horizontal: AppSpacing.l,
            vertical: AppSpacing.m,
          ),
        ),
      );
    }

    return FTextFieldSizeStyles(
      FVariants<
        FTextFieldSizeVariantConstraint,
        FTextFieldSizeVariant,
        FTextFieldStyle,
        FTextFieldStyleDelta
      >(
        tweak(inherit.lg, AppSizes.buttonLarge),
        variants: {
          [FTextFieldSizeVariantConstraint.sm]: tweak(
            inherit.sm,
            AppSizes.buttonSmall,
          ),
          [FTextFieldSizeVariantConstraint.md]: tweak(
            inherit.md,
            AppSizes.buttonMedium,
          ),
          [FTextFieldSizeVariantConstraint.lg]: tweak(
            inherit.lg,
            AppSizes.buttonLarge,
          ),
        },
      ),
    );
  }

  static FModalSheetStyle modalSheet() => const FModalSheetStyle(
    barrierFilter: scrim,
    motion: FModalSheetMotion(
      barrierCurve: AppMotion.standard,
      expandDuration: AppMotion.normal,
      collapseDuration: AppMotion.fast,
      curve: AppMotion.enter,
    ),
  );

  /// 提示条：同一时间只显示一条，浮在底部中间。外观由 `showAppToast` 自己画（按语气着色）。
  static FToasterStyle toaster({
    required FColors colors,
    required FTypography typography,
    required FStyle style,
  }) {
    // 提示条的宽度上限用我们的令牌（forui 默认 400）
    final toast =
        FToastStyle.inherit(
          colors: colors,
          typography: typography,
          style: style,
          touch: true,
        ).copyWith(
          constraints: const BoxConstraints(
            maxWidth: AppSizes.toastMaxWidth,
            maxHeight: 250,
          ),
        );
    return FToasterStyle(
      toastStyles: FToastStyles(
        FVariants<
          FToastVariantConstraint,
          FToastVariant,
          FToastStyle,
          FToastStyleDelta
        >.all(toast),
      ),
      max: 1,
      toastAlignment: FToastAlignment.bottomCenter,
      padding: const EdgeInsets.all(AppSpacing.l),
      expandBehavior: FToasterExpandBehavior.disabled,
      motion: const FToasterMotion(
        expandDuration: AppMotion.normal,
        collapseDuration: AppMotion.fast,
        expandCurve: AppMotion.enter,
        collapseCurve: AppMotion.exit,
      ),
    );
  }
}
