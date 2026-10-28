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

/// 「展开细则」的地图：31 个章级节点展开成它们下面的细分知识点。
///
/// 和章级地图一样按学期分列、章区聚在一起，双指缩放、单指拖动；每个细则是一颗球形节点
/// （球体 + 名字），圆点的颜色是它所在章级知识点的状态（学情按章级记，细则没有单独的掌握度）；
/// 先学关系画成连线，选中一个细则时它的先学（上游）加粗，后学（下游）变淡，其余淡出。
///
/// 局部图（[local]）是一章的细则加上它们的先学：别的章的先学放在最左边的「先要会」块里；图装进可视区域，
/// 装不下的方向在边上渐隐，提示还能拖。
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

  /// 选中的细则 id；也可以是章级知识点 id（这时它下面的细则都算选中）。
  final String? selected;
  final Grade? gradeFilter;
  final Term? termFilter;
  final bool weakOnly;

  /// 右边被前层的详情面板盖住的宽度：选中的细则落在这一段里，画布会自动平移把它带出来。
  final double obscuredRight;

  /// 局部图（一章的细则 + 它们的先学）；false 是全部目录。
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

  /// 连线的几何随布局算一次（布局换了才重建）：重画只是 drawPath。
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

  /// 全目录（节点多）才按视口建节点；局部图和小目录全建。
  bool get _culling =>
      !widget.local && widget.layout.nodes.length > AppSizes.graphCullAbove;

  /// 现在建的是哪一块（画布坐标）、是不是缩得只剩章（语义缩放）。
  _Cull _cull = _Cull.all;

  static const _minScale = 0.35;
  static const _maxScale = 3.0;

  /// 变淡的节点画成这个不透明度（在绘制时乘进去，不用离屏层）。
  static const _dimmedOpacity = 0.55;

  /// 局部图一开始缩放的下限：再小名字和热区就太小了，装不下的方向靠拖动。
  static const _localMinScale = 0.75;

  /// 离边多少以内算贴着边（没有更多内容可拖）。
  static const _edgeSlack = 2.0;

  /// 一开始的缩放：全部目录刚好放下整张图的宽度（最多 1 倍），从上面开始看；
  /// 局部图装进可视区域（缩放 0.75～1 倍）。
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

  /// 视口移动或缩放：建的那一块不够了（或语义缩放翻转）才重建，平移途中的大多数帧什么都不做。
  void _onTransform() {
    if (!_culling || _fitting) return;
    final next = _nextCull();
    if (next == _cull) return;
    _cull = next;
    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      // 正在 build / 布局：等这一帧结束再重建
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) setState(() {});
      });
    } else {
      setState(() {});
    }
  }

  /// 按现在的视口算要建哪一块：看得见的那块外扩一格（一列宽、一行高），[force] 是重新算；
  /// 否则看得见的部分还在已建的那块里就沿用。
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
      // 新布局的范围要在下一次 LayoutBuilder 中先更新，再定位选中点。
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && widget.selected != null) {
          _revealSelected(widget.selected!);
        }
      });
      return;
    }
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

    // 选中的优先：它的先学、后学最需要看清，不被筛选压暗。局部图只含这一章和它的先学，不再按年级 / 学期压暗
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

    // 节点列表要等适配出矩阵、知道看得见哪一块之后才建（见 LayoutBuilder 里）
    List<Widget> childrenOf() => <Widget>[
      for (final zone in layout.zones)
        _Zone(
          zone: zone,
          kpName: widget.kpName,
          statusOf: (kpId) => snapshot?.statusOf(kpId) ?? KpStatus.notStarted,
        ),
      // 缩得只剩章的时候（语义缩放）不画连线和节点
      if (!_cull.overview)
        Positioned.fill(
          child: IgnorePointer(
            // 连线自成一层：选中变化才重画，平移时整层不重画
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
              // 全目录 / 局部布局均以细则身份保留动画状态。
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
        // 平移缩放的范围要在适配之前就位：适配出来的矩阵也要过一遍它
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
        // 在画布上横向拖动是平移地图：这几根手指不参与五个枢纽页的翻页
        final map = HubSwipeLock(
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
                  // 整张地图一层：平移只动这一层的变换，不重画节点和连线（规则 8）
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
        // 局部图装不下时，还有内容的那几条边渐隐
        return AnimatedBuilder(
          animation: _transform,
          child: map,
          builder: (context, child) {
            final matrix = _transform.value;
            final scale = matrix.storage[0];
            final dx = matrix.storage[12];
            final dy = matrix.storage[13];
            // 看内容的边（布局四周的留白不算）：内容整个看得见的方向不渐隐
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

/// 章区：半透明的玻璃，上面是章名；一章有几个章级知识点时，每一段前有它的名字。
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

/// 「先要会」里每一组的小标题：状态图标（颜色与节点一致）+ 章名；读屏读出章名和状态。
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

/// 细则球体与名称：图标与配色来自所在章，不画虚构的细则掌握环。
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

  /// 整个节点的不透明度（变淡的节点小于 1）：球和名称字各自乘进颜色，没有离屏层。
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

/// 「先要会」里的一行：别章的先学细则只是背景，一个胶囊（所在章的状态图标 + 名称）；
/// 点一下选中它，局部图换到它所在的章。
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

  /// 整行的不透明度（变淡的行小于 1）：底、图标和字各自乘进颜色，没有离屏层。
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

/// 现在建哪一块（画布坐标）：看得见的那块外扩一格；[overview] 是缩得只剩章（语义缩放），不建节点和连线。
class _Cull {
  const _Cull(this.built, this.overview);

  /// 全建（局部图和小目录）。
  static const all = _Cull(Rect.largest, false);

  final Rect built;
  final bool overview;

  /// [rect] 在建的这一块里（有交集就算）。
  bool admits(Rect rect) => built.overlaps(rect);

  /// [visible] 整个在建的这一块里。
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
    // 先画淡的，再画普通的，最后画高亮的，高亮的压在上面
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
