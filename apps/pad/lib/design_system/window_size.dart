import 'package:flutter/widgets.dart';

abstract final class AppBreakpoints {
  static const double medium = 600;
  static const double expanded = 840;
  static const double large = 1200;
}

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
