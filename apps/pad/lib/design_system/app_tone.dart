import 'package:flutter/material.dart';

import 'app_colors.dart';

/// 语气：组件不接收原始颜色，只接收语气。每个语气对应一组"底色 / 底色上的文字 / 强调色"，
/// 浅色和深色主题各有一套。用途见 docs/product/03-design-system.md 第 2.1 节。
enum AppTone {
  /// 普通信息、标签、安静的卡片。
  neutral,

  /// 提问、选中、主操作。
  brand,

  /// 做对了、独立完成、已掌握。
  success,

  /// 提示、提醒、网络状态、"该复习了"。
  hint,

  /// "还差一点"、错因、"做错了"。珊瑚橙，不是红色。
  corrective,

  /// 方法总结、要点。
  summary,

  /// 删除、清空等不可恢复的操作。
  danger,
}

extension AppToneIcon on AppTone {
  /// 语气的默认图标：颜色之外再用图形表达含义（对错不只靠颜色）。
  IconData get icon => switch (this) {
    AppTone.neutral || AppTone.brand => Icons.info_outline_rounded,
    AppTone.success => Icons.check_circle_rounded,
    AppTone.hint => Icons.lightbulb_outline_rounded,
    AppTone.corrective => Icons.replay_circle_filled_rounded,
    AppTone.summary => Icons.bookmark_rounded,
    AppTone.danger => Icons.error_outline_rounded,
  };
}

/// 一个语气在当前主题下的具体颜色。
@immutable
class AppToneColors {
  const AppToneColors({
    required this.container,
    required this.onContainer,
    required this.accent,
    this.solid,
    this.onSolid,
  });

  /// 底色（浅）。
  final Color container;

  /// 底色上的文字和图标（深）。
  final Color onContainer;

  /// 强调色：进度、徽章、描边。与 [container] 的对比度 ≥ 3:1。
  final Color accent;

  /// 实心填充色，只有 brand 和 danger 有：其余语气的实心白字对比度不够。
  final Color? solid;
  final Color? onSolid;

  static AppToneColors resolve(
    AppTone tone,
    ColorScheme scheme,
    AppColors colors,
  ) {
    return switch (tone) {
      AppTone.neutral => AppToneColors(
        container: scheme.surfaceContainer,
        onContainer: scheme.onSurface,
        accent: scheme.onSurfaceVariant,
      ),
      AppTone.brand => AppToneColors(
        container: scheme.primaryContainer,
        onContainer: scheme.onPrimaryContainer,
        accent: scheme.primary,
        solid: scheme.primary,
        onSolid: scheme.onPrimary,
      ),
      AppTone.success => AppToneColors(
        container: colors.successContainer,
        onContainer: colors.onSuccessContainer,
        accent: colors.success,
      ),
      AppTone.hint => AppToneColors(
        container: colors.hintContainer,
        onContainer: colors.onHintContainer,
        accent: colors.hint,
      ),
      AppTone.corrective => AppToneColors(
        container: colors.correctiveContainer,
        onContainer: colors.onCorrectiveContainer,
        accent: colors.corrective,
      ),
      AppTone.summary => AppToneColors(
        container: colors.summaryContainer,
        onContainer: colors.onSummaryContainer,
        accent: colors.summary,
      ),
      AppTone.danger => AppToneColors(
        container: scheme.errorContainer,
        onContainer: scheme.onErrorContainer,
        accent: scheme.error,
        solid: scheme.error,
        onSolid: scheme.onError,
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
