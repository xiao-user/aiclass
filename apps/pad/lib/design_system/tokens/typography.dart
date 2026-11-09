import 'package:material_ui/material_ui.dart';

/// 以板书正文为阅读基准；普通标题通过小幅字号差和字重区分，数值展示独立。
/// 各角色的用途见 docs/product/03-design-system.md 第 2.2 节。
///
/// 页面里只用 `context.textStyles.<角色>`，不写 `fontSize`。
abstract final class AppFontSizes {
  static const double readingBody = 18;
  static const double readingFormula = readingBody + 4;
  static const double displayLarge = 32;
  static const double displayMedium = 30;
  static const double displaySmall = 28;

  /// 掌握度概览中的核心百分比数字。
  static const double masteryValue = 72;
  static const double headlineLarge = 24;
  static const double headlineMedium = 24;
  static const double headlineSmall = 22;
  static const double titleLarge = 20;
  static const double titleMedium = readingBody;
  static const double titleSmall = 16;
  static const double bodyLarge = readingBody;
  static const double bodyMedium = 16;
  static const double bodySmall = 14;
  static const double labelLarge = 16;
  static const double labelMedium = 14;

  /// 只用于徽标（如"AI 生成"），功能性文字不小于 [labelMedium]。
  static const double labelSmall = 13;

  static const double tutorOption = readingBody;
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
          displayLarge: base.displayLarge?.copyWith(
            fontSize: AppFontSizes.displayLarge,
            fontWeight: FontWeight.w700,
            height: 1.2,
          ),
          displayMedium: base.displayMedium?.copyWith(
            fontSize: AppFontSizes.displayMedium,
            fontWeight: FontWeight.w700,
            height: 1.2,
          ),
          displaySmall: base.displaySmall?.copyWith(
            fontSize: AppFontSizes.displaySmall,
            fontWeight: FontWeight.w700,
            height: 1.2,
          ),
          headlineLarge: base.headlineLarge?.copyWith(
            fontSize: AppFontSizes.headlineLarge,
            fontWeight: FontWeight.w600,
            height: 1.4,
          ),
          headlineMedium: base.headlineMedium?.copyWith(
            fontSize: AppFontSizes.headlineMedium,
            fontWeight: FontWeight.w600,
            height: 1.4,
          ),
          headlineSmall: base.headlineSmall?.copyWith(
            fontSize: AppFontSizes.headlineSmall,
            fontWeight: FontWeight.w600,
            height: 1.4,
          ),
          titleLarge: base.titleLarge?.copyWith(
            fontSize: AppFontSizes.titleLarge,
            fontWeight: FontWeight.w600,
            height: 1.4,
          ),
          titleMedium: base.titleMedium?.copyWith(
            fontSize: AppFontSizes.titleMedium,
            fontWeight: FontWeight.w600,
            height: 1.5,
          ),
          titleSmall: base.titleSmall?.copyWith(
            fontSize: AppFontSizes.titleSmall,
            fontWeight: FontWeight.w600,
            height: 1.5,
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
