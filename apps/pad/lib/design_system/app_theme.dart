import 'package:cupertino_ui/cupertino_ui.dart'
    show CupertinoPageTransitionsBuilder;
import 'package:material_ui/material_ui.dart';

import 'app_colors.dart';
import 'tokens.dart';

/// 全局主题：颜色（ColorScheme + [AppColors]）、文字（TextTheme）、页面过渡。
/// 基于 Material 3 生成，按 Pad 场景放大字号和触控尺寸，背景用白色与冷灰。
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
    // 选择态使用清透浅蓝，功能区使用白色和冷灰；
    // 主色单独指定为品牌蓝，否则会被算法压成偏灰的靛蓝；
    // tertiary 明确指定为"总结"紫：算法派生出来是粉色，不是我们设计的颜色
    final scheme =
        ColorScheme.fromSeed(
          seedColor: AppPalette.brand,
          brightness: brightness,
        ).copyWith(
          primary: colors.brandFill,
          onPrimary: colors.onBrandFill,
          secondary: colors.brandFill,
          onSecondary: colors.onBrandFill,
          secondaryContainer: isDark
              ? const Color(0xFF163A4A)
              : const Color(0xFFDDF4FF),
          onSecondaryContainer: isDark
              ? const Color(0xFFDDF4FF)
              : const Color(0xFF005B85),
          primaryContainer: isDark
              ? const Color(0xFF163A4A)
              : const Color(0xFFDDF4FF),
          onPrimaryContainer: isDark
              ? const Color(0xFFDDF4FF)
              : const Color(0xFF005B85),
          tertiary: colors.onSummaryContainer,
          onTertiary: isDark ? const Color(0xFF2A1A66) : Colors.white,
          tertiaryContainer: colors.summaryContainer,
          onTertiaryContainer: colors.onSummaryContainer,
          surface: isDark ? const Color(0xFF131F24) : AppPalette.paperWhite,
          surfaceTint: Colors.transparent,
          surfaceContainerLowest: isDark
              ? const Color(0xFF0E1B21)
              : const Color(0xFFFFFFFF),
          surfaceContainerLow: isDark
              ? const Color(0xFF202F36)
              : const Color(0xFFF6F7F9),
          surfaceContainer: isDark
              ? const Color(0xFF24373F)
              : const Color(0xFFF1F1F1),
          surfaceContainerHigh: isDark
              ? const Color(0xFF2D414B)
              : const Color(0xFFE5E5E5),
          surfaceContainerHighest: isDark
              ? const Color(0xFF37464F)
              : const Color(0xFFDADADA),
          outlineVariant: isDark
              ? const Color(0xFF3E5562)
              : const Color(0xFFE5E5E5),
          onSurface: isDark ? const Color(0xFFF1F7FB) : const Color(0xFF4B4B4B),
          onSurfaceVariant: isDark
              ? const Color(0xFFDCE6EC)
              : const Color(0xFF707070),
          outline: isDark ? null : const Color(0xFF8A8A8A),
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
