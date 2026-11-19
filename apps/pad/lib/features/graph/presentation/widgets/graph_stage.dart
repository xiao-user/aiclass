import 'package:flutter/widgets.dart';

import '../../../../design_system/design_system.dart';

class GraphNodeArea extends StatefulWidget {
  const GraphNodeArea({
    super.key,
    required this.canvas,
    this.panel,
    this.legend,
  });

  final Widget canvas;

  final Widget? panel;
  final Widget? legend;

  static const double panelInset = AppSpacing.m;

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
                child: IgnorePointer(
                  ignoring: widget.panel == null,
                  child: RepaintBoundary(
                    child: HubPanel(style: HubPanelStyle.overlay, child: held),
                  ),
                ),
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
