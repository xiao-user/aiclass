import 'package:cupertino_ui/cupertino_ui.dart'
    show CupertinoPageTransitionsBuilder;
import 'package:material_ui/material_ui.dart';

import 'app_colors.dart';
import 'tokens.dart';

/// 全局主题：颜色（ColorScheme + [AppColors]）、文字（TextTheme）、页面过渡。
/// Material 3 的全部颜色角色显式映射到 Radix，按 Pad 场景放大字号和触控尺寸。
///
/// 这是设计系统的"令牌来源"：组件外观由 `design_system/forui/` 把它翻译成 forui 主题，
/// 页面不直接用 Material 组件，所以这里不再配置各个 Material 组件的样式。
/// 数值全部来自 tokens/。规范见 docs/product/03-design-system.md。
abstract final class AppTheme {
  static ThemeData light() => _build(Brightness.light);

  static ThemeData dark() => _build(Brightness.dark);

  static ThemeData _build(Brightness brightness) {
    final isDark = brightness == Brightness.dark;
    final colors = isDark ? AppColors.dark : AppColors.light;
    final palette = AppRadixColors.forBrightness(brightness);
    final inverse = AppRadixColors.forBrightness(
      isDark ? Brightness.light : Brightness.dark,
    );
    final scheme = ColorScheme(
      brightness: brightness,
      primary: colors.brandFill,
      onPrimary: colors.onBrandFill,
      primaryContainer: palette.blue.step3,
      onPrimaryContainer: palette.blue.step12,
      primaryFixed: AppRadixLight.blue4,
      primaryFixedDim: AppRadixLight.blue5,
      onPrimaryFixed: AppRadixLight.blue12,
      onPrimaryFixedVariant: AppRadixLight.blue11,
      secondary: palette.blue.step11,
      onSecondary: isDark ? AppPalette.black : AppPalette.paperWhite,
      secondaryContainer: palette.blue.step3,
      onSecondaryContainer: palette.blue.step12,
      secondaryFixed: AppRadixLight.blue4,
      secondaryFixedDim: AppRadixLight.blue5,
      onSecondaryFixed: AppRadixLight.blue12,
      onSecondaryFixedVariant: AppRadixLight.blue11,
      tertiary: palette.purple.step11,
      onTertiary: isDark ? AppPalette.black : AppPalette.paperWhite,
      tertiaryContainer: colors.summaryContainer,
      onTertiaryContainer: colors.onSummaryContainer,
      tertiaryFixed: AppRadixLight.purple4,
      tertiaryFixedDim: AppRadixLight.purple5,
      onTertiaryFixed: AppRadixLight.purple12,
      onTertiaryFixedVariant: AppRadixLight.purple11,
      error: palette.red.step11,
      onError: isDark ? AppPalette.black : AppPalette.paperWhite,
      errorContainer: palette.red.step3,
      onErrorContainer: palette.red.step12,
      surface: palette.gray.step1,
      onSurface: palette.gray.step12,
      surfaceDim: isDark ? palette.gray.step1 : palette.gray.step3,
      surfaceBright: isDark ? palette.gray.step4 : AppPalette.paperWhite,
      surfaceContainerLowest: isDark
          ? palette.gray.step1
          : AppPalette.paperWhite,
      surfaceContainerLow: palette.gray.step2,
      surfaceContainer: palette.gray.step3,
      surfaceContainerHigh: palette.gray.step4,
      surfaceContainerHighest: palette.gray.step5,
      onSurfaceVariant: palette.gray.step11,
      outline: palette.gray.step9,
      outlineVariant: palette.gray.step6,
      shadow: AppPalette.black,
      scrim: colors.scrim,
      inverseSurface: inverse.gray.step2,
      onInverseSurface: inverse.gray.step12,
      inversePrimary: inverse.blue.step11,
      surfaceTint: AppPalette.transparent,
    );

    final base = ThemeData(
      useMaterial3: true,
      fontFamily: AppTypography.fontFamily,
      fontFamilyFallback: AppTypography.fontFamilyFallback,
      colorScheme: scheme,
      brightness: brightness,
    );
    final textTheme = AppTypography.textTheme(base.textTheme, scheme);
    return base.copyWith(
      scaffoldBackgroundColor: scheme.surface,
      textTheme: textTheme,
      extensions: [colors],
      pageTransitionsTheme: PageTransitionsTheme(
        builders: {
          // 遍历全部平台：Flutter-OH 多出来的平台枚举也自动使用统一过渡
          for (final platform in TargetPlatform.values)
            platform: platform == TargetPlatform.iOS
                ? const CupertinoPageTransitionsBuilder()
                : const AppPageTransitionsBuilder(),
        },
      ),
    );
  }
}
