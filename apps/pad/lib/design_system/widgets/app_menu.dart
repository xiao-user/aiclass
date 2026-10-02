import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';

import 'app_chip.dart';

/// 菜单里的一项。
class AppMenuItem<T> {
  const AppMenuItem({required this.value, required this.label, this.icon});

  final T value;
  final String label;
  final IconData? icon;
}

/// 弹出菜单按钮（筛选、修改错因）。[child] 是被点的东西（筛选块 [AppChip] 等）；
/// 触控区域补足到 48 dp；菜单的外观和动画来自主题。
class AppMenuButton<T> extends StatelessWidget {
  const AppMenuButton({
    super.key,
    required this.tooltip,
    required this.items,
    required this.onSelected,
    required this.child,
  });

  final String tooltip;
  final List<AppMenuItem<T>> items;
  final ValueChanged<T> onSelected;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return FPopoverMenu(
      menuAnchor: AlignmentDirectional.topStart,
      childAnchor: AlignmentDirectional.bottomStart,
      menuBuilder: (context, controller, _) => [
        FItemGroup(
          children: [
            for (final item in items)
              FItem(
                prefix: item.icon == null ? null : Icon(item.icon),
                title: Text(item.label),
                onPress: () {
                  controller.hide();
                  onSelected(item.value);
                },
              ),
          ],
        ),
      ],
      builder: (context, controller, _) => FTappable.static(
        semanticsLabel: tooltip,
        onPress: controller.toggle,
        child: AppTouchHeight(child: child),
      ),
    );
  }
}
