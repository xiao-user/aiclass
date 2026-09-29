import 'package:flutter/widgets.dart';

/// 按当前窗口宽度划分的尺寸等级（不是按设备型号）。分屏时同一台平板也可能是 compact。
/// 各等级下的布局规则见 docs/product/02-pad-experience.md 第 3 节。
enum WindowSizeClass {
  compact,
  medium,
  expanded,
  large;

  static WindowSizeClass fromWidth(double width) {
    if (width < 600) return compact;
    if (width < 840) return medium;
    if (width < 1200) return expanded;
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
