import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../../../../design_system/design_system.dart';
import '../../../../l10n/l10n.dart';
import '../../../../shared/domain/enums.dart';
import '../../../../shared/domain/knowledge_point.dart';
import '../../../learning/learning.dart';
import '../graph_labels.dart';
import 'graph_flow_layer.dart';
import 'graph_link.dart';
import 'map_bounds.dart';
import 'map_reveal.dart';

/// 知识图谱的地图：按学期分列，章区、前置连线、圆形节点（外环 = 掌握度，颜色 + 图标 = 状态）。
///
/// 双指缩放、单指拖动；选中一个点，它的前置连线加粗染成品牌色，后继变淡，其余淡出；
/// 「找卡点」时补学链上的连线依次点亮（一次性），镜头缩放并平移到整条链。
/// 连线只画传递约简后的边（[GraphLayout.displayEdges]）。
class GraphMap extends StatefulWidget {
  const GraphMap({
    super.key,
    required this.layout,
    required this.points,
    required this.snapshot,
    required this.nameOf,
    required this.onSelect,
    this.onBackgroundTap,
    this.selected,
    this.focusId,
    this.gradeFilter,
    this.termFilter,
    this.weakOnly = false,
    this.chain = const [],
    this.chainToken = 0,
    this.obscuredRight = 0,
  });

  final GraphLayout layout;
  final Map<String, KnowledgePoint> points;
  final LearningSnapshot? snapshot;
  final String Function(String id) nameOf;
  final ValueChanged<String> onSelect;

  /// 点在空白处（取消选中）。
  final VoidCallback? onBackgroundTap;
  final String? selected;

  /// 初始与练习返回定位；不改变节点选择交互。
  final String? focusId;

  /// 只高亮这个年级（其他淡出）；null 是全部。
  final Grade? gradeFilter;
  final Term? termFilter;

  /// 只高亮薄弱的点（学习中、卡点、该复习）。
  final bool weakOnly;

  /// 补学链（从最弱的前置到目标）；空表示没有。
  final List<String> chain;

  /// 每次「找卡点」加一，让补学链的连线重新依次点亮。
  final int chainToken;

  /// 右边被前层的详情面板盖住的宽度：选中的节点落在这一段里，画布会自动平移把它带出来。
  final double obscuredRight;

  @override
  State<GraphMap> createState() => _GraphMapState();
}

class _GraphMapState extends State<GraphMap> with TickerProviderStateMixin {
  final _transform = TransformationController();
  late final MapBounds _bounds = MapBounds(transform: _transform);
  late final AnimationController _chain = AnimationController(vsync: this);
  late final MapReveal _reveal = MapReveal(
    vsync: this,
    transform: _transform,
    bounds: _bounds,
  );
  Size? _fittedFor;

  /// 连线的几何随布局算一次（布局换了才重建）：重画只是 drawPath。
  GraphLinkShapes? _shapes;
  GraphLayout? _shapesFor;

  GraphLinkShapes _shapesOf(GraphLayout layout) {
    if (!identical(_shapesFor, layout)) {
      _shapesFor = layout;
      _shapes = GraphLinkShapes(layout.displayEdges, (edge) {
        final a = layout.positions[edge.from];
        final b = layout.positions[edge.to];
        return a == null || b == null ? null : GraphLayout.curveOf(a, b);
      });
    }
    return _shapes!;
  }

  static const _minScale = 0.35;
  static const _maxScale = 3.0;

  /// 变淡的节点画成这个不透明度（在绘制时乘进去，不用离屏层）。
  static const _dimmedOpacity = 0.28;

  /// 镜头把补学链放进视野时缩放的下限：再小节点上的字就看不清了，放不下就从链的起点看起。
  static const _chainMinScale = 0.55;

  /// 补学链每一段连线点亮的时间。
  static const _segment = Duration(milliseconds: 120);

  @override
  void initState() {
    super.initState();
    // 从「展开细则」切过来找卡点时，这张图是新建的：补学链的点亮动画等第一帧
    if (widget.chain.length > 1) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _playChain();
      });
    }
  }

  @override
  void didUpdateWidget(GraphMap old) {
    super.didUpdateWidget(old);
    _bounds.obscuredRight = widget.obscuredRight;
    final chainChanged =
        widget.chainToken != old.chainToken && widget.chain.length > 1;
    if (chainChanged) {
      _playChain();
      _fitChain(_bounds.viewport, context.motion(AppMotion.slow));
    }
    if (widget.obscuredRight < old.obscuredRight) {
      // 面板收起：它多放行的那一段没了，画布平滑回到范围里
      _reveal.settle(context.motion(AppMotion.normal));
    }
    if (widget.focusId != old.focusId) {
      _fittedFor = null;
    }
    // 补学链的镜头已经把链的起点（被选中的那个）放进了视野，不再另外平移
    if (!chainChanged &&
        widget.selected != old.selected &&
        widget.selected != null) {
      _revealSelected(widget.selected!);
    }
  }

  /// 节点占的地方：圆环、名字和左右各留的一点空。
  static Rect _nodeRect(Offset center) => Rect.fromCenter(
    center: center,
    width: GraphLayout.columnWidth - 2 * GraphLayout.zonePadding,
    height: GraphLayout.rowHeight,
  );

  /// 视口里没被前层详情面板盖住的那一块。
  Rect _visible(Size viewport) {
    const margin = AppSpacing.s;
    return Rect.fromLTRB(
      margin,
      margin,
      math.max(viewport.width - widget.obscuredRight, 2 * margin) - margin,
      viewport.height - margin,
    );
  }

  /// 选中的节点如果在前层面板底下（或视口外），把画布平移到它露出来。
  void _revealSelected(String id) {
    final center = widget.layout.positions[id];
    final viewport = _bounds.viewport;
    if (center == null || viewport.isEmpty) return;
    _reveal.reveal(
      node: _nodeRect(center),
      visible: _visible(viewport),
      duration: context.motion(AppMotion.normal),
    );
  }

  /// 镜头缩放并平移到整条补学链（[duration] 为零就直接到位）。放不下就左上对齐，链的起点（最弱的前置）一定看得见。
  /// 返回链上有没有能定位的节点。
  bool _fitChain(Size viewport, Duration duration) {
    if (viewport.isEmpty) return false;
    // 要看全的是画出来的整条路径：补学清单上的章，加上中间走过的（健康的）章
    final shown = {
      ...widget.chain,
      for (final edge in widget.layout.remedialEdges(widget.chain)) ...[
        edge.from,
        edge.to,
      ],
    };
    Rect? region;
    Rect? first;
    for (final id in shown) {
      final center = widget.layout.positions[id];
      if (center == null) continue;
      final rect = _nodeRect(center);
      region = region?.expandToInclude(rect) ?? rect;
      if (id == widget.chain.first) first = rect;
    }
    if (region == null) return false;
    _reveal.fit(
      region: region.inflate(AppSpacing.m),
      visible: _visible(viewport),
      duration: duration,
      minScale: _chainMinScale,
      maxScale: 1,
      keep: first,
    );
    return true;
  }

  void _playChain() {
    final segments = widget.layout.remedialEdges(widget.chain).length;
    if (segments == 0 || context.reduceMotion) {
      _chain.value = 1;
      return;
    }
    _chain
      ..duration = _segment * segments
      ..forward(from: 0);
  }

  @override
  void dispose() {
    _reveal.dispose();
    _bounds.dispose();
    _chain.dispose();
    _transform.dispose();
    super.dispose();
  }

  /// 第一次、以及窗口大小变了：缩到刚好放下整张图（最多放大到 1 倍），居中。
  void _fit(Size viewport) {
    if (_fittedFor == viewport) return;
    _fittedFor = viewport;
    _reveal.cancel();
    final size = widget.layout.size;
    if (size.isEmpty || viewport.isEmpty) return;
    if (widget.chain.length > 1 && _fitChain(viewport, Duration.zero)) return;
    var scope = Offset.zero & size;
    final focus = widget.points[widget.focusId];
    if (focus != null) {
      final ids = {focus.id, ...focus.prerequisiteIds};
      Rect? region;
      for (final id in ids) {
        final center = widget.layout.positions[id];
        if (center == null) continue;
        final rect = Rect.fromCenter(
          center: center,
          width: GraphLayout.columnWidth,
          height: GraphLayout.rowHeight,
        );
        region = region?.expandToInclude(rect) ?? rect;
      }
      if (region != null) scope = region.inflate(AppSpacing.l);
    }
    final scale = math
        .min(viewport.width / scope.width, viewport.height / scope.height)
        .clamp(_minScale, 1.0);
    final dx = viewport.width / 2 - scope.center.dx * scale;
    final dy = viewport.height / 2 - scope.center.dy * scale;
    _transform.value = Matrix4.identity()
      ..translateByDouble(dx, dy, 0, 1)
      ..scaleByDouble(scale, scale, 1, 1);
  }

  @override
  Widget build(BuildContext context) {
    final layout = widget.layout;
    final snapshot = widget.snapshot;
    final selected = widget.selected;
    final graph = snapshot?.graph;

    final upstream = <String>{};
    final downstream = <String>{};
    if (selected != null && graph != null) {
      upstream
        ..add(selected)
        ..addAll(graph.ancestors(selected));
      downstream.addAll(graph.descendants(selected));
    }
    final chainEdges = layout.remedialEdges(widget.chain);
    final chainSet = {
      ...widget.chain,
      for (final edge in chainEdges) ...[edge.from, edge.to],
    };

    // 补学链、选中的节点优先：它们的上下游最需要看清（要补的前置往往在低年级），不能被年级 / 学期 / 薄弱点筛选压暗
    bool dimmed(KnowledgePoint p) {
      if (chainSet.isNotEmpty) return !chainSet.contains(p.id);
      if (selected != null) {
        return !upstream.contains(p.id) && !downstream.contains(p.id);
      }
      if (widget.termFilter != null && p.term != widget.termFilter) {
        return true;
      }
      if (widget.gradeFilter != null && p.grade != widget.gradeFilter) {
        return true;
      }
      if (widget.weakOnly) {
        final status = snapshot?.statusOf(p.id) ?? KpStatus.notStarted;
        return status != KpStatus.learning &&
            status != KpStatus.stuck &&
            status != KpStatus.dueReview;
      }
      return false;
    }

    final tone = context.tone;
    final edgeColors = _EdgeColors(
      normal: HubPalette.graphLink,
      up: HubPalette.graphLinkSelected,
      down: HubPalette.graphLinkDownstream,
      chain: tone(AppTone.corrective).accent,
    );

    final children = <Widget>[
      for (final zone in layout.zones) _Zone(zone: zone),
      Positioned.fill(
        child: IgnorePointer(
          // 连线自成一层：补学链点亮时只重画它，节点不跟着重画；平移时整层不重画
          child: RepaintBoundary(
            child: CustomPaint(
              painter: _EdgesPainter(
                layout: layout,
                shapes: _shapesOf(layout),
                colors: edgeColors,
                selected: selected,
                upstream: upstream,
                downstream: downstream,
                chain: chainEdges,
                chainProgress: _chain,
              ),
            ),
          ),
        ),
      ),
      if (selected != null)
        Positioned.fill(
          child: GraphFlowLayer(
            targets: {selected},
            curves: [
              for (final edge in layout.displayEdges)
                if (upstream.contains(edge.from) &&
                    upstream.contains(edge.to) &&
                    layout.positions.containsKey(edge.from) &&
                    layout.positions.containsKey(edge.to))
                  GraphFlowCurve(
                    edge.from,
                    edge.to,
                    GraphLayout.curveOf(
                      layout.positions[edge.from]!,
                      layout.positions[edge.to]!,
                    ),
                  ),
            ],
          ),
        ),
      for (final entry in layout.positions.entries)
        if (widget.points[entry.key] case final point?)
          _positionedNode(
            point: point,
            center: entry.value,
            snapshot: snapshot,
            dimmed: dimmed(point),
            selected: selected == point.id,
            inChain: chainSet.contains(point.id),
          ),
      for (final column in layout.columns)
        Positioned(
          left: column.bounds.left,
          top: 0,
          width: column.bounds.width,
          height: GraphLayout.headerHeight,
          child: Center(
            child: Text(
              context.l10n.graphGradeColumn(
                context.l10n.gradeLabel(column.grade),
                column.term == Term.upper
                    ? context.l10n.practiceTermUp
                    : context.l10n.practiceTermDown,
              ),
              style: context.textStyles.titleMedium,
            ),
          ),
        ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final viewport = constraints.biggest;
        // 平移缩放的范围要在适配之前就位：适配出来的矩阵也要过一遍它
        _bounds
          ..content = layout.size
          ..viewport = viewport
          ..obscuredRight = widget.obscuredRight;
        _fit(viewport);
        // 在画布上横向拖动是平移地图：这几根手指不参与五个枢纽页的翻页
        return HubSwipeLock(
          child: ClipRect(
            // 点击属于固定视口；节点自己的点击识别器优先，平移缩放仍由 viewer 处理。
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: widget.onBackgroundTap,
              child: Listener(
                // 必须在按下时停镜头，不能等拖动被识别后才停。
                onPointerDown: (_) => _reveal.cancel(),
                child: InteractiveViewer(
                  transformationController: _transform,
                  constrained: false,
                  minScale: _minScale,
                  maxScale: _maxScale,
                  // 范围由 MapBounds 管：自带的边界在视口比它还大时会把平移强行设成 0（地图弹到左上角）
                  boundaryMargin: const EdgeInsets.all(double.infinity),
                  onInteractionStart: (_) => _reveal.cancel(),
                  // 整张地图一层：平移只动这一层的变换，不重画 31 个节点和连线（规则 8）
                  child: RepaintBoundary(
                    child: SizedBox(
                      width: layout.size.width,
                      height: layout.size.height,
                      child: Stack(clipBehavior: Clip.none, children: children),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _positionedNode({
    required KnowledgePoint point,
    required Offset center,
    required LearningSnapshot? snapshot,
    required bool dimmed,
    required bool selected,
    required bool inChain,
  }) {
    const width = GraphLayout.columnWidth - 2 * GraphLayout.zonePadding;
    final status = snapshot?.statusOf(point.id) ?? KpStatus.notStarted;
    final mastery = snapshot?.masteryOf(point.id);
    return Positioned(
      // 流光层增删时，动画状态跟随知识点，不能按 Stack 中的序号复用。
      key: ValueKey(point.id),
      left: center.dx - width / 2,
      top: center.dy - GraphLayout.nodeDiameter / 2 - AppSizes.graphOrbHalo,
      width: width,
      child: _Node(
        name: widget.nameOf(point.id),
        status: status,
        mastery: mastery,
        opacity: dimmed ? _dimmedOpacity : 1,
        selected: selected,
        highlighted: inChain,
        onTap: () => widget.onSelect(point.id),
      ),
    );
  }
}

class _Zone extends StatelessWidget {
  const _Zone({required this.zone});

  final GraphZone zone;

  @override
  Widget build(BuildContext context) {
    return Positioned.fromRect(
      rect: zone.bounds,
      child: DecoratedBox(
        // 图谱是枢纽页：章块是半透明的玻璃，画在靛蓝的背景上
        decoration: const ShapeDecoration(
          color: HubPalette.glassFill,
          shape: AppShapes.card,
        ),
        child: Align(
          alignment: Alignment.topCenter,
          child: Padding(
            padding: const EdgeInsets.only(top: AppSpacing.s),
            child: Text(
              chapterTitleOf(zone.chapter),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: context.textStyles.labelMedium?.copyWith(
                color: HubPalette.onHubMuted,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 一个节点：圆环（外环 = 掌握度，里面是状态图标）+ 名字。
class _Node extends StatelessWidget {
  const _Node({
    required this.name,
    required this.status,
    required this.mastery,
    required this.opacity,
    required this.selected,
    required this.highlighted,
    required this.onTap,
  });

  final String name;
  final KpStatus status;
  final double? mastery;

  /// 整个节点的不透明度（变淡的节点小于 1）：球、名称底和名称字各自乘进颜色，没有离屏层。
  final double opacity;
  final bool selected;
  final bool highlighted;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    void tap() {
      context.feedback.fire(FeedbackEvent.select);
      onTap();
    }

    final ring = HubGraphOrb(
      diameter: GraphLayout.nodeDiameter,
      tone: status.tone,
      hue: status == KpStatus.notStarted ? null : status.hue,
      selected: selected,
      highlighted: highlighted,
      showProgress: true,
      progress: mastery,
      opacity: opacity,
    );

    return Semantics(
      button: true,
      selected: selected,
      label: l10n.graphNodeSemantics(name, status, mastery),
      excludeSemantics: true,
      onTap: tap,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: tap,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ring,
            const SizedBox(height: AppSpacing.xs),
            DecoratedBox(
              // 同列前置线经过名称下方，用不透明薄底保住文字可读性。
              decoration: ShapeDecoration(
                color: HubPalette.backdropBottom.dimmed(opacity),
                shape: AppShapes.card,
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
                child: Text(
                  name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: context.textStyles.labelMedium?.copyWith(
                    color: HubPalette.onHub.dimmed(opacity),
                    fontWeight: selected ? FontWeight.w700 : null,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _EdgeColors {
  const _EdgeColors({
    required this.normal,
    required this.up,
    required this.down,
    required this.chain,
  });

  final Color normal;
  final Color up;
  final Color down;
  final Color chain;
}

class _EdgesPainter extends CustomPainter {
  _EdgesPainter({
    required this.layout,
    required this.shapes,
    required this.colors,
    required this.selected,
    required this.upstream,
    required this.downstream,
    required this.chain,
    required this.chainProgress,
  }) : super(repaint: chainProgress);

  final GraphLayout layout;
  final GraphLinkShapes shapes;
  final _EdgeColors colors;
  final String? selected;

  final Set<String> upstream;
  final Set<String> downstream;
  final List<GraphEdge> chain;

  /// 补学链的点亮进度（0～1）。它是重画的触发源：动画走的时候只重画这一层，不重建界面。
  final Animation<double> chainProgress;

  @override
  void paint(Canvas canvas, Size size) {
    final chaining = chain.isNotEmpty;

    // 先画淡的，再画普通的，最后画高亮的，高亮的压在上面
    final faded = <GraphLinkShape>[];
    final normal = <GraphLinkShape>[];
    final up = <GraphLinkShape>[];
    final down = <GraphLinkShape>[];
    for (final edge in layout.displayEdges) {
      final shape = shapes[edge];
      if (shape == null) continue;
      if (chaining) {
        faded.add(shape);
      } else if (selected == null) {
        normal.add(shape);
      } else if (upstream.contains(edge.from) && upstream.contains(edge.to)) {
        up.add(shape);
      } else if (edge.from == selected ||
          (downstream.contains(edge.from) && downstream.contains(edge.to))) {
        down.add(shape);
      } else {
        faded.add(shape);
      }
    }

    drawGraphLinks(
      canvas,
      faded,
      colors.normal,
      width: AppSizes.graphLinkFadedWidth,
      opacity: 0.16,
    );
    drawGraphLinks(
      canvas,
      normal,
      colors.normal,
      width: AppSizes.graphLinkWidth,
      opacity: 0.48,
    );
    drawGraphLinks(
      canvas,
      down,
      colors.down,
      width: AppSizes.graphLinkDownstreamWidth,
      opacity: 0.5,
    );
    drawGraphLinks(
      canvas,
      up,
      colors.up,
      width: AppSizes.graphLinkSelectedWidth,
    );

    if (chaining) {
      final segments = chain.length;
      final progress = chainProgress.value;
      for (var i = 0; i < segments; i++) {
        final t = (progress * segments - i).clamp(0.0, 1.0);
        if (t <= 0) continue;
        shapes[chain[i]]?.draw(
          canvas,
          colors.chain,
          width: AppSizes.graphLinkChainWidth,
          progress: t,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_EdgesPainter old) =>
      old.selected != selected ||
      !identical(old.layout, layout) ||
      !identical(old.shapes, shapes) ||
      !listEquals(old.chain, chain) ||
      !setEquals(old.upstream, upstream) ||
      !setEquals(old.downstream, downstream) ||
      old.colors.normal != colors.normal ||
      old.colors.up != colors.up ||
      old.colors.down != colors.down ||
      old.colors.chain != colors.chain;
}
