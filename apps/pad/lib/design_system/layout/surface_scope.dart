import 'package:flutter/widgets.dart';

import '../app_colors.dart';

enum AppSurfaceLevel {
  canvas,

  block,

  inset;

  AppSurfaceLevel get next => switch (this) {
    canvas => block,
    block => inset,
    inset => block,
  };

  Color fill(AppColors colors) => switch (this) {
    canvas => colors.canvas,
    block => colors.block,
    inset => colors.inset,
  };
}

class AppSurfaceScope extends InheritedWidget {
  const AppSurfaceScope({super.key, required this.level, required super.child});

  final AppSurfaceLevel level;

  static AppSurfaceLevel of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppSurfaceScope>()?.level ??
      AppSurfaceLevel.canvas;

  @override
  bool updateShouldNotify(AppSurfaceScope oldWidget) =>
      level != oldWidget.level;
}

extension AppSurfaceContext on BuildContext {
  AppSurfaceLevel get surfaceLevel => AppSurfaceScope.of(this);

  AppSurfaceLevel get nestedSurface => surfaceLevel.next;

  Color get nestedFill => nestedSurface.fill(appColors);
}
