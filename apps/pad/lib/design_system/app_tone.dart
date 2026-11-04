import 'package:material_ui/material_ui.dart';

import 'app_colors.dart';
import 'tokens/icons.dart';
import 'tokens/palette.dart';

/// 语气：组件不接收原始颜色，只接收语气。每个语气对应一组"底色 / 底色上的文字 / 强调色"，
/// 浅色和深色主题各有一套。用途见 docs/product/03-design-system.md 第 2.1 节。
enum AppTone {
  /// 普通信息、标签、安静的卡片。
  neutral,

  /// 提问、选中、主操作。
  brand,

  /// 做对了、独立完成、已掌握。
  success,

  /// 有把握，尚未达到已掌握；使用 Mint。
  confident,

  /// 提示、提醒、网络状态、"该复习了"。
  hint,

  /// "还差一点"、错因、"做错了"。红色纠正。
  corrective,

  /// 方法总结、要点。
  summary,

  /// 删除、清空等不可恢复的操作。
  danger,
}

extension AppToneIcon on AppTone {
  /// 语气的默认图标：颜色之外再用图形表达含义（对错不只靠颜色）。
  IconData get icon => switch (this) {
    AppTone.neutral || AppTone.brand => AppIcons.info,
    AppTone.success => AppIcons.success,
    AppTone.confident => AppIcons.verified,
    AppTone.hint => AppIcons.hint,
    AppTone.corrective => AppIcons.corrective,
    AppTone.summary => AppIcons.bookmark,
    AppTone.danger => AppIcons.alert,
  };
}

/// 一个语气在当前主题下的具体颜色。
@immutable
class AppToneColors {
  const AppToneColors({
    required this.container,
    required this.subtle,
    required this.onContainer,
    required this.accent,
    this.solid,
    this.onSolid,
    required this.marker,
    required this.onMarker,
    this.edge,
  });

  /// 底色（浅）。
  final Color container;

  /// 淡底（更浅，Radix 2 阶；container 是 3 阶）：AI 输出里按类型分的块用
  /// （`AppCard` / `AppCallout` / `TagChip` 的 `subtle: true`，见 03 第 2.1 节「淡底」）。
  /// 中性语气的底已经是三层底色里的嵌入层、danger 是不可恢复操作，两者没有更淡的一档，等于 [container]。
  final Color subtle;

  /// 底色（[container] 或 [subtle]）上的文字和图标（深）。
  final Color onContainer;

  /// 强调色：进度、徽章、描边。与 [container] 的对比度 ≥ 3:1。
  final Color accent;

  /// 鲜亮标记与其可读文字，用于徽章、判分图标等填充。
  final Color marker;
  final Color onMarker;

  /// 实心按钮的独立底边色；其余语气按底色派生。
  final Color? edge;

  /// 独立实心填充色，brand 和 danger 提供；其他语气的实色按钮取 marker。
  final Color? solid;
  final Color? onSolid;

  static AppToneColors resolve(
    AppTone tone,
    ColorScheme scheme,
    AppColors colors,
  ) {
    return switch (tone) {
      AppTone.neutral => AppToneColors(
        container: colors.inset,
        subtle: colors.inset,
        onContainer: scheme.onSurface,
        accent: scheme.onSurfaceVariant,
        marker: scheme.surfaceContainerHighest,
        onMarker: scheme.onSurface,
      ),
      AppTone.brand => AppToneColors(
        container: scheme.primaryContainer,
        subtle: colors.brandSubtle,
        onContainer: scheme.onPrimaryContainer,
        accent: colors.brandFill,
        solid: colors.brandFill,
        onSolid: colors.onBrandFill,
        marker: colors.brandFill,
        onMarker: AppPalette.onBrandMarker,
        edge: colors.brandEdge,
      ),
      AppTone.success => AppToneColors(
        container: colors.successContainer,
        subtle: colors.successSubtle,
        onContainer: colors.onSuccessContainer,
        accent: colors.onSuccessContainer,
        marker: colors.success,
        onMarker: AppPalette.onSuccessMarker,
      ),
      AppTone.confident => AppToneColors(
        container: colors.confidentContainer,
        subtle: colors.confidentSubtle,
        onContainer: colors.onConfidentContainer,
        accent: colors.onConfidentContainer,
        marker: colors.confident,
        onMarker: AppPalette.onConfidentMarker,
      ),
      AppTone.hint => AppToneColors(
        container: colors.hintContainer,
        subtle: colors.hintSubtle,
        onContainer: colors.onHintContainer,
        accent: colors.onHintContainer,
        marker: colors.hint,
        onMarker: AppPalette.onHintMarker,
      ),
      AppTone.corrective => AppToneColors(
        container: colors.correctiveContainer,
        subtle: colors.correctiveSubtle,
        onContainer: colors.onCorrectiveContainer,
        accent: colors.onCorrectiveContainer,
        marker: colors.corrective,
        onMarker: AppPalette.onCorrectiveMarker,
      ),
      AppTone.summary => AppToneColors(
        container: colors.summaryContainer,
        subtle: colors.summarySubtle,
        onContainer: colors.onSummaryContainer,
        accent: colors.onSummaryContainer,
        marker: colors.summary,
        onMarker: AppPalette.onSummaryMarker,
      ),
      AppTone.danger => AppToneColors(
        container: scheme.errorContainer,
        subtle: scheme.errorContainer,
        onContainer: scheme.onErrorContainer,
        accent: scheme.error,
        solid: scheme.error,
        onSolid: scheme.onError,
        marker: scheme.error,
        onMarker: scheme.onError,
      ),
    };
  }
}

extension AppToneContext on BuildContext {
  /// 当前主题下某个语气的颜色。
  AppToneColors tone(AppTone tone) => AppToneColors.resolve(
    tone,
    Theme.of(this).colorScheme,
    Theme.of(this).extension<AppColors>()!,
  );
}
