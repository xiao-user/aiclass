import 'package:material_ui/material_ui.dart';

/// 字号表。阅读距离比手机远，整体比 Material 默认大一档；正文行高放宽，公式混排时不挤。
/// 各角色的用途见 docs/product/03-design-system.md 第 2.2 节。
///
/// 页面里只用 `context.textStyles.<角色>`，不写 `fontSize`。
abstract final class AppFontSizes {
  static const double displaySmall = 34;

  /// 掌握度概览中的核心百分比数字。
  static const double masteryValue = 72;
  static const double headlineMedium = 30;
  static const double headlineSmall = 26;
  static const double titleLarge = 22;
  static const double titleMedium = 18;
  static const double titleSmall = 16;
  static const double bodyLarge = 18;
  static const double bodyMedium = 16;
  static const double bodySmall = 14;
  static const double labelLarge = 16;
  static const double labelMedium = 14;

  /// 只用于徽标（如"AI 生成"），功能性文字不小于 [labelMedium]。
  static const double labelSmall = 13;

  static const double tutorOption = 20;
  static const double tutorAttribution = 12;
}

abstract final class AppTypography {
  static const fontFamily = 'MaoKenTangYuan';

  /// 用户选定的板书阅读样例使用中性中文；iPad 沿用原生 PingFang，其他平台用既有回退。
  static const readingFontFamily = 'PingFang SC';

  /// 板书参考图的手写阅读字体，随 App 打包，缺字回退系统中文。
  static const lessonFontFamily = 'LessonHandwriting';
  static const fontAsset = 'assets/fonts/mao_ken_tang_yuan_beta.ttf';
  static const fontFamilyFallback = [
    'PingFang SC',
    'HarmonyOS Sans SC',
    'Noto Sans CJK SC',
  ];

  static TextTheme textTheme(TextTheme base, ColorScheme scheme) {
    return base
        .copyWith(
          displaySmall: base.displaySmall?.copyWith(
            fontSize: AppFontSizes.displaySmall,
            fontWeight: FontWeight.w700,
          ),
          headlineMedium: base.headlineMedium?.copyWith(
            fontSize: AppFontSizes.headlineMedium,
            fontWeight: FontWeight.w700,
          ),
          headlineSmall: base.headlineSmall?.copyWith(
            fontSize: AppFontSizes.headlineSmall,
            fontWeight: FontWeight.w700,
          ),
          titleLarge: base.titleLarge?.copyWith(
            fontSize: AppFontSizes.titleLarge,
            fontWeight: FontWeight.w600,
          ),
          titleMedium: base.titleMedium?.copyWith(
            fontSize: AppFontSizes.titleMedium,
            fontWeight: FontWeight.w600,
          ),
          titleSmall: base.titleSmall?.copyWith(
            fontSize: AppFontSizes.titleSmall,
            fontWeight: FontWeight.w600,
          ),
          bodyLarge: base.bodyLarge?.copyWith(
            fontSize: AppFontSizes.bodyLarge,
            height: 1.6,
          ),
          bodyMedium: base.bodyMedium?.copyWith(
            fontSize: AppFontSizes.bodyMedium,
            height: 1.55,
          ),
          bodySmall: base.bodySmall?.copyWith(
            fontSize: AppFontSizes.bodySmall,
            height: 1.5,
          ),
          labelLarge: base.labelLarge?.copyWith(
            fontSize: AppFontSizes.labelLarge,
            fontWeight: FontWeight.w600,
          ),
          labelMedium: base.labelMedium?.copyWith(
            fontSize: AppFontSizes.labelMedium,
            fontWeight: FontWeight.w500,
          ),
          labelSmall: base.labelSmall?.copyWith(
            fontSize: AppFontSizes.labelSmall,
            fontWeight: FontWeight.w500,
          ),
        )
        .apply(bodyColor: scheme.onSurface, displayColor: scheme.onSurface);
  }
}
