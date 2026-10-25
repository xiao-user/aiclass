import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router/app_routes.dart';
import '../../../core/utils/clock.dart';
import '../../../design_system/design_system.dart';
import '../../../l10n/l10n.dart';
import '../../../shared/data/knowledge_catalog.dart';
import '../../../shared/data/skill_catalog.dart';
import '../../../shared/domain/enums.dart';
import '../../learning/learning.dart';
import 'graph_selection.dart';
import 'widgets/graph_detail_panel.dart';
import 'widgets/graph_list.dart';
import 'widgets/graph_map.dart';
import 'widgets/graph_stage.dart';
import 'widgets/skill_detail_panel.dart';
import 'widgets/skill_list.dart';
import 'widgets/skill_map.dart';

enum _GraphMode { map, list }

/// AI 知识图谱：整个初中数学的地图，按掌握情况着色。
///
/// 舞台分上下两块（docs/product/06-hub-style.md 第 4.3 节）：**筛选块**（地图 / 列表、展开细则、年级、
/// 薄弱点、找卡点、图例）和**知识节点区**（前后两个图层：后层是节点画布，前层是叠在上面靠右的详情面板）。
/// 点一个知识点看它的状态、原因、前置和后续，一键「练这个」；「找卡点」沿着前置关系往回追，
/// 指出真正的漏洞。窄窗口和大字号自动用列表视图（详情从底部升起）。「展开细则」把 31 个章级节点展开成它们的细分知识点。
class GraphPage extends ConsumerStatefulWidget {
  const GraphPage({super.key});

  @override
  ConsumerState<GraphPage> createState() => _GraphPageState();
}

class _GraphPageState extends ConsumerState<GraphPage> {
  /// 手动切换的视图；null 表示自动（窄窗口、大字号用列表）。
  _GraphMode? _mode;
  Grade? _grade;
  Term? _term;
  bool _initialized = false;
  String? _initialFocus;
  MasteryChange? _returnChange;
  bool _weakOnly = false;
  bool _legend = false;

  /// 展开细则：31 个章级节点换成它们的细分知识点。
  bool _skills = true;
  List<String> _chain = const [];
  int _chainToken = 0;

  /// 找卡点之前「展开细则」是开着还是关着：学情和补学链都按章记，找卡点用章级图（细则图让位），
  /// 关掉路径时恢复。null 表示没有因为找卡点切换过。
  bool? _skillsBeforeChain;

  /// 局部图现在显示的是哪一章（build 里记下，跳转时要知道从哪一章来）。
  String? _shownFocus;

  /// 局部图跳到别的章（点其他章的细则、「学完之后」的章）之前停在哪一章，标题下面的「返回」回到那里。
  String? _trailFrom;
  bool _sheetOpen = false;

  /// 布局只和目录有关，目录不变就不重算。
  KnowledgeCatalog? _layoutFor;
  GraphLayout? _layout;
  SkillCatalog? _skillLayoutFor;
  SkillLayout? _skillLayout;
  SkillCatalog? _localSkillsFor;
  String? _localLayoutId;
  SkillLayout? _localLayout;

  GraphLayout _layoutOf(KnowledgeCatalog catalog) {
    if (!identical(_layoutFor, catalog)) {
      _layoutFor = catalog;
      _layout = GraphLayout.compute(catalog.all);
    }
    return _layout!;
  }

  SkillLayout _skillLayoutOf(KnowledgeCatalog catalog, SkillCatalog skills) {
    if (!identical(_skillLayoutFor, skills)) {
      _skillLayoutFor = skills;
      _skillLayout = SkillLayout.compute(catalog.all, skills.ofKp);
    }
    return _skillLayout!;
  }

  /// 开关「展开细则」。关掉时选中的如果是细则，改成选中它所在的章级知识点。
  void _toggleSkills() {
    final selected = ref.read(graphSelectionProvider);
    final next = !_skills;
    setState(() {
      _skills = next;
      // 手动切换视图就结束找卡点的路径
      _chain = const [];
      _skillsBeforeChain = null;
    });
    if (!next && selected != null) {
      final kpId = ref.read(skillCatalogProvider).value?.byId(selected)?.kpId;
      if (kpId != null) _select(kpId);
    }
  }

  /// 「学完之后」最多列几个章，多的显示「+N」。
  static const _successorChips = 4;

  /// 字号放大到这个倍数以上，地图上的文字太挤，自动改用列表。
  static const _listTextScale = 1.3;

  _GraphMode _modeFor(BuildContext context) {
    if (_mode != null) return _mode!;
    final big = MediaQuery.textScalerOf(context).scale(1) >= _listTextScale;
    return context.windowSize.isCompact || big
        ? _GraphMode.list
        : _GraphMode.map;
  }

  void _select(String? id) {
    if (_skills && id != null && _grade != null) {
      final kp = ref.read(skillCatalogProvider).value?.byId(id)?.kpId ?? id;
      if (ref.read(knowledgeCatalogProvider).value?.byId(kp) != null) {
        _focusChapter(kp);
      }
    }
    ref.read(graphSelectionProvider.notifier).select(id);
  }

  /// 局部图换到 [kpId] 这一章（点别章的细则、「学完之后」里的章）。从别的章跳过来的记下原来的章，标题旁出现「返回」。
  void _focusChapter(String kpId) {
    final from = _shownFocus;
    setState(() {
      if (from != null && from != kpId) _trailFrom = from;
      _initialFocus = kpId;
    });
  }

  /// 回到跳转之前的那一章。
  void _backToTrail() {
    final to = _trailFrom;
    if (to == null) return;
    setState(() {
      _initialFocus = to;
      _trailFrom = null;
    });
    _select(null);
  }

  /// 竖屏、窄窗：选中之后从底部升起详情面板；关掉就取消选中。
  Future<void> _openSheet() async {
    if (_sheetOpen) return;
    _sheetOpen = true;
    await showAppSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (sheet) => Consumer(
        builder: (context, ref, _) {
          final id = ref.watch(graphSelectionProvider);
          final catalog = ref.watch(knowledgeCatalogProvider).value;
          final skills = ref.watch(skillCatalogProvider).value;
          final point = id == null ? null : catalog?.byId(id);
          final skill = id == null ? null : skills?.byId(id);
          if (skill != null && skills != null) {
            return SingleChildScrollView(
              padding: AppInsets.dialog,
              child: SkillDetailPanel(
                skill: skill,
                catalog: skills,
                snapshot: ref.watch(learningSnapshotProvider).value,
                onSelect: _select,
                onClose: () => Navigator.pop(sheet),
              ),
            );
          }
          if (point == null) return const SizedBox.shrink();
          return SingleChildScrollView(
            padding: AppInsets.dialog,
            child: GraphDetailPanel(
              point: point,
              snapshot: ref.watch(learningSnapshotProvider).value,
              onSelect: _select,
              onClose: () => Navigator.pop(sheet),
            ),
          );
        },
      ),
    );
    _sheetOpen = false;
    if (mounted) _select(null);
  }

  /// 找卡点：沿着前置关系往回追。有选中的点就从它追；没有就从最近出错的卡点追。
  void _findBlocker(LearningSnapshot? snapshot) {
    final l10n = context.l10n;
    if (_chain.isNotEmpty) {
      _closeChain();
      return;
    }
    if (snapshot == null) return;
    // 选中的如果是细则，从它所在的章级知识点追
    final picked = ref.read(graphSelectionProvider);
    final selected = picked == null
        ? null
        : ref.read(skillCatalogProvider).value?.byId(picked)?.kpId ?? picked;
    final stuck = [...snapshot.stuck]
      ..sort((a, b) {
        final at = snapshot.mastery[a]?.lastAt;
        final bt = snapshot.mastery[b]?.lastAt;
        if (at == null || bt == null) return 0;
        return bt.compareTo(at);
      });
    final target = selected ?? stuck.firstOrNull;
    final chain = target == null
        ? const <String>[]
        : snapshot.graph.remedialChain(target, snapshot.mastery);
    if (chain.length < 2) {
      showAppToast(context, l10n.graphBlockerNone, tone: AppTone.success);
      return;
    }
    final canvasIsMap = _modeFor(context) == _GraphMode.map;
    setState(() {
      _chain = chain;
      _chainToken++;
      // 补学链是章级的：在地图上切到章级图来画；列表里没有连线，维持原样
      if (_skills && canvasIsMap) {
        _skillsBeforeChain = true;
        _skills = false;
      }
    });
    // 最前面的那个就是真正的漏洞：选中它，详情里直接能练
    _select(chain.first);
    showAppToast(
      context,
      l10n.graphBlockerFound(ref.read(kpNameProvider)(chain.first)),
      tone: AppTone.corrective,
      icon: AppIcons.filled(AppIcons.route),
    );
  }

  /// 关掉补学链的路径，回到找卡点之前的视图（原来开着「展开细则」就恢复局部细则图）。
  void _closeChain() {
    setState(() {
      _chain = const [];
      final restore = _skillsBeforeChain;
      _skillsBeforeChain = null;
      if (restore != null) _skills = restore;
    });
  }

  /// 学完这一章的细则之后能接着学的别的章（教材顺序）。
  List<String> _successorsOf(
    String kpId,
    KnowledgeCatalog catalog,
    SkillCatalog skills,
  ) {
    final order = {
      for (var i = 0; i < catalog.all.length; i++) catalog.all[i].id: i,
    };
    return skills.successorKps(kpId).where(order.containsKey).toList()
      ..sort((a, b) => order[a]!.compareTo(order[b]!));
  }

  /// 展开细则之后的内容：地图或列表。
  Widget _skillContent({
    required KnowledgeCatalog catalog,
    required SkillCatalog skills,
    required _GraphMode mode,
    required LearningSnapshot? snapshot,
    required String? selectedId,
    required String Function(String) nameOf,
    required double obscuredRight,
  }) {
    if (mode == _GraphMode.list) {
      return SkillList(
        points: catalog.all,
        catalog: skills,
        snapshot: snapshot,
        kpName: nameOf,
        onSelect: _select,
        selected: selectedId,
        gradeFilter: _grade,
        termFilter: _term,
        weakOnly: _weakOnly,
      );
    }
    final scope = catalog.all
        .where(
          (p) =>
              (_grade == null || p.grade == _grade) &&
              (_term == null || p.term == _term),
        )
        .toList();
    final focused = _grade == null
        ? null
        : catalog.byId(_initialFocus ?? '') ?? scope.firstOrNull;
    _shownFocus = focused?.id;
    if (focused != null &&
        (_localLayoutId != focused.id || !identical(_localSkillsFor, skills))) {
      _localSkillsFor = skills;
      _localLayoutId = focused.id;
      _localLayout = SkillLayout.focused(point: focused, allSkills: skills.all);
    }
    // 上一章 / 下一章：在筛选范围里走；当前章不在范围里（从别的年级跳过来的）就按全部目录的顺序走
    final order = scope.any((p) => p.id == focused?.id) ? scope : catalog.all;
    final index = order.indexWhere((p) => p.id == focused?.id);
    void move(int to) {
      setState(() {
        _initialFocus = order[to].id;
        _trailFrom = null;
      });
      _select(null);
    }

    final backTo = _trailFrom != null && _trailFrom != focused?.id
        ? _trailFrom
        : null;
    final successors = focused == null
        ? const <String>[]
        : _successorsOf(focused.id, catalog, skills);
    final l10n = context.l10n;

    final map = SkillMap(
      layout: focused == null ? _skillLayoutOf(catalog, skills) : _localLayout!,
      catalog: skills,
      points: {for (final p in catalog.all) p.id: p},
      snapshot: snapshot,
      kpName: nameOf,
      onSelect: _select,
      onBackgroundTap: () => _select(null),
      selected: selectedId,
      gradeFilter: _grade,
      termFilter: _term,
      weakOnly: _weakOnly,
      obscuredRight: obscuredRight,
      local: focused != null,
    );
    return Column(
      children: [
        // 一行：上一章、标题（跳转来的有「返回」）、右边是学完之后能接着学的章、下一章；
        // 窗口窄了右边的胶囊自己换行，这一行变高。地图的高度宝贵，不单独占一行
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.l,
            AppSpacing.s,
            AppSpacing.l,
            AppSpacing.s,
          ),
          child: Row(
            children: [
              if (focused != null) ...[
                AppIconButton(
                  tooltip: l10n.graphPreviousTopic,
                  icon: AppIcons.chevronLeft,
                  onPressed: index > 0 ? () => move(index - 1) : null,
                ),
                Flexible(
                  child: Text(
                    l10n.graphLocalScope(
                      nameOf(focused.id),
                      skills.ofKp(focused.id).length,
                    ),
                    style: context.textStyles.titleMedium,
                  ),
                ),
                if (backTo != null) ...[
                  const SizedBox(width: AppSpacing.m),
                  HubPill(
                    appearance: HubPillAppearance.graphFilter,
                    icon: AppIcons.chevronLeft,
                    label: l10n.graphBackTo(nameOf(backTo)),
                    onTap: _backToTrail,
                  ),
                ],
                const SizedBox(width: AppSpacing.m),
                Expanded(
                  // 详情面板叠在这一行的右边：它打开时这些胶囊被盖住，面板里自己有后学可以点，
                  // 所以淡出并停止响应（占的位置不变，免得画布的高度跟着选中变）
                  child: IgnorePointer(
                    ignoring: obscuredRight > 0,
                    child: AnimatedOpacity(
                      duration: context.motion(AppMotion.normal),
                      opacity: obscuredRight > 0 ? 0 : 1,
                      child: Wrap(
                        alignment: WrapAlignment.end,
                        spacing: AppSpacing.s,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          if (successors.isNotEmpty)
                            Text(
                              l10n.graphAfterThis,
                              style: context.textStyles.labelMedium?.copyWith(
                                color: HubPalette.onHubMuted,
                              ),
                            ),
                          for (final id in successors.take(_successorChips))
                            HubPill(
                              appearance: HubPillAppearance.graphFilter,
                              label: nameOf(id),
                              onTap: () => _focusChapter(id),
                            ),
                          if (successors.length > _successorChips)
                            HubPill(
                              appearance: HubPillAppearance.graphFilter,
                              label: l10n.graphAfterMore(
                                successors.length - _successorChips,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
                AppIconButton(
                  tooltip: l10n.graphNextTopic,
                  icon: AppIcons.chevronRight,
                  onPressed: index >= 0 && index + 1 < order.length
                      ? () => move(index + 1)
                      : null,
                ),
              ] else
                Expanded(
                  child: Text(
                    l10n.graphExpandSkills,
                    style: context.textStyles.titleMedium,
                  ),
                ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.l),
          child: Align(
            alignment: Alignment.centerLeft,
            child: Text(
              l10n.graphSkillStatusScope,
              style: context.textStyles.bodySmall,
            ),
          ),
        ),
        Expanded(child: map),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final catalog = ref.watch(knowledgeCatalogProvider).value;
    final snapshot = ref.watch(learningSnapshotProvider).value;
    final selectedId = ref.watch(graphSelectionProvider);
    final nameOf = ref.watch(kpNameProvider);
    final wide = context.windowSize.atLeastExpanded;

    ref.listen(graphSelectionProvider, (previous, next) {
      if (next != null && previous == null && !wide) unawaited(_openSheet());
    });

    return Column(
      children: [
        Expanded(
          child: catalog == null
              ? const LoadingView()
              : _body(
                  context,
                  catalog: catalog,
                  snapshot: snapshot,
                  selectedId: selectedId,
                  nameOf: nameOf,
                  wide: wide,
                ),
        ),
      ],
    );
  }

  Widget _body(
    BuildContext context, {
    required KnowledgeCatalog catalog,
    required LearningSnapshot? snapshot,
    required String? selectedId,
    required String Function(String) nameOf,
    required bool wide,
  }) {
    final points = catalog.all;
    final returned = ref.watch(graphReturnFocusProvider);
    if (!_initialized && snapshot != null) {
      _initialized = true;
      _grade = ref.read(studentGradeProvider);
      final month = ref.read(clockProvider).now().month;
      _term = month >= 3 && month <= 8 ? Term.lower : Term.upper;
      final recent =
          snapshot.mastery.values
              .where(
                (m) =>
                    m.lastAt != null &&
                    catalog.byId(m.kpId)?.grade == _grade &&
                    catalog.byId(m.kpId)?.term == _term,
              )
              .toList()
            ..sort((a, b) => b.lastAt!.compareTo(a.lastAt!));
      _initialFocus =
          returned?.kpId ??
          recent.firstOrNull?.kpId ??
          points
              .where((p) => p.grade == _grade && p.term == _term)
              .firstOrNull
              ?.id;
    }
    // 图谱标签页会保留状态，每次从练习返回都接收新的定位，而非只在首次打开处理。
    if (returned != null && !identical(returned, _returnChange)) {
      _returnChange = returned;
      _initialFocus = returned.kpId;
      _trailFrom = null;
      final point = catalog.byId(returned.kpId);
      if (point != null) {
        _grade = point.grade;
        _term = point.term;
      }
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) ref.read(graphReturnFocusProvider.notifier).focus(null);
      });
    }
    final focus = _initialFocus;
    final mode = _modeFor(context);
    final skills = ref.watch(skillCatalogProvider).value;
    final selectedPoint = selectedId == null ? null : catalog.byId(selectedId);
    final selectedSkill = selectedId == null ? null : skills?.byId(selectedId);

    // 前层的详情面板：只有宽窗口、选中了东西才有；窄窗口的详情是从底部升起的面板（_openSheet）
    final Widget? panel = !wide
        ? null
        : selectedSkill != null && skills != null
        ? SkillDetailPanel(
            skill: selectedSkill,
            catalog: skills,
            snapshot: snapshot,
            onSelect: _select,
            onClose: () => _select(null),
            pinActions: true,
          )
        : selectedPoint != null
        ? GraphDetailPanel(
            point: selectedPoint,
            snapshot: snapshot,
            onSelect: _select,
            onClose: () => _select(null),
            pinActions: true,
          )
        : null;
    // 画布被面板盖住的宽度：选中的节点落在这一段里时，画布自己平移把它带出来
    final obscuredRight = panel == null ? 0.0 : GraphNodeArea.obscuredRight;

    // 列表两边留出一点空：地图自己铺满整块
    Widget listed(Widget list) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.l),
      child: list,
    );

    final Widget canvas = _skills && skills != null
        ? mode == _GraphMode.list
              ? listed(
                  _skillContent(
                    catalog: catalog,
                    skills: skills,
                    mode: mode,
                    snapshot: snapshot,
                    selectedId: selectedId,
                    nameOf: nameOf,
                    obscuredRight: obscuredRight,
                  ),
                )
              : _skillContent(
                  catalog: catalog,
                  skills: skills,
                  mode: mode,
                  snapshot: snapshot,
                  selectedId: selectedId,
                  nameOf: nameOf,
                  obscuredRight: obscuredRight,
                )
        : mode == _GraphMode.map
        ? GraphMap(
            layout: _layoutOf(catalog),
            focusId: focus,
            points: {for (final p in points) p.id: p},
            snapshot: snapshot,
            nameOf: nameOf,
            onSelect: _select,
            onBackgroundTap: () => _select(null),
            selected: selectedId,
            gradeFilter: _grade,
            termFilter: _term,
            weakOnly: _weakOnly,
            chain: _chain,
            chainToken: _chainToken,
            obscuredRight: obscuredRight,
          )
        : listed(
            GraphList(
              points: points,
              snapshot: snapshot,
              nameOf: nameOf,
              onSelect: _select,
              selected: selectedId,
              gradeFilter: _grade,
              termFilter: _term,
              weakOnly: _weakOnly,
            ),
          );

    // 舞台的边距和别的枢纽页一样（HubInsets）；筛选块和节点区之间隔一个块间隙
    final insets = HubInsets.of(context);
    return Padding(
      padding: insets.stage,
      child: LayoutBuilder(
        builder: (context, constraints) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            HubPanel(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.l,
                vertical: AppSpacing.s,
              ),
              // 窗口很矮、字号很大时筛选块最多占一半高，超出的在块里滚动，节点区不会被挤没
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: math.max(constraints.maxHeight / 2, 0),
                ),
                child: SingleChildScrollView(
                  child: _filters(context, mode: mode, snapshot: snapshot),
                ),
              ),
            ),
            SizedBox(height: insets.gap),
            Expanded(
              child: GraphNodeArea(
                canvas: canvas,
                panel: panel,
                summary: snapshot == null || snapshot.isEmpty
                    ? null
                    : Text(
                        '${context.l10n.graphChapterSummary}\n${context.l10n.graphSummary(snapshot.countByStatus()[KpStatus.mastered] ?? 0, snapshot.countByStatus()[KpStatus.solid] ?? 0, snapshot.countByStatus()[KpStatus.learning] ?? 0)}',
                        style: context.textStyles.labelMedium,
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// 筛选块里的内容：一排胶囊、图例、没有学情时的提示。
  Widget _filters(
    BuildContext context, {
    required _GraphMode mode,
    required LearningSnapshot? snapshot,
  }) {
    final l10n = context.l10n;
    final month = ref.read(clockProvider).now().month;
    final currentTerm = month >= 3 && month <= 8 ? Term.lower : Term.upper;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Wrap(
          spacing: AppSpacing.s,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            HubPill(
              appearance: HubPillAppearance.graphFilter,
              selected: mode == _GraphMode.map,
              label: l10n.graphModeMap,
              onTap: () => setState(() => _mode = _GraphMode.map),
            ),
            HubPill(
              appearance: HubPillAppearance.graphFilter,
              selected: mode == _GraphMode.list,
              label: l10n.graphModeList,
              onTap: () => setState(() => _mode = _GraphMode.list),
            ),
            HubPill(
              appearance: HubPillAppearance.graphFilter,
              icon: AppIcons.expandMore,
              selected: _skills,
              label: l10n.graphExpandSkills,
              onTap: _toggleSkills,
            ),
            HubPill(
              appearance: HubPillAppearance.graphFilter,
              selected: _grade == null,
              label: l10n.graphFilterAll,
              onTap: () => setState(() {
                _grade = null;
                _term = null;
                _initialFocus = null;
                _trailFrom = null;
                _returnChange = null;
                ref.read(graphReturnFocusProvider.notifier).focus(null);
              }),
            ),
            for (final grade in Grade.values)
              HubPill(
                appearance: HubPillAppearance.graphFilter,
                selected: _grade == grade,
                label: l10n.gradeLabel(grade),
                onTap: () => setState(() {
                  _grade = grade;
                  _term = null;
                  _initialFocus = null;
                  _trailFrom = null;
                  _returnChange = null;
                }),
              ),
            HubPill(
              appearance: HubPillAppearance.graphFilter,
              label: _term == null || _term == currentTerm
                  ? l10n.graphFilterCurrentTerm
                  : _term == Term.upper
                  ? l10n.practiceTermUp
                  : l10n.practiceTermDown,
              selected: _term != null,
              onTap: () => setState(() {
                _grade ??= ref.read(studentGradeProvider);
                _term = _term == null ? currentTerm : null;
              }),
            ),
            HubPill(
              appearance: HubPillAppearance.graphFilter,
              icon: AppIcons.filled(AppIcons.growth),
              selected: _weakOnly,
              label: l10n.graphFilterWeak,
              onTap: () => setState(() => _weakOnly = !_weakOnly),
            ),
            HubPill(
              appearance: HubPillAppearance.graphFilter,
              icon: AppIcons.filled(AppIcons.route),
              selected: _chain.isNotEmpty,
              label: l10n.graphFindBlocker,
              onTap: () => _findBlocker(snapshot),
            ),
            HubPill(
              appearance: HubPillAppearance.graphFilter,
              icon: AppIcons.filled(AppIcons.info),
              selected: _legend,
              label: l10n.graphLegend,
              onTap: () => setState(() => _legend = !_legend),
            ),
          ],
        ),
        if (_returnChange case final change?) ...[
          const SizedBox(height: AppSpacing.s),
          HubPill(
            appearance: HubPillAppearance.graphFilter,
            icon: AppIcons.knowledge,
            onTap: () => _select(change.kpId),
            label: change.before == null
                ? l10n.graphRecentFocus(ref.read(kpNameProvider)(change.kpId))
                : l10n.graphChangedEvidence(
                    ref.read(kpNameProvider)(change.kpId),
                    (change.before! * 100).round(),
                    (change.after * 100).round(),
                  ),
          ),
        ],
        if (_legend) ...[
          const SizedBox(height: AppSpacing.s),
          Wrap(
            spacing: AppSpacing.s,
            runSpacing: AppSpacing.s,
            children: [
              for (final status in KpStatus.values)
                HubGraphLegendItem(
                  label: l10n.kpStatusLabel(status),
                  icon: AppIcons.filled(status.icon),
                  hue: status == KpStatus.notStarted ? null : status.hue,
                ),
            ],
          ),
          if (_skills) ...[
            const SizedBox(height: AppSpacing.xs),
            Text(
              l10n.graphSkillLegend,
              style: context.textStyles.labelMedium?.copyWith(
                color: HubPalette.onHubMuted,
              ),
            ),
          ],
        ],
        if (snapshot != null && snapshot.isEmpty) ...[
          const SizedBox(height: AppSpacing.s),
          AppCallout.hub(
            icon: AppIcons.diagnosis,
            message: l10n.graphColdStartTitle,
            actionLabel: l10n.graphColdStartAction,
            onAction: () => context.go(AppRoutes.practice),
          ),
        ],
      ],
    );
  }
}
