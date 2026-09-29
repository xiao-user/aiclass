import 'package:flutter/material.dart';

import '../tokens.dart';

/// 弹出菜单按钮（筛选、修改错因）。[child] 是被点的东西（标签、筛选块）；
/// 触控区域补足到 48 dp；菜单的外观和动画来自主题。
class AppMenuButton<T> extends StatelessWidget {
  const AppMenuButton({
    super.key,
    required this.tooltip,
    required this.itemBuilder,
    required this.onSelected,
    required this.child,
  });

  final String tooltip;
  final PopupMenuItemBuilder<T> itemBuilder;
  final PopupMenuItemSelected<T> onSelected;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<T>(
      tooltip: tooltip,
      onSelected: onSelected,
      itemBuilder: itemBuilder,
      popUpAnimationStyle: context.motionStyle(AppMotion.menu),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: AppSizes.minTouchTarget),
        child: Center(widthFactor: 1, child: child),
      ),
    );
  }
}
