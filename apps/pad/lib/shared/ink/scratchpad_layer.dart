import 'package:dio/dio.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../design_system/design_system.dart';
import '../../l10n/l10n.dart';
import 'ink_controller.dart';
import 'ink_models.dart';
import 'ink_reading.dart';
import 'ink_surface.dart';
import 'ink_tool_tray.dart';

/// 草稿纸：内容区左下角的悬浮按钮 + 点开的近全屏半透明弹层
/// （docs/product/features/tutor.md「草稿纸」，讲题、练习、复习共用）。
///
/// 包住页面的内容区 [child]：
/// - 按钮在内容区的左下角，离左边、下边各 [margin] 的距离；
/// - 点开后弹层从按钮的位置展开，四边也留 [margin]——就是内容区自己的页边距，所以正好盖住内容区；
///   底色是半透明的纸（题目隐约透出来），上面是笔迹；最下面一行是工具行：「收起」在最左（按钮原来的位置），
///   右边剩下的宽度里居中是手写工具托盘（[InkToolTray]，和「手写提问」共用）。这一行在书写区下面、
///   不盖住书写区——内容底部给按钮留的 `AppSizes.fabClearance` 空位正好放得下它；
/// - 弹层打开时下面的内容不能点、读屏也不读；打开前先收起键盘；不放声音和触感（专注区）；
/// - 笔迹在 [controller] 里：收起、再打开都在。
///
/// 开合由页面持有（[open]、[onOpenChanged]）：旋转、窗口尺寸切换让这一层重建时，开合不丢。
/// [controller] 可以换（拍题讲题页每道题一张纸）：画布按控制器整个换新，[child] 不受影响；
/// 为空时没有草稿纸，按钮和弹层都不出现（拍题讲题页还在识别、还没有哪道题被选中），[child] 照常显示。
/// 内容区底部有会被按钮挡住的东西（列表、对话）时，那里的底部内边距用 `AppSizes.fabClearance`。
///
/// **识别**（docs/product/features/tutor.md「草稿纸识别」）：页面传了 [onRead]，工具行最右边就多一个「识别」，
/// 把草稿读成文字交给页面——这一页有地方放文字（作答框、输入框）才传。点了才识别、才上传；
/// 识别中不能再点；收起、换纸、离开页面会取消；没认出来、出错在这里提示；成功就把结果交给 [onRead]
/// 再收起草稿纸，文字放在哪、提示什么由页面决定。
///
/// **当新题问**（docs/product/features/tutor.md「当新题问」）：页面传了 [onAsk]（讲题页才传），再多一个
/// 「当新题问」：草稿里写的是另一道题，点了把这些笔迹原样交给 [onAsk]（页面带去「手写提问」，识别在那里点）并收起草稿纸。
/// 它不读草稿、不上传，所以不转圈；识别中不可点；笔迹是拷贝给出去的，这张纸上原样留着。
class ScratchpadLayer extends ConsumerStatefulWidget {
  const ScratchpadLayer({
    super.key,
    required this.controller,
    required this.open,
    required this.onOpenChanged,
    required this.margin,
    required this.child,
    this.onRead,
    this.onAsk,
  });

  final InkController? controller;
  final bool open;
  final ValueChanged<bool> onOpenChanged;

  /// 内容区四周的页边距：悬浮按钮和弹层都按它来摆。
  final EdgeInsets margin;

  /// 页面的内容区。
  final Widget child;

  /// 读出草稿的文字后怎么用；为空就没有「识别」。
  final ValueChanged<InkReading>? onRead;

  /// 把现在的笔迹当一道新题去问（页面负责带去「手写提问」）；为空就没有「当新题问」。
  final ValueChanged<List<InkStroke>>? onAsk;

  /// 弹层刚开始展开时的大小（相对完整大小），从左下角的按钮位置长出来。
  static const double _expandFrom = 0.4;

  @override
  ConsumerState<ScratchpadLayer> createState() => _ScratchpadLayerState();
}

class _ScratchpadLayerState extends ConsumerState<ScratchpadLayer>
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

  /// 正在识别的那次请求；收起、换纸、离开页面时取消。
  CancelToken? _reading;

  @override
  void didUpdateWidget(ScratchpadLayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    // 收起了、换了一张纸、页面不再收文字了：正在读的那次作废（结果不能写进别的题的输入处）
    if (!widget.open ||
        oldWidget.controller != widget.controller ||
        widget.onRead == null) {
      _cancelReading();
    }
    if (oldWidget.open == widget.open) return;
    if (widget.open) {
      _controller.animateTo(1, duration: context.motion(AppMotion.normal));
    } else {
      _controller.animateBack(0, duration: context.motion(AppMotion.fast));
    }
  }

  void _cancelReading() {
    final reading = _reading;
    if (reading == null) return;
    _reading = null;
    reading.cancel();
  }

  @override
  void dispose() {
    _cancelReading();
    _curve.dispose();
    _controller.dispose();
    super.dispose();
  }

  void _open() {
    // 弹层盖住了输入框：键盘留着会挡住草稿
    FocusManager.instance.primaryFocus?.unfocus();
    widget.onOpenChanged(true);
  }

  /// 点「识别」：读点下去那一刻的笔迹，文字交给页面，收起草稿纸。没认出来、出错在这里提示；
  /// 取消了（收起、换纸、离开）、没认出来、出错都不交给页面。
  Future<void> _read() async {
    final controller = widget.controller;
    if (controller == null || widget.onRead == null) return;
    if (_reading != null || controller.isEmpty) return;
    final reader = ref.read(inkReaderProvider);
    final cancel = _reading = CancelToken();
    setState(() {});
    InkReading? reading;
    Object? error;
    try {
      reading = await reader.read(controller.strokes, cancel);
    } on Object catch (e) {
      error = e;
    }
    // 取消了（收起、换纸、离开）：这次的结果不要，别动现在的状态
    if (!mounted || cancel.isCancelled || !identical(_reading, cancel)) return;
    setState(() => _reading = null);
    final l10n = context.l10n;
    if (error != null) {
      showAppToast(
        context,
        l10n.errorMessage(error),
        tone: AppTone.hint,
        icon: AppIcons.alert,
      );
      return;
    }
    if (reading == null) {
      showAppToast(
        context,
        l10n.inkReadUnreadable,
        tone: AppTone.hint,
        icon: AppIcons.alert,
      );
      return;
    }
    widget.onRead?.call(reading);
    widget.onOpenChanged(false);
  }

  /// 点「当新题问」：把现在的笔迹交给页面，收起草稿纸；笔迹还留在这张纸上。
  void _ask() {
    final onAsk = widget.onAsk;
    final controller = widget.controller;
    if (onAsk == null || controller == null || controller.isEmpty) return;
    final strokes = controller.strokes;
    widget.onOpenChanged(false);
    onAsk(strokes);
  }

  /// 工具行里作用在草稿上的按钮（「识别」「当新题问」）：草稿空着、正在识别时不可点；
  /// [labelled] 为假时只留图标（名字在提示和读屏里）。[reads] 是读草稿的那个（「识别」），识别时转圈；
  /// 不读草稿的（「当新题问」）不转圈。
  Widget _toolButton(
    BuildContext context,
    InkController controller, {
    required bool labelled,
    bool reads = false,
    required String label,
    required IconData icon,
    required VoidCallback onTap,
  }) {
    final l10n = context.l10n;
    final busy = reads && _reading != null;
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final onPressed = _reading != null || controller.isEmpty ? null : onTap;
        if (!labelled) {
          return AppIconButton(
            kind: AppIconButtonKind.tonal,
            icon: icon,
            tooltip: busy ? l10n.inkReadBusy : label,
            onPressed: onPressed,
          );
        }
        // 转圈时按钮里的字是透明的，读屏只会念「加载中」：换成说清楚在做什么的一句
        return Semantics(
          container: busy,
          button: busy,
          enabled: busy ? false : null,
          label: busy ? l10n.inkReadBusy : null,
          excludeSemantics: busy,
          child: AppButton.secondary(
            label: label,
            icon: icon,
            loading: busy,
            onPressed: onPressed,
          ),
        );
      },
    );
  }

  /// 弹层最下面的工具行：「收起」在左下角（悬浮按钮原来的位置，收起就在手指刚点过的地方），
  /// 工具托盘在剩下的宽度里居中，读草稿、用草稿的按钮在最右边。
  ///
  /// 托盘自己就有 528 dp 宽（检测到手写笔还要多一个开关），和两个带字的按钮挤一行放不下。
  /// 所以窗口不到横屏宽度（[WindowSizeClass.expanded]）又有两个按钮时，按钮另起一行，在托盘上面、靠右：
  /// 一整行都是它们，放得下字（再窄放不下 [Wrap] 会折行，不会溢出）。横屏里按钮和托盘一行；
  /// 窄窗（compact）一律只留图标。
  Widget _toolRow(BuildContext context, InkController controller) {
    final l10n = context.l10n;
    final windowSize = context.windowSize;
    final actions = [widget.onRead, widget.onAsk].nonNulls.length;
    final stacked = actions > 1 && !windowSize.atLeastExpanded;
    final labelled = windowSize.atLeastMedium;

    final collapse = AppButton.text(
      label: l10n.commonCollapse,
      icon: AppIcons.expandMore,
      onPressed: () => widget.onOpenChanged(false),
    );
    final tray = Expanded(
      child: Padding(
        // 托盘被挤窄时也不贴着两边的按钮
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
        child: Center(
          child: InkToolTray(
            key: ObjectKey(controller),
            controller: controller,
          ),
        ),
      ),
    );
    final buttons = Wrap(
      alignment: WrapAlignment.end,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: AppSpacing.s,
      runSpacing: AppSpacing.s,
      children: [
        if (widget.onRead != null)
          _toolButton(
            context,
            controller,
            labelled: labelled,
            reads: true,
            label: l10n.inkRead,
            icon: AppIcons.scanDocument,
            onTap: _read,
          ),
        if (widget.onAsk != null)
          _toolButton(
            context,
            controller,
            labelled: labelled,
            label: l10n.inkAskNew,
            icon: AppIcons.help,
            onTap: _ask,
          ),
      ],
    );
    return Padding(
      padding: const EdgeInsets.all(AppSpacing.s),
      child: stacked
          ? Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                buttons,
                const SizedBox(height: AppSpacing.s),
                Row(children: [collapse, tray]),
              ],
            )
          : Row(children: [collapse, tray, buttons]),
    );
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
                  _toolRow(context, controller),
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
