import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../../../../design_system/design_system.dart';
import '../../../../l10n/l10n.dart';
import '../../../../shared/data/skill_catalog.dart';
import '../../../../shared/domain/enums.dart';
import '../../../../shared/domain/knowledge_point.dart';
import '../../../../shared/domain/skill.dart';
import '../../../learning/learning.dart';
import 'map_bounds.dart';
import 'map_reveal.dart';

/// 「展开细则」的地图：31 个章级节点展开成它们下面的细分知识点。
///
/// 和章级地图一样按学期分列、章区聚在一起，双指缩放、单指拖动；每个细则是一颗小胶囊
/// （圆点 + 名字），圆点的颜色是它所在章级知识点的状态（学情按章级记，细则没有单独的掌握度）；
/// 先学关系画成连线，选中一个细则时它的先学（上游）加粗，后学（下游）变淡，其余淡出。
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
    this.chain = const [],
    this.obscuredRight = 0,
  });

  final SkillLayout layout;
  final SkillCatalog catalog;
  final Map<String, KnowledgePoint> points;
  final LearningSnapshot? snapshot;
  final String Function(String kpId) kpName;
  final ValueChanged<String> onSelect;
  final VoidCallback? onBackgroundTap;

  /// 选中的细则 id；也可以是章级知识点 id（这时它下面的细则都算选中）。
  final String? selected;
  final Grade? gradeFilter;
  final Term? termFilter;
  final bool weakOnly;

  /// 「找卡点」的补学链（章级知识点 id）；空表示没有。
  final List<String> chain;

  /// 右边被前层的详情面板盖住的宽度：选中的细则落在这一段里，画布会自动平移把它带出来。
  final double obscuredRight;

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

  static const _minScale = 0.35;
  static const _maxScale = 3.0;

  /// 一开始的缩放：刚好放下整张图的宽度（最多 1 倍），从上面开始看。
  void _fit(Size viewport) {
    if (_fittedFor == viewport) return;
    _fittedFor = viewport;
    _reveal.cancel();
    final size = widget.layout.size;
    if (size.isEmpty || viewport.isEmpty) return;
    final scale = (viewport.width / size.width).clamp(0.5, 1.0);
    final dx = math.max((viewport.width - size.width * scale) / 2, 0.0);
    _transform.value = Matrix4.identity()
      ..translateByDouble(dx, 0, 0, 1)
      ..scaleByDouble(scale, scale, 1, 1);
  }

  @override
  void didUpdateWidget(SkillMap old) {
    super.didUpdateWidget(old);
    _bounds.obscuredRight = widget.obscuredRight;
    if (widget.obscuredRight < old.obscuredRight) {
      // 面板收起：它多放行的那一段没了，画布平滑回到范围里
      _reveal.settle(context.motion(AppMotion.normal));
    }
    if (widget.selected != old.selected && widget.selected != null) {
      _revealSelected(widget.selected!);
    }
  }

  /// 选中的细则（或章级知识点下面的所有细则）如果在前层面板底下（或视口外），把画布平移到它们露出来。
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

    // 选中的：一个细则（它自己 + 先学 + 后学），或一个章级知识点（它下面所有细则 + 章级的前置和后继）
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
    final chainKps = widget.chain.toSet();

    bool dimmed(Skill skill) {
      final kp = widget.points[skill.kpId];
      if (kp == null) return false;
      if (selected == null &&
          widget.termFilter != null &&
          kp.term != widget.termFilter) {
        return true;
      }
      if (widget.gradeFilter != null && kp.grade != widget.gradeFilter) {
        return true;
      }
      if (widget.weakOnly) {
        final status = snapshot?.statusOf(skill.kpId) ?? KpStatus.notStarted;
        if (status != KpStatus.learning &&
            status != KpStatus.stuck &&
            status != KpStatus.dueReview) {
          return true;
        }
      }
      if (chainKps.isNotEmpty) return !chainKps.contains(skill.kpId);
      if (focus.isNotEmpty) {
        return !upstream.contains(skill.id) && !downstream.contains(skill.id);
      }
      return false;
    }

    final edgeColors = _EdgeColors(
      normal: context.colors.outline,
      up: context.colors.primary,
      down: context.colors.onSurfaceVariant,
    );

    final children = <Widget>[
      Positioned.fill(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onBackgroundTap,
        ),
      ),
      for (final zone in layout.zones) _Zone(zone: zone, kpName: widget.kpName),
      Positioned.fill(
        child: IgnorePointer(
          child: RepaintBoundary(
            child: CustomPaint(
              painter: _EdgesPainter(
                layout: layout,
                colors: edgeColors,
                focus: focus,
                upstream: upstream,
                downstream: downstream,
                chainSkills: chainKps.isEmpty
                    ? const <String>{}
                    : skillsOf(chainKps),
              ),
            ),
          ),
        ),
      ),
      for (final skill in catalog.all)
        if (layout.nodes[skill.id] case final rect?)
          Positioned.fromRect(
            rect: rect,
            child: _Node(
              skill: skill,
              kpName: widget.kpName(skill.kpId),
              status: snapshot?.statusOf(skill.kpId) ?? KpStatus.notStarted,
              dimmed: dimmed(skill),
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
}

/// 章区：半透明的玻璃，上面是章名；一章有几个章级知识点时，每一段前有它的名字。
class _Zone extends StatelessWidget {
  const _Zone({required this.zone, required this.kpName});

  final SkillZone zone;
  final String Function(String kpId) kpName;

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
                chapterTitleOf(zone.chapter),
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: muted,
              ),
            ),
            for (final block in zone.blocks)
              if (block.labelTop case final top?)
                Positioned(
                  left: SkillLayout.gutter,
                  right: AppSpacing.s,
                  top: top - zone.bounds.top,
                  height: SkillLayout.blockLabelHeight,
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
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

/// 一颗细则胶囊：圆点（颜色 = 所在章级知识点的状态）+ 名字。
class _Node extends StatelessWidget {
  const _Node({
    required this.skill,
    required this.kpName,
    required this.status,
    required this.dimmed,
    required this.selected,
    required this.onTap,
  });

  final Skill skill;
  final String kpName;
  final KpStatus status;
  final bool dimmed;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final started = status != KpStatus.notStarted;
    final accent = started
        ? context.tone(status.tone).accent
        : context.colors.onSurfaceVariant;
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
        child: AnimatedOpacity(
          duration: context.motion(AppMotion.normal),
          opacity: dimmed ? 0.28 : 1,
          child: DecoratedBox(
            // 没选中的没有描边；选中的用品牌色的粗边（形状之外的第二个线索，不只靠颜色）
            decoration: ShapeDecoration(
              color: context.colors.surfaceContainerLow.withValues(alpha: 0.88),
              shape: AppShapes.of(
                AppRadii.control,
                side: selected
                    ? BorderSide(
                        color: context.colors.primary,
                        width: AppSizes.borderStrong,
                      )
                    : BorderSide.none,
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s),
              child: Row(
                children: [
                  // 没学过的是空心圆，学过的是实心圆
                  DecoratedBox(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: started ? accent : AppColors.transparent,
                      border: Border.all(
                        color: accent,
                        width: AppSizes.borderStrong,
                      ),
                    ),
                    child: const SizedBox.square(dimension: AppSizes.recentDot),
                  ),
                  const SizedBox(width: AppSpacing.s),
                  Expanded(
                    child: Text(
                      skill.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: context.textStyles.labelMedium?.copyWith(
                        color: context.colors.onSurface,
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

class _EdgesPainter extends CustomPainter {
  _EdgesPainter({
    required this.layout,
    required this.colors,
    required this.focus,
    required this.upstream,
    required this.downstream,
    required this.chainSkills,
  });

  final SkillLayout layout;
  final _EdgeColors colors;
  final Set<String> focus;
  final Set<String> upstream;
  final Set<String> downstream;
  final Set<String> chainSkills;

  static const _arrow = 6.0;

  @override
  void paint(Canvas canvas, Size size) {
    // 先画淡的，再画普通的，最后画高亮的，高亮的压在上面
    final faded = <GraphEdge>[];
    final normal = <GraphEdge>[];
    final up = <GraphEdge>[];
    final down = <GraphEdge>[];
    for (final edge in layout.edges) {
      if (chainSkills.isNotEmpty) {
        (chainSkills.contains(edge.from) && chainSkills.contains(edge.to)
                ? normal
                : faded)
            .add(edge);
      } else if (focus.isEmpty) {
        normal.add(edge);
      } else if (upstream.contains(edge.from) && upstream.contains(edge.to)) {
        up.add(edge);
      } else if (focus.contains(edge.from) ||
          (downstream.contains(edge.from) && downstream.contains(edge.to))) {
        down.add(edge);
      } else {
        faded.add(edge);
      }
    }

    void draw(
      Iterable<GraphEdge> edges,
      Color color,
      double width,
      double opacity,
    ) {
      for (final edge in edges) {
        final a = layout.nodes[edge.from];
        final b = layout.nodes[edge.to];
        if (a == null || b == null) continue;
        _curve(canvas, SkillLayout.curveOf(a, b), color, width, opacity);
      }
    }

    draw(faded, colors.normal, 1, 0.14);
    draw(normal, colors.normal, 1.2, 0.5);
    draw(down, colors.down, 1.4, 0.55);
    draw(up, colors.up, 2.2, 1);
  }

  void _curve(
    Canvas canvas,
    EdgeCurve c,
    Color color,
    double width,
    double opacity,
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
    canvas.drawPath(
      path,
      Paint()
        ..color = color.withValues(alpha: opacity)
        ..style = PaintingStyle.stroke
        ..strokeWidth = width
        ..strokeCap = StrokeCap.round,
    );
    // 箭头朝向"后学的"：画在曲线终点，沿着最后一段的方向
    final direction = c.end - c.control2;
    if (direction.distance == 0) return;
    final unit = direction / direction.distance;
    final normal = Offset(-unit.dy, unit.dx);
    final base = c.end - unit * _arrow;
    canvas.drawPath(
      Path()
        ..moveTo(c.end.dx, c.end.dy)
        ..lineTo(
          base.dx + normal.dx * _arrow * 0.55,
          base.dy + normal.dy * _arrow * 0.55,
        )
        ..lineTo(
          base.dx - normal.dx * _arrow * 0.55,
          base.dy - normal.dy * _arrow * 0.55,
        )
        ..close(),
      Paint()..color = color.withValues(alpha: opacity),
    );
  }

  @override
  bool shouldRepaint(_EdgesPainter old) =>
      old.layout != layout ||
      old.colors.normal != colors.normal ||
      old.colors.up != colors.up ||
      old.focus != focus ||
      old.upstream != upstream ||
      old.downstream != downstream ||
      old.chainSkills != chainSkills;
}
