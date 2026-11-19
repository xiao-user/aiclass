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

  final VoidCallback? onBackgroundTap;
  final String? selected;

  final String? focusId;

  final Grade? gradeFilter;
  final Term? termFilter;

  final bool weakOnly;

  final List<String> chain;

  final int chainToken;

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

  static const _dimmedOpacity = 0.28;

  static const _chainMinScale = 0.55;

  static const _segment = Duration(milliseconds: 120);

  @override
  void initState() {
    super.initState();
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
      _reveal.settle(context.motion(AppMotion.normal));
    }
    if (widget.focusId != old.focusId) {
      _fittedFor = null;
    }
    if (!chainChanged &&
        widget.selected != old.selected &&
        widget.selected != null) {
      _revealSelected(widget.selected!);
    }
  }

  static Rect _nodeRect(Offset center) => Rect.fromCenter(
    center: center,
    width: GraphLayout.columnWidth - 2 * GraphLayout.zonePadding,
    height: GraphLayout.rowHeight,
  );

  Rect _visible(Size viewport) {
    const margin = AppSpacing.s;
    return Rect.fromLTRB(
      margin,
      margin,
      math.max(viewport.width - widget.obscuredRight, 2 * margin) - margin,
      viewport.height - margin,
    );
  }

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

  bool _fitChain(Size viewport, Duration duration) {
    if (viewport.isEmpty) return false;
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
        _bounds
          ..content = layout.size
          ..viewport = viewport
          ..obscuredRight = widget.obscuredRight;
        _fit(viewport);
        return HubSwipeLock(
          child: ClipRect(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: widget.onBackgroundTap,
              child: Listener(
                onPointerDown: (_) => _reveal.cancel(),
                child: InteractiveViewer(
                  transformationController: _transform,
                  constrained: false,
                  minScale: _minScale,
                  maxScale: _maxScale,
                  boundaryMargin: const EdgeInsets.all(double.infinity),
                  onInteractionStart: (_) => _reveal.cancel(),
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

  final Animation<double> chainProgress;

  @override
  void paint(Canvas canvas, Size size) {
    final chaining = chain.isNotEmpty;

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
