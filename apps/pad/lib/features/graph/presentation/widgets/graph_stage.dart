import 'package:flutter/widgets.dart';

import '../../../../design_system/design_system.dart';

/// 图谱的知识节点区：一整块深色玻璃，里面分前后两个图层（docs/product/06-hub-style.md 第 4.3 节）。
///
/// - **后层** [canvas]：节点画布（地图或列表），铺满整个区域；
/// - **前层** [panel]：详情面板，叠在画布上面靠右，选中知识点后从右边滑入，取消选中时滑出。
///   它不占画布的宽度，所以选中前后画布不会重排（缩放和平移都保留）。
///
/// 前层盖住了选中的节点怎么办由画布负责：画布拿到 [obscuredRight]，自己平移把节点带到面板左边。
class GraphNodeArea extends StatefulWidget {
  const GraphNodeArea({
    super.key,
    required this.canvas,
    this.panel,
    this.legend,
  });

  /// 后层：地图或列表。
  final Widget canvas;

  /// 前层：详情面板；null 表示没有选中，不显示。
  final Widget? panel;
  final Widget? legend;

  /// 面板离节点区边缘的距离（上、下、右）。
  static const double panelInset = AppSpacing.m;

  /// 面板在节点区右边盖住的宽度（面板 + 两边的留白）：画布据此把选中的节点带到面板左边。
  static const double obscuredRight = AppSizes.graphPanelWidth + 2 * panelInset;

  @override
  State<GraphNodeArea> createState() => _GraphNodeAreaState();
}

class _GraphNodeAreaState extends State<GraphNodeArea>
    with SingleTickerProviderStateMixin {
  late final AnimationController _slide = AnimationController(vsync: this);
  late final CurvedAnimation _curved = CurvedAnimation(
    parent: _slide,
    curve: AppSprings.snappy.curve,
    reverseCurve: AppMotion.exit,
  );

  /// 正在显示的面板内容：滑出的这段时间里 [GraphNodeArea.panel] 已经是 null，内容还得留着。
  Widget? _held;

  @override
  void initState() {
    super.initState();
    _held = widget.panel;
    _slide.value = widget.panel == null ? 0 : 1;
    _slide.addStatusListener((status) {
      if (status == AnimationStatus.dismissed && mounted) {
        setState(() => _held = null);
      }
    });
  }

  @override
  void didUpdateWidget(GraphNodeArea old) {
    super.didUpdateWidget(old);
    final panel = widget.panel;
    if (panel != null) _held = panel;
    if (panel != null && old.panel == null) {
      _slide.duration = context.springDuration(AppSprings.snappy);
      _slide.forward();
    } else if (panel == null && old.panel != null) {
      _slide.reverseDuration = context.motion(AppMotion.fast);
      _slide.reverse();
    }
  }

  @override
  void dispose() {
    _curved.dispose();
    _slide.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final held = _held;
    return HubPanel(
      style: HubPanelStyle.deep,
      child: Stack(
        children: [
          const Positioned.fill(child: HubGraphStars()),
          Positioned.fill(child: widget.canvas),
          if (widget.legend case final legend?)
            PositionedDirectional(
              start: GraphNodeArea.panelInset,
              // 为右侧详情保留空间，图例始终固定在左下。
              end: context.windowSize.atLeastExpanded
                  ? GraphNodeArea.obscuredRight
                  : GraphNodeArea.panelInset,
              bottom: GraphNodeArea.panelInset,
              child: Align(
                alignment: AlignmentDirectional.bottomStart,
                child: IgnorePointer(child: legend),
              ),
            ),
          if (held != null)
            PositionedDirectional(
              top: GraphNodeArea.panelInset,
              bottom: GraphNodeArea.panelInset,
              end: GraphNodeArea.panelInset,
              width: AppSizes.graphPanelWidth,
              child: AnimatedBuilder(
                animation: _curved,
                // 滑出的时候面板里的按钮不能再点
                child: IgnorePointer(
                  ignoring: widget.panel == null,
                  // 面板自成一层：滑动的每一帧只挪这一层，不重画面板里的内容
                  child: RepaintBoundary(
                    child: HubPanel(style: HubPanelStyle.overlay, child: held),
                  ),
                ),
                // 从节点区的右边外面滑进来（多出的一截被节点区的圆角裁掉）；只位移不渐变——
                // 渐变要整块面板开一层离屏（docs/tech/performance.md 规则 4）
                builder: (context, child) => FractionalTranslation(
                  translation: Offset((1 - _curved.value) * 1.1, 0),
                  child: child,
                ),
              ),
            ),
        ],
      ),
    );
  }
}
