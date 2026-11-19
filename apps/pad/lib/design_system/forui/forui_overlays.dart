// ignore_for_file: avoid_redundant_argument_values
import 'dart:ui' show ImageFilter;

import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';

import '../app_colors.dart';
import '../tokens.dart';
import 'superellipse_input_border.dart';

abstract final class AppForuiOverlays {
  static Color surface(ColorScheme scheme) =>
      (scheme.brightness == Brightness.dark ? AppColors.dark : AppColors.light)
          .block;

  static List<BoxShadow> shadow(ColorScheme scheme) => [
    BoxShadow(
      color: scheme.shadow.withValues(alpha: 0.14),
      blurRadius: 12,
      offset: const Offset(0, 4),
    ),
  ];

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
      decoration: const BoxDecoration(),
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

  static FToasterStyle toaster({
    required FColors colors,
    required FTypography typography,
    required FStyle style,
  }) {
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
