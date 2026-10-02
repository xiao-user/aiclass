import 'package:flutter/material.dart';

import 'app_colors.dart';
import 'tokens.dart';
import 'widgets/app_button.dart';

/// 全局主题。基于 Material 3，按 Pad 场景放大字号和触控尺寸，背景用偏暖的纸张色。
///
/// 所有 Material 组件的外观都在这里统一（按钮、弹窗、菜单、提示条、标签、输入框……），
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
      materialTapTargetSize: MaterialTapTargetSize.padded,
      splashFactory: InkRipple.splashFactory,
    );
    final textTheme = AppTypography.textTheme(base.textTheme, scheme);
    const controlShape = RoundedRectangleBorder(borderRadius: AppRadii.control);
    // 弹窗、面板、菜单的底色：浅色是白，深色比页面亮一档（越高越亮）
    final overlayColor = isDark
        ? scheme.surfaceContainerHigh
        : scheme.surfaceContainerLowest;

    ButtonStyle button(AppButtonKind kind, AppButtonSize size) =>
        AppButtonStyles.resolve(
          scheme: scheme,
          colors: colors,
          textTheme: textTheme,
          kind: kind,
          size: size,
        );

    // 输入框要一眼看出"往哪儿输入"：白底 + 和描边按钮同色的细边框。
    // （曾经是无边框的浅灰填充，放在同样是浅灰的底部输入区里完全看不见）
    final fieldBorder = OutlineInputBorder(
      borderRadius: AppRadii.control,
      borderSide: BorderSide(color: scheme.outline),
    );
    final inputDecoration = InputDecorationTheme(
      filled: true,
      fillColor: scheme.surfaceContainerLowest,
      contentPadding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.l,
        vertical: AppSpacing.m,
      ),
      border: fieldBorder,
      enabledBorder: fieldBorder,
      focusedBorder: OutlineInputBorder(
        borderRadius: AppRadii.control,
        borderSide: BorderSide(
          color: scheme.primary,
          width: AppSizes.borderStrong,
        ),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: AppRadii.control,
        borderSide: BorderSide(color: scheme.error),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: AppRadii.control,
        borderSide: BorderSide(
          color: scheme.error,
          width: AppSizes.borderStrong,
        ),
      ),
      hintStyle: textTheme.bodyLarge?.copyWith(color: scheme.onSurfaceVariant),
    );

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
      appBarTheme: AppBarTheme(
        backgroundColor: scheme.surface,
        foregroundColor: scheme.onSurface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: textTheme.titleLarge,
        actionsPadding: const EdgeInsets.only(right: AppSpacing.s),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        margin: EdgeInsets.zero,
        color: scheme.surfaceContainerLowest,
        shape: RoundedRectangleBorder(
          borderRadius: AppRadii.card,
          side: BorderSide(color: scheme.outlineVariant),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: button(AppButtonKind.filled, AppButtonSize.large),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: button(AppButtonKind.outlined, AppButtonSize.large),
      ),
      textButtonTheme: TextButtonThemeData(
        style: button(AppButtonKind.text, AppButtonSize.medium),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          minimumSize: const Size.square(AppSizes.minTouchTarget),
          splashFactory: InkRipple.splashFactory,
        ),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        selectedIcon: const Icon(Icons.check_rounded),
        style: ButtonStyle(
          minimumSize: const WidgetStatePropertyAll(
            Size(0, AppSizes.buttonMedium),
          ),
          shape: const WidgetStatePropertyAll(controlShape),
          textStyle: WidgetStatePropertyAll(textTheme.labelLarge),
          backgroundColor: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.selected)
                ? scheme.primaryContainer
                : Colors.transparent,
          ),
          foregroundColor: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.selected)
                ? scheme.onPrimaryContainer
                : scheme.onSurface,
          ),
          side: WidgetStateProperty.resolveWith(
            (states) => BorderSide(
              color: states.contains(WidgetState.selected)
                  ? scheme.primary
                  : scheme.outline,
            ),
          ),
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: scheme.primary,
        foregroundColor: scheme.onPrimary,
        elevation: 2,
        focusElevation: 2,
        hoverElevation: 3,
        highlightElevation: 2,
        shape: const RoundedRectangleBorder(borderRadius: AppRadii.card),
        extendedTextStyle: textTheme.titleMedium,
        extendedSizeConstraints: const BoxConstraints.tightFor(
          height: AppSizes.buttonLarge,
        ),
        smallSizeConstraints: const BoxConstraints.tightFor(
          width: AppSizes.minTouchTarget,
          height: AppSizes.minTouchTarget,
        ),
        largeSizeConstraints: const BoxConstraints.tightFor(
          width: AppSizes.fabLarge,
          height: AppSizes.fabLarge,
        ),
      ),
      inputDecorationTheme: inputDecoration,
      dropdownMenuTheme: DropdownMenuThemeData(
        textStyle: textTheme.bodyLarge,
        inputDecorationTheme: inputDecoration,
        menuStyle: MenuStyle(
          backgroundColor: WidgetStatePropertyAll(overlayColor),
          surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
          shape: const WidgetStatePropertyAll(controlShape),
          elevation: const WidgetStatePropertyAll(3),
        ),
      ),
      chipTheme: ChipThemeData(
        shape: const StadiumBorder(),
        side: BorderSide(color: scheme.outlineVariant),
        backgroundColor: scheme.surfaceContainerLowest,
        selectedColor: scheme.primaryContainer,
        checkmarkColor: scheme.onPrimaryContainer,
        elevation: 0,
        pressElevation: 0,
        showCheckmark: true,
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.xs,
          vertical: AppSpacing.s,
        ),
        iconTheme: const IconThemeData(size: AppIconSizes.s),
        labelStyle: textTheme.labelLarge?.copyWith(
          color: WidgetStateColor.resolveWith(
            (states) => states.contains(WidgetState.selected)
                ? scheme.onPrimaryContainer
                : scheme.onSurface,
          ),
        ),
      ),
      checkboxTheme: const CheckboxThemeData(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(AppRadii.xs)),
        ),
      ),
      navigationRailTheme: NavigationRailThemeData(
        backgroundColor: scheme.surfaceContainerLow,
        indicatorColor: scheme.primaryContainer,
        selectedIconTheme: IconThemeData(color: scheme.onPrimaryContainer),
        selectedLabelTextStyle: textTheme.labelLarge?.copyWith(
          color: scheme.onSurface,
        ),
        unselectedLabelTextStyle: textTheme.labelLarge?.copyWith(
          color: scheme.onSurfaceVariant,
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: scheme.surfaceContainerLow,
        indicatorColor: scheme.primaryContainer,
        labelTextStyle: WidgetStatePropertyAll(textTheme.labelMedium),
      ),
      dividerTheme: DividerThemeData(
        color: scheme.outlineVariant,
        space: 1,
        thickness: 1,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: overlayColor,
        surfaceTintColor: Colors.transparent,
        elevation: 3,
        shape: const RoundedRectangleBorder(borderRadius: AppRadii.panel),
        titleTextStyle: textTheme.titleLarge,
        contentTextStyle: textTheme.bodyLarge,
        barrierColor: colors.scrim,
        insetPadding: const EdgeInsets.all(AppSpacing.xl),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: overlayColor,
        modalBackgroundColor: overlayColor,
        surfaceTintColor: Colors.transparent,
        modalBarrierColor: colors.scrim,
        shape: const RoundedRectangleBorder(borderRadius: AppRadii.sheet),
        clipBehavior: Clip.antiAlias,
        showDragHandle: false,
        dragHandleColor: scheme.outline,
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        elevation: 3,
        shape: const RoundedRectangleBorder(borderRadius: AppRadii.control),
        insetPadding: const EdgeInsets.all(AppSpacing.l),
        contentTextStyle: textTheme.bodyLarge,
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: overlayColor,
        surfaceTintColor: Colors.transparent,
        elevation: 3,
        shape: const RoundedRectangleBorder(borderRadius: AppRadii.control),
        textStyle: textTheme.bodyLarge,
        labelTextStyle: WidgetStatePropertyAll(textTheme.bodyLarge),
        menuPadding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
      ),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(
          color: scheme.inverseSurface,
          borderRadius: AppRadii.image,
        ),
        textStyle: textTheme.bodyMedium?.copyWith(
          color: scheme.onInverseSurface,
        ),
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.m,
          vertical: AppSpacing.s,
        ),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: scheme.primary,
        linearTrackColor: scheme.surfaceContainerHigh,
        linearMinHeight: AppSizes.progressBarHeight,
      ),
      // 数字角标（"复习"上待复习的题数）用品牌蓝：红色只留给不可恢复的操作，
      // 红点会让"有 2 道要复习"变成一种催促
      badgeTheme: BadgeThemeData(
        backgroundColor: scheme.primary,
        textColor: scheme.onPrimary,
      ),
    );
  }
}
