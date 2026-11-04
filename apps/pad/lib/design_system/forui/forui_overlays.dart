// 令牌直接写出来，即使碰巧和 forui 的默认值一样：令牌变了，主题才会跟着变
// ignore_for_file: avoid_redundant_argument_values
import 'dart:ui' show ImageFilter;

import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';

import '../app_colors.dart';
import '../tokens.dart';
import 'superellipse_input_border.dart';

/// 浮层（弹窗、底部面板、提示条）的 forui 样式：外观来自令牌，动画来自 `AppMotion`。
///
/// 规范见 docs/product/03-design-system.md 第 3.2 节、第 2.6 节。
abstract final class AppForuiOverlays {
  /// 弹窗、面板、菜单的底色：就是"块"这一层（03 第 2.7 节），不描边；
  /// 里面的输入框、卡片取嵌入层（弹窗和面板自己带 `AppSurfaceScope`）。
  static Color surface(ColorScheme scheme) =>
      (scheme.brightness == Brightness.dark ? AppColors.dark : AppColors.light)
          .block;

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
          AppPalette.transparent,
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
        shape: AppShapes.panel,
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
        shape: AppShapes.pill,
      ),
      fillDecoration: ShapeDecoration(
        color: scheme.primary,
        shape: AppShapes.pill,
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

  /// 弹出菜单（筛选、下拉）：底色就是"块"，轻阴影，**不描边**（forui 默认画一圈边框）；
  /// 项之间不画分隔线（`FItemGroup` 默认就没有），聚焦 / 按压时换浅底。
  static FPopoverMenuStyle popoverMenu({
    required ColorScheme scheme,
    required FColors colors,
    required FTypography typography,
    required FStyle style,
  }) {
    final fill = surface(scheme);
    return FPopoverMenuStyle.inherit(
      colors: colors,
      style: style,
      typography: typography,
      hapticFeedback: const FHapticFeedback(),
      touch: true,
    ).copyWith(
      decoration: DecorationDelta.value(
        ShapeDecoration(
          color: fill,
          shape: AppShapes.card,
          shadows: shadow(scheme),
        ),
      ),
      itemGroupStyle: FItemGroupStyleDelta.delta(
        decoration: DecorationDelta.value(
          ShapeDecoration(color: fill, shape: AppShapes.card),
        ),
      ),
    );
  }

  /// 输入框：填充式，**不描边**；聚焦时 2 dp 品牌蓝焦点环（可达性例外）。
  /// 这里的底色只是缺省值：`AppTextField` 按所在层（画布 / 块 / 嵌入，03 第 2.7 节）
  /// 自己取底色再覆盖它，所以输入框永远比周围深（或浅）一档，不需要边框。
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

    SuperellipseInputBorder border([Color? ring]) => SuperellipseInputBorder(
      borderRadius: AppRadii.control,
      borderSide: ring == null
          ? BorderSide.none
          : BorderSide(color: ring, width: AppSizes.borderStrong),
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
                [FTextFieldVariantConstraint.error]: scheme.errorContainer,
              },
            ),
        border:
            FVariants<
              FTextFieldVariantConstraint,
              FTextFieldVariant,
              InputBorder,
              Delta
            >(
              border(),
              variants: {
                [FTextFieldVariantConstraint.focused]: border(scheme.primary),
                [
                  FTextFieldVariantConstraint.error.and(
                    FTextFieldVariantConstraint.focused,
                  ),
                ]: border(
                  scheme.error,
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
        contentPadding: EdgeInsetsGeometryDelta.value(
          EdgeInsets.symmetric(
            horizontal: AppSpacing.l,
            vertical: minHeight < AppSizes.buttonLarge
                ? AppSpacing.s
                : AppSpacing.m,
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
