import 'package:flutter/widgets.dart';

import '../app_colors.dart';

/// 底色的三层（03 第 2.7 节）：层级靠块和间距，不靠线。
///
/// 块里再套块时底色走到下一层，所以卡片、输入框、筛选块、分段、选项块
/// 在任何底上都比周围深（或浅）一档，不需要边框"看出来"。
enum AppSurfaceLevel {
  /// 功能区页面的底。
  canvas,

  /// 直接放在画布上的块：卡片、列表组、面板、底部栏、弹窗。
  block,

  /// 块里面的块：输入框、筛选块、分段、选项块、统计小块。
  inset;

  /// 放在这一层上的东西该用哪一层：画布 → 块 → 嵌入 → 块，交替下去。
  AppSurfaceLevel get next => switch (this) {
    canvas => block,
    block => inset,
    inset => block,
  };

  /// 这一层的底色（来自 Radix 灰阶，见 [AppColors]）。
  Color fill(AppColors colors) => switch (this) {
    canvas => colors.canvas,
    block => colors.block,
    inset => colors.inset,
  };
}

/// 记着"当前在哪一层"。[AppScaffold] 从画布开始；[AppCard]、弹窗、底部面板、
/// 悬浮面板、学习工作区的主面板这些"块"自己进入下一层。
///
/// 页面不直接用它：组件按所在层自己取底色，页面不传颜色。
class AppSurfaceScope extends InheritedWidget {
  const AppSurfaceScope({super.key, required this.level, required super.child});

  final AppSurfaceLevel level;

  /// 当前所在层；不在任何作用域里时当作画布。
  static AppSurfaceLevel of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppSurfaceScope>()?.level ??
      AppSurfaceLevel.canvas;

  @override
  bool updateShouldNotify(AppSurfaceScope oldWidget) =>
      level != oldWidget.level;
}

extension AppSurfaceContext on BuildContext {
  /// 当前所在层。
  AppSurfaceLevel get surfaceLevel => AppSurfaceScope.of(this);

  /// 放在当前层上的东西（卡片、输入框、筛选块、分段）该用的层。
  AppSurfaceLevel get nestedSurface => surfaceLevel.next;

  /// 放在当前层上的东西的底色。
  Color get nestedFill => nestedSurface.fill(appColors);
}
