import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../../../../design_system/design_system.dart';
import '../../../../l10n/l10n.dart';
import '../../../../shared/domain/enums.dart';
import '../../../../shared/domain/knowledge_point.dart';
import '../../../learning/learning.dart';
import '../graph_labels.dart';
import 'map_bounds.dart';
import 'map_reveal.dart';

/// 知识图谱的地图：按学期分列，章区、前置连线、圆形节点（外环 = 掌握度，颜色 + 图标 = 状态）。
///
/// 双指缩放、单指拖动；选中一个点，它的前置连线加粗染成品牌色，后继变淡，其余淡出；
/// 「找卡点」时补学链上的连线依次点亮（一次性）。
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

  static const _minScale = 0.35;
  static const _maxScale = 3.0;

  /// 补学链每一段连线点亮的时间。
  static const _segment = Duration(milliseconds: 120);

  @override
  void didUpdateWidget(GraphMap old) {
    super.didUpdateWidget(old);
    _bounds.obscuredRight = widget.obscuredRight;
    if (widget.chainToken != old.chainToken && widget.chain.length > 1) {
      _playChain();
    }
    if (widget.obscuredRight < old.obscuredRight) {
      // 面板收起：它多放行的那一段没了，画布平滑回到范围里
      _reveal.settle(context.motion(AppMotion.normal));
    }
    if (widget.focusId != old.focusId) {
      _fittedFor = null;
    }
    if (widget.selected != old.selected && widget.selected != null) {
      _revealSelected(widget.selected!);
    }
  }

  /// 选中的节点如果在前层面板底下（或视口外），把画布平移到它露出来。
  void _revealSelected(String id) {
    final center = widget.layout.positions[id];
    final viewport = _bounds.viewport;
    if (center == null || viewport.isEmpty) return;
    const margin = AppSpacing.s;
    final visible = Rect.fromLTRB(
      margin,
      margin,
      math.max(viewport.width - widget.obscuredRight, 2 * margin) - margin,
      viewport.height - margin,
    );
    _reveal.reveal(
      node: Rect.fromCenter(
        center: center,
        width: GraphLayout.columnWidth - 2 * GraphLayout.zonePadding,
        height: GraphLayout.rowHeight,
      ),
      visible: visible,
      duration: context.motion(AppMotion.normal),
    );
  }

  void _playChain() {
    final segments = widget.chain.length - 1;
    if (context.reduceMotion) {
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
    final chainSet = widget.chain.toSet();

    bool dimmed(KnowledgePoint p) {
      if (selected == null &&
          widget.termFilter != null &&
          p.term != widget.termFilter) {
        return true;
      }
      if (widget.gradeFilter != null && p.grade != widget.gradeFilter) {
        return true;
      }
      if (widget.weakOnly) {
        final status = snapshot?.statusOf(p.id) ?? KpStatus.notStarted;
        if (status != KpStatus.learning &&
            status != KpStatus.stuck &&
            status != KpStatus.dueReview) {
          return true;
        }
      }
      if (chainSet.isNotEmpty) return !chainSet.contains(p.id);
      if (selected != null) {
        return !upstream.contains(p.id) && !downstream.contains(p.id);
      }
      return false;
    }

    final tone = context.tone;
    final edgeColors = _EdgeColors(
      normal: context.colors.outline,
      up: context.colors.primary,
      down: context.colors.onSurfaceVariant,
      chain: tone(AppTone.corrective).accent,
    );

    final children = <Widget>[
      Positioned.fill(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onBackgroundTap,
        ),
      ),
      for (final zone in layout.zones) _Zone(zone: zone),
      Positioned.fill(
        child: IgnorePointer(
          child: AnimatedBuilder(
            animation: _chain,
            builder: (context, _) => CustomPaint(
              painter: _EdgesPainter(
                layout: layout,
                colors: edgeColors,
                selected: selected,
                upstream: upstream,
                downstream: downstream,
                chain: widget.chain,
                chainProgress: widget.chain.length > 1 ? _chain.value : 0,
              ),
            ),
          ),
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
            child: InteractiveViewer(
              transformationController: _transform,
              constrained: false,
              minScale: _minScale,
              maxScale: _maxScale,
              // 范围由 MapBounds 管：自带的边界在视口比它还大时会把平移强行设成 0（地图弹到左上角）
              boundaryMargin: const EdgeInsets.all(double.infinity),
              onInteractionStart: (_) => _reveal.cancel(),
              child: SizedBox(
                width: layout.size.width,
                height: layout.size.height,
                child: Stack(clipBehavior: Clip.none, children: children),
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
      left: center.dx - width / 2,
      top: center.dy - GraphLayout.nodeDiameter / 2 - GraphLayout.nodeHalo,
      width: width,
      child: _Node(
        name: widget.nameOf(point.id),
        status: status,
        mastery: mastery,
        dimmed: dimmed,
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
    required this.dimmed,
    required this.selected,
    required this.highlighted,
    required this.onTap,
  });

  final String name;
  final KpStatus status;
  final double? mastery;
  final bool dimmed;
  final bool selected;
  final bool highlighted;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = context.tone(status.tone);
    final spring = AppSprings.bouncy;
    void tap() {
      context.feedback.fire(FeedbackEvent.select);
      onTap();
    }

    final ring = MasteryRing(
      value: mastery,
      size: GraphLayout.nodeDiameter,
      tone: status.tone,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: status == KpStatus.notStarted
              ? context.colors.surface
              : colors.container,
          shape: BoxShape.circle,
        ),
        child: SizedBox.square(
          dimension: GraphLayout.nodeDiameter - 2 * AppSpacing.m,
          child: Icon(
            AppIcons.filled(status.icon),
            size: AppIconSizes.m,
            color: status == KpStatus.notStarted
                ? context.colors.onSurfaceVariant
                : colors.onContainer,
          ),
        ),
      ),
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
        child: AnimatedOpacity(
          duration: context.motion(AppMotion.normal),
          opacity: dimmed ? 0.28 : 1,
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: 1, end: selected || highlighted ? 1.12 : 1),
            duration: context.springDuration(spring),
            curve: spring.curve,
            builder: (context, scale, child) =>
                Transform.scale(scale: scale, child: child),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // 光环的位置始终留着，选中时才画出来：选中不会让环挪位置
                DecoratedBox(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: selected
                          ? context.colors.primary
                          : AppColors.transparent,
                      width: AppSizes.borderStrong,
                    ),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(
                      GraphLayout.nodeHalo - AppSizes.borderStrong,
                    ),
                    child: ring,
                  ),
                ),
                const SizedBox(height: AppSpacing.xs),
                // 名字有一层和章区同色的底：连线穿过时文字依然看得清
                DecoratedBox(
                  decoration: ShapeDecoration(
                    color: context.colors.surfaceContainerLow.withValues(
                      alpha: 0.88,
                    ),
                    shape: AppShapes.control,
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.xs,
                    ),
                    child: Text(
                      name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: context.textStyles.labelMedium?.copyWith(
                        color: context.colors.onSurface,
                        fontWeight: selected ? FontWeight.w700 : null,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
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
    required this.colors,
    required this.selected,
    required this.upstream,
    required this.downstream,
    required this.chain,
    required this.chainProgress,
  });

  final GraphLayout layout;
  final _EdgeColors colors;
  final String? selected;

  final Set<String> upstream;
  final Set<String> downstream;
  final List<String> chain;
  final double chainProgress;

  static const _arrow = 7.0;

  @override
  void paint(Canvas canvas, Size size) {
    final chaining = chain.length > 1;

    // 先画淡的，再画普通的，最后画高亮的，高亮的压在上面
    final faded = <GraphEdge>[];
    final normal = <GraphEdge>[];
    final up = <GraphEdge>[];
    final down = <GraphEdge>[];
    for (final edge in layout.edges) {
      if (chaining) {
        faded.add(edge);
      } else if (selected == null) {
        normal.add(edge);
      } else if (upstream.contains(edge.from) && upstream.contains(edge.to)) {
        up.add(edge);
      } else if (edge.from == selected ||
          (downstream.contains(edge.from) && downstream.contains(edge.to))) {
        down.add(edge);
      } else {
        faded.add(edge);
      }
    }

    void draw(
      Iterable<GraphEdge> edges,
      Color color,
      double width, {
      double opacity = 1,
    }) {
      for (final edge in edges) {
        final a = layout.positions[edge.from];
        final b = layout.positions[edge.to];
        if (a == null || b == null) continue;
        _curve(canvas, GraphLayout.curveOf(a, b), color, width, opacity, 1);
      }
    }

    draw(faded, colors.normal, 1.2, opacity: 0.18);
    draw(normal, colors.normal, 1.4, opacity: 0.6);
    draw(down, colors.down, 1.6, opacity: 0.55);
    draw(up, colors.up, 2.6);

    if (chaining) {
      final segments = chain.length - 1;
      for (var i = 0; i < segments; i++) {
        final a = layout.positions[chain[i]];
        final b = layout.positions[chain[i + 1]];
        if (a == null || b == null) continue;
        final t = (chainProgress * segments - i).clamp(0.0, 1.0);
        if (t <= 0) continue;
        _curve(canvas, GraphLayout.curveOf(a, b), colors.chain, 3, 1, t);
      }
    }
  }

  void _curve(
    Canvas canvas,
    EdgeCurve c,
    Color color,
    double width,
    double opacity,
    double progress,
  ) {
    final path = Path()
      ..moveTo(c.start.dx, c.start.dy)
      ..cubicTo(
        c.control1.dx,
        c.control1.dy,
        c.control2.dx,
        c.control2.dy,
        c.end.dx,
        c.end.dy,
      );
    final paint = Paint()
      ..color = color.withValues(alpha: opacity)
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..strokeCap = StrokeCap.round;
    if (progress >= 1) {
      canvas.drawPath(path, paint);
      _arrowHead(canvas, c, color, opacity);
      return;
    }
    for (final metric in path.computeMetrics()) {
      canvas.drawPath(metric.extractPath(0, metric.length * progress), paint);
    }
  }

  /// 箭头朝向"后学的"：画在曲线终点，沿着最后一段的方向。
  void _arrowHead(Canvas canvas, EdgeCurve c, Color color, double opacity) {
    final direction = c.end - c.control2;
    if (direction.distance == 0) return;
    final unit = direction / direction.distance;
    final normal = Offset(-unit.dy, unit.dx);
    final base = c.end - unit * _arrow;
    final path = Path()
      ..moveTo(c.end.dx, c.end.dy)
      ..lineTo(
        base.dx + normal.dx * _arrow * 0.55,
        base.dy + normal.dy * _arrow * 0.55,
      )
      ..lineTo(
        base.dx - normal.dx * _arrow * 0.55,
        base.dy - normal.dy * _arrow * 0.55,
      )
      ..close();
    canvas.drawPath(path, Paint()..color = color.withValues(alpha: opacity));
  }

  @override
  bool shouldRepaint(_EdgesPainter old) =>
      old.selected != selected ||
      old.chainProgress != chainProgress ||
      old.chain != chain ||
      old.layout != layout ||
      old.colors.normal != colors.normal ||
      old.colors.up != colors.up;
}
