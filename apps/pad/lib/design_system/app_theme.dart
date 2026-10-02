import 'package:cupertino_ui/cupertino_ui.dart'
    show CupertinoPageTransitionsBuilder;
import 'package:material_ui/material_ui.dart';

import 'app_colors.dart';
import 'tokens.dart';

/// 全局主题：颜色（ColorScheme + [AppColors]）、文字（TextTheme）、页面过渡。
/// 基于 Material 3 生成，按 Pad 场景放大字号和触控尺寸，背景用偏暖的纸张色。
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
    // 容器色沿用默认 tonalSpot 的柔和色调（浅底深字，对比清楚）；
    // 主色单独指定为品牌蓝，否则会被算法压成偏灰的靛蓝；
    // tertiary 明确指定为"总结"紫：算法派生出来是粉色，不是我们设计的颜色
    final scheme =
        ColorScheme.fromSeed(
          seedColor: AppPalette.brand,
          brightness: brightness,
        ).copyWith(
          primary: isDark ? AppPalette.brandOnDark : AppPalette.brand,
          onPrimary: isDark ? const Color(0xFF0B1B4D) : Colors.white,
          tertiary: colors.summary,
          onTertiary: isDark ? const Color(0xFF2A1A66) : Colors.white,
          tertiaryContainer: colors.summaryContainer,
          onTertiaryContainer: colors.onSummaryContainer,
          surface: isDark ? const Color(0xFF121418) : AppPalette.paperWhite,
          surfaceTint: Colors.transparent,
          surfaceContainerLowest: isDark
              ? const Color(0xFF0E1013)
              : const Color(0xFFFFFFFF),
          surfaceContainerLow: isDark
              ? const Color(0xFF181B20)
              : const Color(0xFFF5F2EC),
          surfaceContainer: isDark
              ? const Color(0xFF1C1F24)
              : const Color(0xFFF0EDE6),
          surfaceContainerHigh: isDark
              ? const Color(0xFF23272D)
              : const Color(0xFFEAE6DE),
          surfaceContainerHighest: isDark
              ? const Color(0xFF2A2E35)
              : const Color(0xFFE4E0D7),
          outlineVariant: isDark
              ? const Color(0xFF343943)
              : const Color(0xFFE2DDD2),
        );

    final base = ThemeData(
      useMaterial3: true,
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
