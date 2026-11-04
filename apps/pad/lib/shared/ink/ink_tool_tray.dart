import 'package:flutter/widgets.dart';

import '../../design_system/design_system.dart';
import '../../l10n/l10n.dart';
import 'ink_canvas.dart';
import 'ink_controller.dart';
import 'ink_models.dart';

/// 作用在当前纸面上的动作，手写提问与草稿纸都由同一个托盘排布。
class InkTrayAction {
  const InkTrayAction({
    required this.label,
    required this.icon,
    required this.onPressed,
    this.loading = false,
    this.loadingLabel,
  });

  final String label;
  final IconData icon;
  final VoidCallback? onPressed;
  final bool loading;
  final String? loadingLabel;
}

/// 手写工具托盘：草稿纸和「手写提问」共用（docs/product/features/tutor.md「手写工具托盘」）。
///
/// 撤销 / 重做 ｜ 笔、铅笔、橡皮 ｜ 三种笔色、清空，检测到手写笔以后再多一个「只用笔书写」开关。
/// 外形是设计系统的 [AppToolTray]，这里只把它接到 [InkController] 上。
class InkToolTray extends StatefulWidget {
  const InkToolTray({
    super.key,
    required this.controller,
    this.actions = const [],
  });

  final InkController controller;
  final List<InkTrayAction> actions;

  /// 三件工具的图（assets/ink/，4 倍图，逻辑尺寸 = 像素 ÷ 4）。
  static const _art = <InkTool, (ImageProvider, Size)>{
    InkTool.pen: (AssetImage('assets/ink/pen.png'), Size(34, 68)),
    InkTool.pencil: (AssetImage('assets/ink/pencil.png'), Size(34, 67)),
    InkTool.eraser: (AssetImage('assets/ink/eraser.png'), Size(36, 67)),
  };

  @override
  State<InkToolTray> createState() => _InkToolTrayState();
}

/// 托盘依赖的控制器状态。写字时控制器每个笔点都会通知，但这些值不变，托盘不用跟着重建。
typedef _TrayState = ({
  InkTool tool,
  InkColor color,
  bool canUndo,
  bool canRedo,
  bool isEmpty,
  bool stylusDetected,
  bool stylusOnly,
});

class _InkToolTrayState extends State<InkToolTray> {
  late _TrayState _state = _read(widget.controller);

  static _TrayState _read(InkController c) => (
    tool: c.tool,
    color: c.color,
    canUndo: c.canUndo,
    canRedo: c.canRedo,
    isEmpty: c.isEmpty,
    stylusDetected: c.stylusDetected,
    stylusOnly: c.stylusOnly,
  );

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onChanged);
  }

  @override
  void didUpdateWidget(InkToolTray oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller == widget.controller) return;
    oldWidget.controller.removeListener(_onChanged);
    widget.controller.addListener(_onChanged);
    _state = _read(widget.controller);
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onChanged);
    super.dispose();
  }

  void _onChanged() {
    final next = _read(widget.controller);
    if (next != _state) setState(() => _state = next);
  }

  Future<void> _confirmClear() async {
    final l10n = context.l10n;
    final controller = widget.controller;
    final ok = await showAppConfirm(
      context: context,
      title: l10n.inkClearConfirmTitle,
      confirmLabel: l10n.inkClear,
      cancelLabel: l10n.commonCancel,
      destructive: true,
      barrierColor: context.appColors.scrim,
    );
    if (ok && mounted && identical(widget.controller, controller)) {
      controller.clear();
    }
  }

  String _toolLabel(InkTool tool) {
    final l10n = context.l10n;
    return switch (tool) {
      InkTool.pen => l10n.inkPen,
      InkTool.pencil => l10n.inkPencil,
      InkTool.eraser => l10n.inkEraser,
    };
  }

  Widget _action(InkTrayAction action) => AppTrayButton(
    icon: action.icon,
    loading: action.loading,
    tooltip: action.loading
        ? action.loadingLabel ?? action.label
        : action.label,
    onPressed: _state.isEmpty || action.loading ? null : action.onPressed,
  );

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final palette = InkPalette.of(context);
    final controller = widget.controller;
    final state = _state;
    final erasing = state.tool == InkTool.eraser;
    return LayoutBuilder(
      builder: (context, bounds) {
        final gaps = AppSpacing.s * widget.actions.length;
        const reserve = AppSizes.toolTrayToolWidth + AppSpacing.l * 2;
        final actionWidth =
            AppSizes.minTouchTarget * (widget.actions.length + 1) + gaps;
        return Semantics(
          container: true,
          label: l10n.inkTools,
          child: AppToolTray(
            pinActions: bounds.maxWidth >= reserve + actionWidth,
            leading: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                AppTrayButton(
                  icon: AppIcons.undo,
                  tooltip: l10n.inkUndo,
                  onPressed: state.canUndo ? controller.undo : null,
                ),
                AppTrayButton(
                  icon: AppIcons.redo,
                  tooltip: l10n.inkRedo,
                  onPressed: state.canRedo ? controller.redo : null,
                ),
              ],
            ),
            tools: [
              for (final entry in InkToolTray._art.entries)
                AppTrayTool(
                  image: entry.value.$1,
                  imageSize: entry.value.$2,
                  label: _toolLabel(entry.key),
                  selected: state.tool == entry.key,
                  onPressed: () => controller.selectTool(entry.key),
                ),
            ],
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final color in InkColor.values)
                  AppColorSwatch(
                    color: palette.resolve(color),
                    selected: !erasing && state.color == color,
                    onTap: () => controller.selectColor(color),
                    label: switch (color) {
                      InkColor.primary => l10n.inkColorDefault,
                      InkColor.blue => l10n.inkColorBlue,
                      InkColor.red => l10n.inkColorRed,
                    },
                  ),
                if (state.stylusDetected) ...[
                  const SizedBox(width: AppSpacing.s),
                  AppChip(
                    label: l10n.inkStylusOnly,
                    selected: state.stylusOnly,
                    onPressed: () =>
                        controller.setStylusOnly(!state.stylusOnly),
                  ),
                ],
              ],
            ),
            actions: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                AppTrayButton(
                  icon: AppIcons.clear,
                  tooltip: l10n.inkClear,
                  onPressed: state.isEmpty ? null : _confirmClear,
                ),
                for (final action in widget.actions) ...[
                  const SizedBox(width: AppSpacing.s),
                  _action(action),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}
