import 'package:flutter/widgets.dart';

import '../app_colors.dart';
import 'app_scaffold.dart';

/// 内容阅读页共用的浅灰画布与无常态描边表面。
class AppSoftSurfaceScope extends InheritedWidget {
  const AppSoftSurfaceScope({super.key, required super.child});

  static bool of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppSoftSurfaceScope>() != null;

  @override
  bool updateShouldNotify(AppSoftSurfaceScope oldWidget) => false;
}

class AppContentScaffold extends StatelessWidget {
  const AppContentScaffold({
    super.key,
    required this.body,
    this.title,
    this.leading,
    this.actions = const [],
  });

  final Widget body;
  final Widget? title, leading;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) => AppSoftSurfaceScope(
    child: AppScaffold(
      title: title,
      leading: leading,
      actions: actions,
      backgroundColor: context.colors.surfaceContainerLow,
      body: body,
    ),
  );
}
