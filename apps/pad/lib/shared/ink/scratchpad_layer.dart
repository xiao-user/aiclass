import 'package:flutter/widgets.dart';

import '../../design_system/design_system.dart';
import '../../l10n/l10n.dart';
import 'ink_controller.dart';
import 'ink_surface.dart';
import 'ink_toolbar.dart';

/// 草稿纸：内容区左下角的悬浮按钮 + 点开的近全屏半透明弹层
/// （docs/product/features/tutor.md「草稿纸」，讲题、练习、复习共用）。
///
/// 包住页面的内容区 [child]：
/// - 按钮在内容区的左下角，离左边、下边各 [margin] 的距离；
/// - 点开后弹层从按钮的位置展开，四边也留 [margin]——就是内容区自己的页边距，所以正好盖住内容区；
///   底色是半透明的纸（题目隐约透出来），上面是网格和笔迹；工具栏（「收起」在最左，右边是笔色、橡皮、
///   撤销、重做、清空）在弹层的左下角，就是按钮原来的位置——内容底部给这个角落留了空，所以不盖住题目；
/// - 弹层打开时下面的内容不能点、读屏也不读；打开前先收起键盘；不放声音和触感（专注区）；
/// - 笔迹在 [controller] 里：收起、再打开都在。
///
/// 开合由页面持有（[open]、[onOpenChanged]）：旋转、窗口尺寸切换让这一层重建时，开合不丢。
/// [controller] 可以换（拍题讲题页每道题一张纸）：画布按控制器整个换新，[child] 不受影响；
/// 为空时没有草稿纸，按钮和弹层都不出现（拍题讲题页还在识别、还没有哪道题被选中），[child] 照常显示。
/// 内容区底部有会被按钮挡住的东西（列表、对话）时，那里的底部内边距用 `AppSizes.fabClearance`。
class ScratchpadLayer extends StatefulWidget {
  const ScratchpadLayer({
    super.key,
    required this.controller,
    required this.open,
    required this.onOpenChanged,
    required this.margin,
    required this.child,
  });

  final InkController? controller;
  final bool open;
  final ValueChanged<bool> onOpenChanged;

  /// 内容区四周的页边距：悬浮按钮和弹层都按它来摆。
  final EdgeInsets margin;

  /// 页面的内容区。
  final Widget child;

  /// 弹层刚开始展开时的大小（相对完整大小），从左下角的按钮位置长出来。
  static const double _expandFrom = 0.4;

  @override
  State<ScratchpadLayer> createState() => _ScratchpadLayerState();
}

class _ScratchpadLayerState extends State<ScratchpadLayer>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    value: widget.open ? 1 : 0,
  );
  late final CurvedAnimation _curve = CurvedAnimation(
    parent: _controller,
    curve: AppMotion.enter,
    reverseCurve: AppMotion.exit,
  );

  @override
  void didUpdateWidget(ScratchpadLayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.open == widget.open) return;
    if (widget.open) {
      _controller.animateTo(1, duration: context.motion(AppMotion.normal));
    } else {
      _controller.animateBack(0, duration: context.motion(AppMotion.fast));
    }
  }

  @override
  void dispose() {
    _curve.dispose();
    _controller.dispose();
    super.dispose();
  }

  void _open() {
    // 弹层盖住了输入框：键盘留着会挡住草稿
    FocusManager.instance.primaryFocus?.unfocus();
    widget.onOpenChanged(true);
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    // 没有草稿纸时按钮和弹层都不出现，内容的位置不变（不会因为纸出现而重建）
    final open = widget.open && controller != null;
    final l10n = context.l10n;
    final margin = widget.margin;

    // 弹层本身只建一次，动画只改它的大小和透明度
    final panel = controller == null
        ? null
        : Semantics(
            container: true,
            explicitChildNodes: true,
            label: l10n.inkScratchpad,
            child: AppFloatingPanel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // 底色是弹层自己的半透明纸，画布只画笔迹
                  Expanded(
                    // 换了一张纸（拍题讲题页切题）时，画布和工具栏整个换新
                    child: InkSurface(
                      key: ObjectKey(controller),
                      controller: controller,
                      showPaper: false,
                      showGrid: false,
                    ),
                  ),
                  const AppDivider(),
                  // 工具栏在左下角：悬浮按钮原来的位置，收起就在手指刚点过的地方
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.s,
                      AppSpacing.xs,
                      AppSpacing.l,
                      AppSpacing.s,
                    ),
                    child: Row(
                      children: [
                        AppButton.text(
                          label: l10n.commonCollapse,
                          icon: AppIcons.expandMore,
                          onPressed: () => widget.onOpenChanged(false),
                        ),
                        const SizedBox(width: AppSpacing.s),
                        Expanded(
                          child: InkToolbar(
                            key: ObjectKey(controller),
                            controller: controller,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );

    return Stack(
      children: [
        Positioned.fill(
          child: IgnorePointer(
            ignoring: open,
            child: ExcludeSemantics(excluding: open, child: widget.child),
          ),
        ),
        if (panel != null)
          Positioned.fill(
            child: AnimatedBuilder(
              animation: _curve,
              child: panel,
              builder: (context, panel) {
                final t = _curve.value;
                return Stack(
                  fit: StackFit.expand,
                  children: [
                    if (t < 1)
                      Positioned(
                        left: margin.left,
                        bottom: margin.bottom,
                        child: IgnorePointer(
                          ignoring: open,
                          child: ExcludeSemantics(
                            excluding: open,
                            child: Opacity(
                              opacity: 1 - t,
                              child: AppFab.quiet(
                                elevated: false,
                                icon: AppIcons.handwrite,
                                label: l10n.inkScratchpad,
                                onPressed: _open,
                              ),
                            ),
                          ),
                        ),
                      ),
                    if (t > 0)
                      Positioned.fill(
                        child: Padding(
                          padding: margin,
                          child: IgnorePointer(
                            ignoring: !open,
                            child: Opacity(
                              opacity: t,
                              child: Transform.scale(
                                scale:
                                    ScratchpadLayer._expandFrom +
                                    (1 - ScratchpadLayer._expandFrom) * t,
                                alignment: Alignment.bottomLeft,
                                child: panel,
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
          ),
      ],
    );
  }
}
