import 'package:flutter/widgets.dart';

/// 窗口尺寸等级的分界宽度（dp）。`WindowSizeClass` 和 forui 主题的断点都取这里的值。
abstract final class AppBreakpoints {
  static const double medium = 600;
  static const double expanded = 840;
  static const double large = 1200;
}

/// 按当前窗口宽度划分的尺寸等级（不是按设备型号）。分屏时同一台平板也可能是 compact。
/// 各等级下的布局规则见 docs/product/02-pad-experience.md 第 3 节。
enum WindowSizeClass {
  compact,
  medium,
  expanded,
  large;

  static WindowSizeClass fromWidth(double width) {
    if (width < AppBreakpoints.medium) return compact;
    if (width < AppBreakpoints.expanded) return medium;
    if (width < AppBreakpoints.large) return expanded;
    return large;
  }

  bool get isCompact => this == compact;
  bool get atLeastMedium => index >= medium.index;
  bool get atLeastExpanded => index >= expanded.index;
  bool get isLarge => this == large;
}

extension WindowSizeContext on BuildContext {
  WindowSizeClass get windowSize =>
      WindowSizeClass.fromWidth(MediaQuery.sizeOf(this).width);
}
