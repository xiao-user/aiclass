import 'package:flutter/widgets.dart';

import '../../design_system/design_system.dart';
import '../../l10n/l10n.dart';
import 'ink_canvas.dart';
import 'ink_controller.dart';
import 'ink_models.dart';

/// 草稿纸工具栏：三种颜色、橡皮、撤销、重做、清空、只用笔书写。
class InkToolbar extends StatelessWidget {
  const InkToolbar({super.key, required this.controller, this.trailing});

  final InkController controller;
  final Widget? trailing;

  Future<void> _confirmClear(BuildContext context) async {
    final l10n = context.l10n;
    final ok = await showAppConfirm(
      context: context,
      title: l10n.inkClearConfirmTitle,
      confirmLabel: l10n.inkClear,
      cancelLabel: l10n.commonCancel,
      destructive: true,
    );
    if (ok) controller.clear();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final palette = InkPalette.of(context);
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final erasing = controller.tool == InkTool.eraser;
        return Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: AppSpacing.xs,
          children: [
            for (final color in InkColor.values)
              AppColorSwatch(
                color: palette.resolve(color),
                selected: !erasing && controller.color == color,
                onTap: () => controller.selectColor(color),
                label: switch (color) {
                  InkColor.primary => l10n.inkColorDefault,
                  InkColor.blue => l10n.inkColorBlue,
                  InkColor.red => l10n.inkColorRed,
                },
              ),
            AppIconButton(
              tooltip: l10n.inkEraser,
              selected: erasing,
              onPressed: () =>
                  controller.selectTool(erasing ? InkTool.pen : InkTool.eraser),
              icon: AppIcons.eraser,
              selectedIcon: AppIcons.eraser,
            ),
            AppIconButton(
              tooltip: l10n.inkUndo,
              onPressed: controller.canUndo ? controller.undo : null,
              icon: AppIcons.undo,
            ),
            AppIconButton(
              tooltip: l10n.inkRedo,
              onPressed: controller.canRedo ? controller.redo : null,
              icon: AppIcons.redo,
            ),
            AppIconButton(
              tooltip: l10n.inkClear,
              onPressed: controller.isEmpty
                  ? null
                  : () => _confirmClear(context),
              icon: AppIcons.clear,
            ),
            if (controller.stylusDetected)
              AppChip(
                label: l10n.inkStylusOnly,
                selected: controller.stylusOnly,
                onPressed: () =>
                    controller.setStylusOnly(!controller.stylusOnly),
              ),
            ?trailing,
          ],
        );
      },
    );
  }
}
