import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import '../../../../design_system/design_system.dart';
import '../../../../l10n/l10n.dart';
import '../../../../shared/data/skill_catalog.dart';
import '../../../../shared/domain/enums.dart';
import '../../../../shared/domain/knowledge_point.dart';
import '../../../../shared/domain/skill.dart';
import '../../../learning/learning.dart';
import 'graph_flow_layer.dart';
import 'graph_link.dart';
import 'map_bounds.dart';
import 'map_reveal.dart';

class SkillMap extends StatefulWidget {
  const SkillMap({
    super.key,
    required this.layout,
    required this.catalog,
    required this.points,
    required this.snapshot,
    required this.kpName,
    required this.onSelect,
    this.onBackgroundTap,
    this.selected,
    this.gradeFilter,
    this.termFilter,
    this.weakOnly = false,
    this.obscuredRight = 0,
    this.local = false,
  });

  final SkillLayout layout;
  final SkillCatalog catalog;
  final Map<String, KnowledgePoint> points;
  final LearningSnapshot? snapshot;
  final String Function(String kpId) kpName;
  final ValueChanged<String> onSelect;
  final VoidCallback? onBackgroundTap;

  final String? selected;
  final Grade? gradeFilter;
  final Term? termFilter;
  final bool weakOnly;

  final double obscuredRight;

  final bool local;

  @override
  State<SkillMap> createState() => _SkillMapState();
}

class _SkillMapState extends State<SkillMap>
    with SingleTickerProviderStateMixin {
  final _transform = TransformationController();
  late final MapBounds _bounds = MapBounds(transform: _transform);
  late final MapReveal _reveal = MapReveal(
    vsync: this,
    transform: _transform,
    bounds: _bounds,
  );
  Size? _fittedFor;

  GraphLinkShapes? _shapes;
  SkillLayout? _shapesFor;

  GraphLinkShapes _shapesOf(SkillLayout layout) {
    if (!identical(_shapesFor, layout) || _shapesLocal != widget.local) {
      _shapesFor = layout;
      _shapesLocal = widget.local;
      _shapes = GraphLinkShapes(layout.edges, (edge) {
        final a = layout.nodes[edge.from];
        final b = layout.nodes[edge.to];
        return a == null || b == null
            ? null
            : SkillLayout.curveOf(a, b, local: widget.local);
      });
    }
    return _shapes!;
  }

  bool _shapesLocal = false;

  bool get _culling =>
      !widget.local && widget.layout.nodes.length > AppSizes.graphCullAbove;

  _Cull _cull = _Cull.all;

  static const _minScale = 0.35;
  static const _maxScale = 3.0;

  static const _dimmedOpacity = 0.55;

  static const _localMinScale = 0.75;

  static const _edgeSlack = 2.0;

  void _fit(Size viewport) {
    if (_fittedFor == viewport) return;
    _fittedFor = viewport;
    _reveal.cancel();
    final size = widget.layout.size;
    if (size.isEmpty || viewport.isEmpty) return;
    final scale = widget.local
        ? math
              .min(viewport.width / size.width, viewport.height / size.height)
              .clamp(_localMinScale, 1.0)
              .toDouble()
        : (viewport.width / size.width).clamp(0.5, 1.0);
    final dx = math.max((viewport.width - size.width * scale) / 2, 0.0);
    final dy = widget.local
        ? math.max((viewport.height - size.height * scale) / 2, 0.0)
        : 0.0;
    _transform.value = Matrix4.identity()
      ..translateByDouble(dx, dy, 0, 1)
      ..scaleByDouble(scale, scale, 1, 1);
  }

  @override
  void initState() {
    super.initState();
    _transform.addListener(_onTransform);
  }

  var _fitting = false;

  void _onTransform() {
    if (!_culling || _fitting) return;
    final next = _nextCull();
    if (next == _cull) return;
    _cull = next;
    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) setState(() {});
      });
    } else {
      setState(() {});
    }
  }

  _Cull _nextCull({bool force = false}) {
    final viewport = _bounds.viewport;
    final matrix = _transform.value;
    final scale = matrix.storage[0];
    final overview = _cull.overview
        ? scale < AppSizes.graphSemanticZoomBack
        : scale < AppSizes.graphSemanticZoom;
    if (viewport.isEmpty || !(scale > 0)) {
      return force ? _Cull(Rect.zero, overview) : _Cull(_cull.built, overview);
    }
    final visible = Rect.fromLTWH(
      -matrix.storage[12] / scale,
      -matrix.storage[13] / scale,
      viewport.width / scale,
      viewport.height / scale,
    );
    if (!force && _cull.covers(visible)) return _Cull(_cull.built, overview);
    return _Cull(
      Rect.fromLTRB(
        visible.left - SkillLayout.columnWidth,
        visible.top - SkillLayout.rowHeight,
        visible.right + SkillLayout.columnWidth,
        visible.bottom + SkillLayout.rowHeight,
      ),
      overview,
    );
  }

  @override
  void didUpdateWidget(SkillMap old) {
    super.didUpdateWidget(old);
    _bounds.obscuredRight = widget.obscuredRight;
    if (!identical(old.layout, widget.layout)) {
      _fittedFor = null;
      _reveal.cancel();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && widget.selected != null) {
          _revealSelected(widget.selected!);
        }
      });
      return;
    }
    if (widget.obscuredRight < old.obscuredRight) {
      _reveal.settle(context.motion(AppMotion.normal));
    }
    if (widget.selected != old.selected && widget.selected != null) {
      _revealSelected(widget.selected!);
    }
  }

  void _revealSelected(String id) {
    final catalog = widget.catalog;
    final ids = catalog.byId(id) != null
        ? [id]
        : [for (final skill in catalog.ofKp(id)) skill.id];
    Rect? bounds;
    for (final skillId in ids) {
      final rect = widget.layout.nodes[skillId];
      if (rect != null) bounds = bounds?.expandToInclude(rect) ?? rect;
    }
    final viewport = _bounds.viewport;
    if (bounds == null || viewport.isEmpty) return;
    const margin = AppSpacing.s;
    _reveal.reveal(
      node: bounds,
      visible: Rect.fromLTRB(
        margin,
        margin,
        math.max(viewport.width - widget.obscuredRight, 2 * margin) - margin,
        viewport.height - margin,
      ),
      duration: context.motion(AppMotion.normal),
    );
  }

  @override
  void dispose() {
    _transform.removeListener(_onTransform);
    _reveal.dispose();
    _bounds.dispose();
    _transform.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final layout = widget.layout;
    final catalog = widget.catalog;
    final snapshot = widget.snapshot;
    final graph = snapshot?.graph;
    final selected = widget.selected;

    var focus = const <String>{};
    var upstream = const <String>{};
    var downstream = const <String>{};
    Set<String> skillsOf(Iterable<String> kpIds) => {
      for (final kp in kpIds)
        for (final s in catalog.ofKp(kp)) s.id,
    };
    if (selected != null) {
      if (catalog.byId(selected) != null) {
        focus = {selected};
        upstream = {selected, ...catalog.ancestors(selected)};
        downstream = catalog.descendants(selected);
      } else if (widget.points.containsKey(selected)) {
        focus = skillsOf([selected]);
        upstream = {
          ...focus,
          ...skillsOf(graph?.ancestors(selected) ?? const <String>{}),
        };
        downstream = skillsOf(graph?.descendants(selected) ?? const <String>{});
      }
    }

    bool dimmed(Skill skill) {
      if (focus.isNotEmpty) {
        return !upstream.contains(skill.id) && !downstream.contains(skill.id);
      }
      final kp = widget.points[skill.kpId];
      if (kp == null) return false;
      if (!widget.local) {
        if (widget.termFilter != null && kp.term != widget.termFilter) {
          return true;
        }
        if (widget.gradeFilter != null && kp.grade != widget.gradeFilter) {
          return true;
        }
      }
      if (widget.weakOnly) {
        final status = snapshot?.statusOf(skill.kpId) ?? KpStatus.notStarted;
        return status != KpStatus.learning &&
            status != KpStatus.stuck &&
            status != KpStatus.dueReview;
      }
      return false;
    }

    const edgeColors = _EdgeColors(
      normal: HubPalette.graphLink,
      up: HubPalette.graphLinkSelected,
      down: HubPalette.graphLinkDownstream,
    );

    List<Widget> childrenOf() => <Widget>[
      for (final zone in layout.zones)
        _Zone(
          zone: zone,
          kpName: widget.kpName,
          statusOf: (kpId) => snapshot?.statusOf(kpId) ?? KpStatus.notStarted,
        ),
      if (!_cull.overview)
        Positioned.fill(
          child: IgnorePointer(
            child: RepaintBoundary(
              child: CustomPaint(
                painter: _EdgesPainter(
                  layout: layout,
                  shapes: _shapesOf(layout),
                  colors: edgeColors,
                  focus: focus,
                  upstream: upstream,
                  downstream: downstream,
                ),
              ),
            ),
          ),
        ),
      if (focus.isNotEmpty && !_cull.overview)
        Positioned.fill(
          child: GraphFlowLayer(
            targets: focus,
            curves: [
              for (final edge in layout.edges)
                if (upstream.contains(edge.from) &&
                    upstream.contains(edge.to) &&
                    layout.nodes.containsKey(edge.from) &&
                    layout.nodes.containsKey(edge.to))
                  GraphFlowCurve(
                    edge.from,
                    edge.to,
                    SkillLayout.curveOf(
                      layout.nodes[edge.from]!,
                      layout.nodes[edge.to]!,
                      local: widget.local,
                    ),
                  ),
            ],
          ),
        ),
      for (final skill in catalog.all)
        if (!_cull.overview)
          if (layout.nodes[skill.id] case final rect? when _cull.admits(rect))
            Positioned.fromRect(
              key: ValueKey(skill.id),
              rect: rect,
              child: SkillLayout.isForeignRow(rect)
                  ? _ForeignRow(
                      skill: skill,
                      kpName: widget.kpName(skill.kpId),
                      status:
                          snapshot?.statusOf(skill.kpId) ?? KpStatus.notStarted,
                      opacity: dimmed(skill) ? _dimmedOpacity : 1,
                      selected: focus.contains(skill.id),
                      onTap: () => widget.onSelect(skill.id),
                    )
                  : _Node(
                      skill: skill,
                      kpName: widget.kpName(skill.kpId),
                      status:
                          snapshot?.statusOf(skill.kpId) ?? KpStatus.notStarted,
                      opacity: dimmed(skill) ? _dimmedOpacity : 1,
                      selected: focus.contains(skill.id),
                      onTap: () => widget.onSelect(skill.id),
                    ),
            ),
      for (final column in layout.columns)
        Positioned(
          left: column.bounds.left,
          top: 0,
          width: column.bounds.width,
          height: SkillLayout.headerHeight,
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
        _fitting = true;
        _fit(viewport);
        _fitting = false;
        if (_culling) {
          _cull = _nextCull(force: true);
        } else if (_cull != _Cull.all) {
          _cull = _Cull.all;
        }
        final children = childrenOf();
        final map = HubSwipeLock(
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
        if (!widget.local) return map;
        return AnimatedBuilder(
          animation: _transform,
          child: map,
          builder: (context, child) {
            final matrix = _transform.value;
            final scale = matrix.storage[0];
            final dx = matrix.storage[12];
            final dy = matrix.storage[13];
            const edge = SkillLayout.margin;
            return HubEdgeFade(
              left: dx + edge * scale < -_edgeSlack,
              top: dy + edge * scale < -_edgeSlack,
              right:
                  dx + (layout.size.width - edge) * scale >
                  viewport.width + _edgeSlack,
              bottom:
                  dy + (layout.size.height - edge) * scale >
                  viewport.height + _edgeSlack,
              child: child!,
            );
          },
        );
      },
    );
  }
}

class _Zone extends StatelessWidget {
  const _Zone({
    required this.zone,
    required this.kpName,
    required this.statusOf,
  });

  final SkillZone zone;
  final String Function(String kpId) kpName;
  final KpStatus Function(String kpId) statusOf;

  @override
  Widget build(BuildContext context) {
    final muted = context.textStyles.labelMedium?.copyWith(
      color: HubPalette.onHubMuted,
    );
    return Positioned.fromRect(
      rect: zone.bounds,
      child: DecoratedBox(
        decoration: const ShapeDecoration(
          color: HubPalette.glassFill,
          shape: AppShapes.card,
        ),
        child: Stack(
          children: [
            Positioned(
              left: 0,
              right: 0,
              top: AppSpacing.s,
              child: Text(
                zone.prerequisites
                    ? context.l10n.graphLocalPrerequisites
                    : chapterTitleOf(zone.chapter),
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: muted,
              ),
            ),
            for (final block in zone.blocks)
              if (block.labelTop case final top?)
                Positioned(
                  left: zone.prerequisites ? AppSpacing.xs : SkillLayout.gutter,
                  right: AppSpacing.s,
                  top: top - zone.bounds.top,
                  height: SkillLayout.blockLabelHeight,
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: zone.prerequisites
                        ? _ChapterTag(
                            name: kpName(block.kpId),
                            status: statusOf(block.kpId),
                          )
                        : Text(
                            kpName(block.kpId),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: context.textStyles.labelLarge?.copyWith(
                              color: HubPalette.onHubSecondary,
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

class _ChapterTag extends StatelessWidget {
  const _ChapterTag({required this.name, required this.status});

  final String name;
  final KpStatus status;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      label: '$name，${context.l10n.kpStatusLabel(status)}',
      excludeSemantics: true,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: HubGraphLegendItem(
          label: name,
          icon: AppIcons.filled(status.icon),
          hue: status == KpStatus.notStarted ? null : status.hue,
        ),
      ),
    );
  }
}

class _Node extends StatelessWidget {
  const _Node({
    required this.skill,
    required this.kpName,
    required this.status,
    required this.opacity,
    required this.selected,
    required this.onTap,
  });

  final Skill skill;
  final String kpName;
  final KpStatus status;

  final double opacity;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    void tap() {
      context.feedback.fire(FeedbackEvent.select);
      onTap();
    }

    return Semantics(
      button: true,
      selected: selected,
      label: l10n.graphSkillSemantics(skill.name, kpName),
      excludeSemantics: true,
      onTap: tap,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: tap,
        child: Column(
          children: [
            HubGraphOrb(
              tone: status.tone,
              hue: status == KpStatus.notStarted ? null : status.hue,
              selected: selected,
              opacity: opacity,
            ),
            const SizedBox(height: AppSpacing.xs),
            Expanded(
              child: Align(
                alignment: Alignment.topCenter,
                child: Text(
                  skill.name,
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

class _ForeignRow extends StatelessWidget {
  const _ForeignRow({
    required this.skill,
    required this.kpName,
    required this.status,
    required this.opacity,
    required this.selected,
    required this.onTap,
  });

  final Skill skill;
  final String kpName;
  final KpStatus status;

  final double opacity;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    void tap() {
      context.feedback.fire(FeedbackEvent.select);
      onTap();
    }

    return Semantics(
      button: true,
      selected: selected,
      label: context.l10n.graphSkillSemantics(skill.name, kpName),
      excludeSemantics: true,
      onTap: tap,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: tap,
        child: Align(
          child: DecoratedBox(
            decoration: ShapeDecoration(
              color:
                  (selected
                          ? HubPalette.selectedFill
                          : HubPalette.graphChipFill)
                      .dimmed(opacity),
              shape: AppShapes.pill,
            ),
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                minWidth: double.infinity,
                minHeight: AppSizes.hubPillHeight,
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.m,
                  vertical: AppSpacing.xs,
                ),
                child: Row(
                  children: [
                    Icon(
                      AppIcons.filled(status.icon),
                      size: AppIconSizes.xs,
                      color:
                          (status == KpStatus.notStarted
                                  ? HubPalette.onHubMuted
                                  : status.hue.fill)
                              .dimmed(opacity),
                    ),
                    const SizedBox(width: AppSpacing.xs),
                    Expanded(
                      child: Text(
                        skill.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: context.textStyles.labelMedium?.copyWith(
                          color: HubPalette.onHub.dimmed(opacity),
                          fontWeight: selected ? FontWeight.w700 : null,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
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
  });

  final Color normal;
  final Color up;
  final Color down;
}

class _Cull {
  const _Cull(this.built, this.overview);

  static const all = _Cull(Rect.largest, false);

  final Rect built;
  final bool overview;

  bool admits(Rect rect) => built.overlaps(rect);

  bool covers(Rect visible) =>
      built.left <= visible.left &&
      built.top <= visible.top &&
      built.right >= visible.right &&
      built.bottom >= visible.bottom;

  @override
  bool operator ==(Object other) =>
      other is _Cull && other.built == built && other.overview == overview;

  @override
  int get hashCode => Object.hash(built, overview);
}

class _EdgesPainter extends CustomPainter {
  const _EdgesPainter({
    required this.layout,
    required this.shapes,
    required this.colors,
    required this.focus,
    required this.upstream,
    required this.downstream,
  });

  final SkillLayout layout;
  final GraphLinkShapes shapes;
  final _EdgeColors colors;
  final Set<String> focus;
  final Set<String> upstream;
  final Set<String> downstream;

  @override
  void paint(Canvas canvas, Size size) {
    final faded = <GraphLinkShape>[];
    final normal = <GraphLinkShape>[];
    final up = <GraphLinkShape>[];
    final down = <GraphLinkShape>[];
    for (final edge in layout.edges) {
      final shape = shapes[edge];
      if (shape == null) continue;
      if (focus.isEmpty) {
        normal.add(shape);
      } else if (upstream.contains(edge.from) && upstream.contains(edge.to)) {
        up.add(shape);
      } else if (focus.contains(edge.from) ||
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
      opacity: 0.14,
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
  }

  @override
  bool shouldRepaint(_EdgesPainter old) =>
      !identical(old.layout, layout) ||
      !identical(old.shapes, shapes) ||
      old.colors.normal != colors.normal ||
      old.colors.up != colors.up ||
      old.colors.down != colors.down ||
      !setEquals(old.focus, focus) ||
      !setEquals(old.upstream, upstream) ||
      !setEquals(old.downstream, downstream);
}
