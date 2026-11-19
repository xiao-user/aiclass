import 'package:flutter/widgets.dart';
import 'package:forui/forui.dart';

import '../tokens.dart';
import 'app_chip.dart';

class AppSelectItem<T> {
  const AppSelectItem({required this.value, required this.label});

  final T value;
  final String label;
}

class AppSelect<T> extends StatelessWidget {
  const AppSelect({
    super.key,
    required this.label,
    required this.value,
    required this.items,
    required this.onChanged,
    this.triggerBuilder,
  });

  final String label;
  final T value;
  final List<AppSelectItem<T>> items;
  final ValueChanged<T>? onChanged;

  final Widget Function(BuildContext, String, VoidCallback?)? triggerBuilder;

  @override
  Widget build(BuildContext context) {
    final selected = items.singleWhere((item) => item.value == value);
    final enabled = onChanged != null;
    return FPopoverMenu(
      menuAnchor: AlignmentDirectional.topStart,
      childAnchor: AlignmentDirectional.bottomStart,
      menuBuilder: (context, controller, _) => [
        FItemGroup(
          children: [
            for (final item in items)
              FItem(
                title: Text(item.label),
                prefix: SizedBox.square(
                  dimension: AppIconSizes.s,
                  child: item.value == value
                      ? const Icon(AppIcons.check, size: AppIconSizes.s)
                      : null,
                ),
                selected: item.value == value,
                semanticsChecked: item.value == value,
                semanticsInMutuallyExclusiveGroup: true,
                onPress: () {
                  controller.hide();
                  if (item.value != value) onChanged?.call(item.value);
                },
              ),
          ],
        ),
      ],
      builder: (context, controller, _) {
        final onTap = enabled ? controller.toggle : null;
        final trigger =
            triggerBuilder?.call(context, selected.label, onTap) ??
            AppTouchHeight(
              child: AppChip(
                label: selected.label,
                onPressed: onTap,
                trailing: const Icon(AppIcons.expandMore, size: AppIconSizes.s),
              ),
            );
        return Semantics(
          label: '$label，${selected.label}',
          button: true,
          enabled: enabled,
          excludeSemantics: true,
          onTap: onTap,
          child: trigger,
        );
      },
    );
  }
}
