// 这里把每个令牌都明确写出来，即使和 forui 的默认值碰巧一样：令牌变了，主题才会跟着变
// ignore_for_file: avoid_redundant_argument_values

import 'package:flutter/services.dart';
import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';

import '../app_colors.dart';
import '../tokens.dart';
import '../window_size.dart';
import 'forui_overlays.dart';

/// 把设计令牌映射成 forui 的主题（`FThemeData`）。
///
/// 令牌（颜色、字号、圆角、尺寸、动效）仍然以 `design_system/tokens/`、`AppColors`、`AppTheme` 为准，
/// 这里只做翻译：forui 的每个组件默认从这套 `FThemeData` 里取样式，所以组件不用逐个配置，
/// 新增组件也自动跟着令牌走。规范见 docs/product/03-design-system.md 第 8 节。
abstract final class AppForuiTheme {
  /// 从已经建好的 Material 主题（`AppTheme`）翻译出 forui 主题。
  static FThemeData of(ThemeData theme) => build(
    scheme: theme.colorScheme,
    colors: theme.extension<AppColors>()!,
    textTheme: theme.textTheme,
  );

  static FThemeData build({
    required ColorScheme scheme,
    required AppColors colors,
    required TextTheme textTheme,
  }) {
    final foruiColors = _colors(scheme, colors);
    final typography = _typography(textTheme, foruiColors);
    final style = _style(foruiColors, typography);
    return FThemeData(
      debugLabel: scheme.brightness == Brightness.dark ? 'dark' : 'light',
      colors: foruiColors,
      icons: const FIcons(
        arrowLeft: FIcon(AppIcons.arrowBack),
        calendar: FIcon(AppIcons.calendar),
        check: FIcon(AppIcons.check),
        chevronDown: FIcon(AppIcons.expandMore),
        chevronLeft: FIcon(AppIcons.chevronLeft),
        chevronRight: FIcon(AppIcons.chevronRight),
        chevronUp: FIcon(AppIcons.expandLess),
        chevronsUpDown: FIcon(AppIcons.sort),
        circleAlert: FIcon(AppIcons.alert),
        clock4: FIcon(AppIcons.timer),
        ellipsis: FIcon(AppIcons.more),
        error: FIcon(AppIcons.alert),
        eye: FIcon(AppIcons.show),
        eyeClosed: FIcon(AppIcons.hide),
        gripHorizontal: FIcon(AppIcons.gripHorizontal),
        gripVertical: FIcon(AppIcons.gripVertical),
        loader: FIcon(AppIcons.loading),
        loaderCircle: FIcon(AppIcons.loadingCircle),
        loaderPinwheel: FIcon(AppIcons.loading),
        search: FIcon(AppIcons.search),
        userRound: FIcon(AppIcons.me),
        x: FIcon(AppIcons.close),
      ),
      // 触控优先：按钮、输入框、列表项都用触控尺寸，这是学生用手指和笔操作的平板 App
      touch: true,
      breakpoints: const FBreakpoints(
        sm: AppBreakpoints.medium,
        md: AppBreakpoints.expanded,
        lg: AppBreakpoints.large,
      ),
      typography: typography,
      style: style,
      // FTappable 直接从这里取样式（不是从 style 里取），要单独传
      tappableStyle: style.tappableStyle,
      dialogRouteStyle: AppForuiOverlays.dialogRoute(),
      dialogStyle: AppForuiOverlays.dialog(
        scheme: scheme,
        colors: foruiColors,
        typography: typography,
      ),
      determinateProgressStyle: AppForuiOverlays.determinateProgress(
        scheme: scheme,
      ),
      textFieldStyles: AppForuiOverlays.textFields(
        scheme: scheme,
        bodyLarge: textTheme.bodyLarge!,
        colors: foruiColors,
        typography: typography,
        style: style,
      ),
      popoverMenuStyle: AppForuiOverlays.popoverMenu(
        scheme: scheme,
        colors: foruiColors,
        typography: typography,
        style: style,
      ),
      modalSheetStyle: AppForuiOverlays.modalSheet(),
      toasterStyle: AppForuiOverlays.toaster(
        colors: foruiColors,
        typography: typography,
        style: style,
      ),
      extensions: [colors],
    );
  }

  static FColors _colors(ColorScheme scheme, AppColors colors) {
    final dark = scheme.brightness == Brightness.dark;
    return FColors(
      brightness: scheme.brightness,
      systemOverlayStyle: dark
          ? SystemUiOverlayStyle.light
          : SystemUiOverlayStyle.dark,
      barrier: colors.scrim,
      background: scheme.surface,
      foreground: scheme.onSurface,
      primary: scheme.primary,
      primaryForeground: scheme.onPrimary,
      // 次要底色：按压反馈、悬停、中性的浅底。不是品牌色，免得每个可点的行按下去都变蓝
      secondary: scheme.surfaceContainer,
      secondaryForeground: scheme.onSurface,
      muted: scheme.surfaceContainerHigh,
      mutedForeground: scheme.onSurfaceVariant,
      destructive: scheme.error,
      destructiveForeground: scheme.onError,
      error: scheme.error,
      errorForeground: scheme.onError,
      // 弹层、菜单的底就是"块"这一层（03 第 2.7 节）
      card: colors.block,
      border: scheme.outlineVariant,
      // 禁用态：文字 38%，与 Material 一致
      disabledOpacity: 0.38,
    );
  }

  /// 字号对应 `AppFontSizes`：xs 14、sm 16、md 18、xl 22……forui 组件里的文字按这一档取。
  static FTypography _typography(TextTheme t, FColors colors) {
    final family = t.bodyLarge?.fontFamily;
    final fallback = t.bodyLarge?.fontFamilyFallback;

    TextStyle text(double size, double height, [FontWeight? weight]) {
      return TextStyle(
        color: colors.foreground,
        fontFamily: family,
        fontFamilyFallback: fallback,
        fontSize: size,
        height: height,
        fontWeight: weight,
        leadingDistribution: TextLeadingDistribution.even,
      );
    }

    final typeface = FTypeface(
      fontFamily: family ?? AppTypography.fontFamily,
      xs3: text(AppFontSizes.labelSmall - 2, 1),
      xs2: text(AppFontSizes.labelSmall - 1, 1),
      xs: text(AppFontSizes.bodySmall, 1.5),
      sm: text(AppFontSizes.bodyMedium, 1.5),
      md: text(AppFontSizes.bodyLarge, 1.6),
      lg: text(AppFontSizes.titleLarge, 1.5),
      xl: text(AppFontSizes.titleLarge, 1.4),
      xl2: text(AppFontSizes.headlineSmall, 1.3),
      xl3: text(AppFontSizes.headlineMedium, 1.3),
      xl4: text(AppFontSizes.displaySmall, 1.2),
      xl5: text(AppFontSizes.displayMedium, 1.2),
      xl6: text(AppFontSizes.displayLarge, 1.2),
      xl7: text(AppFontSizes.displayLarge, 1.2),
      xl8: text(AppFontSizes.displayLarge, 1.2),
    );
    return FTypography(display: typeface, body: typeface);
  }

  static FStyle _style(FColors colors, FTypography typography) {
    return FStyle.inherit(
      colors: colors,
      typography: typography,
      touch: true,
    ).copyWith(
      borderRadius: const FBorderRadius(
        xs2: BorderRadius.all(Radius.circular(AppRadii.xs)),
        xs: BorderRadius.all(Radius.circular(AppRadii.s)),
        sm: BorderRadius.all(Radius.circular(AppRadii.s)),
        md: AppRadii.control,
        lg: AppRadii.card,
        xl: AppRadii.panel,
        xl2: AppRadii.panel,
        xl3: AppRadii.panel,
        pill: AppRadii.pill,
      ),
      borderWidth: AppSizes.borderThin,
      iconStyle: IconThemeDataDelta.value(
        IconThemeData(color: colors.foreground, size: AppIconSizes.m),
      ),
      focusedOutlineStyle: FFocusedOutlineStyle(
        color: colors.primary,
        borderRadius: AppRadii.control,
      ),
      // 全局按压不缩放；按钮的下沉只由 PressDepth 负责。
      tappableStyle: FTappableStyle(
        pressedEnterDuration: AppMotion.instant,
        pressedExitDuration: AppMotion.instant,
        motion: const FTappableMotion(
          bounceDownDuration: AppMotion.instant,
          bounceUpDuration: AppMotion.instant,
          bounceDownCurve: AppMotion.standard,
          bounceUpCurve: AppMotion.standard,
          bounceTween: FImmutableTween(begin: 1, end: 1),
          bounceFloor: null,
        ),
      ),
      sizes: const FSizes(
        field: (
          xs: AppSizes.buttonSmall - 8,
          sm: AppSizes.buttonSmall,
          md: AppSizes.buttonMedium,
          lg: AppSizes.buttonLarge,
        ),
        item: AppSizes.minTouchTarget,
        tile: AppSizes.buttonLarge,
        calendar: AppSizes.minTouchTarget,
      ),
    );
  }
}
