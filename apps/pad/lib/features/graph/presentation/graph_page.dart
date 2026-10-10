import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router/app_routes.dart';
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
import 'widgets/skill_detail_panel.dart';
import 'widgets/skill_list.dart';
import 'widgets/skill_map.dart';

enum _GraphMode { map, list }

/// AI 知识图谱：整个初中数学的地图，按掌握情况着色。
///
/// 点一个知识点看它的状态、原因、前置和后续，一键「练这个」；「找卡点」沿着前置关系往回追，
/// 指出真正的漏洞。窄窗口和大字号自动用列表视图。「展开细则」把 31 个章级节点展开成它们的细分知识点。
class GraphPage extends ConsumerStatefulWidget {
  const GraphPage({super.key});

  @override
  ConsumerState<GraphPage> createState() => _GraphPageState();
}

class _GraphPageState extends ConsumerState<GraphPage> {
  /// 手动切换的视图；null 表示自动（窄窗口、大字号用列表）。
  _GraphMode? _mode;
  Grade? _grade;
  bool _weakOnly = false;
  bool _legend = false;

  /// 展开细则：31 个章级节点换成它们的细分知识点。
  bool _skills = false;
  List<String> _chain = const [];
  int _chainToken = 0;
  bool _sheetOpen = false;

  /// 布局只和目录有关，目录不变就不重算。
  KnowledgeCatalog? _layoutFor;
  GraphLayout? _layout;
  SkillCatalog? _skillLayoutFor;
  SkillLayout? _skillLayout;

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
    setState(() => _skills = next);
    if (!next && selected != null) {
      final kpId = ref.read(skillCatalogProvider).value?.byId(selected)?.kpId;
      if (kpId != null) _select(kpId);
    }
  }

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
    ref.read(graphSelectionProvider.notifier).select(id);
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
      setState(() => _chain = const []);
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
    setState(() {
      _chain = chain;
      _chainToken++;
    });
    // 最前面的那个就是真正的漏洞：选中它，详情里直接能练
    _select(chain.first);
    showAppToast(
      context,
      l10n.graphBlockerFound(ref.read(kpNameProvider)(chain.first)),
      tone: AppTone.corrective,
      icon: AppIcons.route,
    );
  }

  /// 展开细则之后的内容：地图或列表。
  Widget _skillContent({
    required KnowledgeCatalog catalog,
    required SkillCatalog skills,
    required _GraphMode mode,
    required LearningSnapshot? snapshot,
    required String? selectedId,
    required String Function(String) nameOf,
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
        weakOnly: _weakOnly,
      );
    }
    return SkillMap(
      layout: _skillLayoutOf(catalog, skills),
      catalog: skills,
      points: {for (final p in catalog.all) p.id: p},
      snapshot: snapshot,
      kpName: nameOf,
      onSelect: _select,
      onBackgroundTap: () => _select(null),
      selected: selectedId,
      gradeFilter: _grade,
      weakOnly: _weakOnly,
      chain: _chain,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final catalog = ref.watch(knowledgeCatalogProvider).value;
    final snapshot = ref.watch(learningSnapshotProvider).value;
    final selectedId = ref.watch(graphSelectionProvider);
    final nameOf = ref.watch(kpNameProvider);
    final wide = context.windowSize.atLeastExpanded;

    ref.listen(graphSelectionProvider, (previous, next) {
      if (next != null && previous == null && !wide) unawaited(_openSheet());
    });

    final counts = snapshot?.countByStatus();
    return Column(
      children: [
        HubTopBar(
          title: l10n.graphTitle,
          trailing: [
            // 摘要胶囊：已掌握 / 有把握 / 学习中的数量（没有学情时在下面的提示块里）
            if (counts != null &&
                snapshot != null &&
                !snapshot.isEmpty &&
                !context.windowSize.isCompact)
              HubPill(
                glass: true,
                icon: AppIcons.knowledge,
                label: l10n.graphSummary(
                  counts[KpStatus.mastered] ?? 0,
                  counts[KpStatus.solid] ?? 0,
                  counts[KpStatus.learning] ?? 0,
                ),
              ),
          ],
        ),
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
    final l10n = context.l10n;
    final points = catalog.all;
    final mode = _modeFor(context);
    final skills = ref.watch(skillCatalogProvider).value;
    final selectedPoint = selectedId == null ? null : catalog.byId(selectedId);
    final selectedSkill = selectedId == null ? null : skills?.byId(selectedId);

    final Widget content = _skills && skills != null
        ? _skillContent(
            catalog: catalog,
            skills: skills,
            mode: mode,
            snapshot: snapshot,
            selectedId: selectedId,
            nameOf: nameOf,
          )
        : mode == _GraphMode.map
        ? GraphMap(
            layout: _layoutOf(catalog),
            points: {for (final p in points) p.id: p},
            snapshot: snapshot,
            nameOf: nameOf,
            onSelect: _select,
            onBackgroundTap: () => _select(null),
            selected: selectedId,
            gradeFilter: _grade,
            weakOnly: _weakOnly,
            chain: _chain,
            chainToken: _chainToken,
          )
        : GraphList(
            points: points,
            snapshot: snapshot,
            nameOf: nameOf,
            onSelect: _select,
            selected: selectedId,
            gradeFilter: _grade,
            weakOnly: _weakOnly,
          );

    final window = context.windowSize;
    final horizontal = HubInsets.horizontal(window);
    return Column(
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(
            horizontal,
            0,
            horizontal,
            AppSpacing.xs,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                spacing: AppSpacing.s,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  HubPill(
                    glass: true,
                    selected: mode == _GraphMode.map,
                    label: l10n.graphModeMap,
                    onTap: () => setState(() => _mode = _GraphMode.map),
                  ),
                  HubPill(
                    glass: true,
                    selected: mode == _GraphMode.list,
                    label: l10n.graphModeList,
                    onTap: () => setState(() => _mode = _GraphMode.list),
                  ),
                  HubPill(
                    glass: true,
                    icon: AppIcons.expandMore,
                    selected: _skills,
                    label: l10n.graphExpandSkills,
                    onTap: _toggleSkills,
                  ),
                  HubPill(
                    glass: true,
                    selected: _grade == null,
                    label: l10n.graphFilterAll,
                    onTap: () => setState(() => _grade = null),
                  ),
                  for (final grade in Grade.values)
                    HubPill(
                      glass: true,
                      selected: _grade == grade,
                      label: l10n.gradeLabel(grade),
                      onTap: () => setState(() => _grade = grade),
                    ),
                  HubPill(
                    glass: true,
                    icon: AppIcons.growth,
                    selected: _weakOnly,
                    label: l10n.graphFilterWeak,
                    onTap: () => setState(() => _weakOnly = !_weakOnly),
                  ),
                  HubPill(
                    glass: true,
                    icon: AppIcons.route,
                    selected: _chain.isNotEmpty,
                    label: l10n.graphFindBlocker,
                    onTap: () => _findBlocker(snapshot),
                  ),
                  HubPill(
                    glass: true,
                    icon: AppIcons.info,
                    selected: _legend,
                    label: l10n.graphLegend,
                    onTap: () => setState(() => _legend = !_legend),
                  ),
                ],
              ),
              if (_legend) ...[
                const SizedBox(height: AppSpacing.s),
                Wrap(
                  spacing: AppSpacing.s,
                  runSpacing: AppSpacing.s,
                  children: [
                    for (final status in KpStatus.values)
                      TagChip(
                        label: l10n.kpStatusLabel(status),
                        icon: status.icon,
                        tone: status.tone,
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
                AppCallout(
                  tone: AppTone.hint,
                  icon: AppIcons.diagnosis,
                  message: l10n.graphColdStartTitle,
                  actionLabel: l10n.graphColdStartAction,
                  onAction: () => context.go(AppRoutes.practice),
                ),
              ],
            ],
          ),
        ),
        Expanded(
          child: Padding(
            // 画布到坞的距离和别的枢纽页一样（HubInsets.bottom）；画布和详情面板之间同块间隙
            padding: EdgeInsets.fromLTRB(
              horizontal,
              0,
              horizontal,
              HubInsets.bottom(window),
            ),
            child: wide && (selectedPoint != null || selectedSkill != null)
                ? Row(
                    children: [
                      Expanded(child: content),
                      SizedBox(width: HubInsets.gap(window)),
                      SizedBox(
                        width: AppSizes.graphPanelWidth,
                        child: DecoratedBox(
                          decoration: const ShapeDecoration(
                            color: HubPalette.dockFill,
                            shape: RoundedRectangleBorder(
                              borderRadius: AppRadii.panel,
                              side: BorderSide(color: HubPalette.glassStroke),
                            ),
                          ),
                          child: Padding(
                            padding: AppInsets.dialog,
                            child: selectedSkill != null && skills != null
                                ? SkillDetailPanel(
                                    skill: selectedSkill,
                                    catalog: skills,
                                    snapshot: snapshot,
                                    onSelect: _select,
                                    onClose: () => _select(null),
                                    pinActions: true,
                                  )
                                : GraphDetailPanel(
                                    point: selectedPoint!,
                                    snapshot: snapshot,
                                    onSelect: _select,
                                    onClose: () => _select(null),
                                    pinActions: true,
                                  ),
                          ),
                        ),
                      ),
                    ],
                  )
                : content,
          ),
        ),
      ],
    );
  }
}
