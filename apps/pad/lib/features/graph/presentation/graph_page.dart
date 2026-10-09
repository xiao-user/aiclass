import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router/app_routes.dart';
import '../../../design_system/design_system.dart';
import '../../../l10n/l10n.dart';
import '../../../shared/data/knowledge_catalog.dart';
import '../../../shared/domain/enums.dart';
import '../../learning/learning.dart';
import 'graph_selection.dart';
import 'widgets/graph_detail_panel.dart';
import 'widgets/graph_list.dart';
import 'widgets/graph_map.dart';

enum _GraphMode { map, list }

/// AI 知识图谱：整个初中数学的地图，按掌握情况着色。
///
/// 点一个知识点看它的状态、原因、前置和后续，一键「练这个」；「找卡点」沿着前置关系往回追，
/// 指出真正的漏洞。窄窗口和大字号自动用列表视图。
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
  List<String> _chain = const [];
  int _chainToken = 0;
  bool _sheetOpen = false;

  /// 布局只和目录有关，目录不变就不重算。
  KnowledgeCatalog? _layoutFor;
  GraphLayout? _layout;

  GraphLayout _layoutOf(KnowledgeCatalog catalog) {
    if (!identical(_layoutFor, catalog)) {
      _layoutFor = catalog;
      _layout = GraphLayout.compute(catalog.all);
    }
    return _layout!;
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
          final point = id == null ? null : catalog?.byId(id);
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
    final selected = ref.read(graphSelectionProvider);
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

    return AppScaffold(
      title: Text(l10n.graphTitle),
      body: catalog == null
          ? const LoadingView()
          : _body(
              context,
              catalog: catalog,
              snapshot: snapshot,
              selectedId: selectedId,
              nameOf: nameOf,
              wide: wide,
            ),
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
    final selectedPoint = selectedId == null ? null : catalog.byId(selectedId);

    final Widget content = mode == _GraphMode.map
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

    final counts = snapshot?.countByStatus();
    return Column(
      children: [
        PageBody(
          padding: PageBody.paddingFor(context.windowSize)
              .copyWith(top: AppSpacing.s, bottom: AppSpacing.s),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                spacing: AppSpacing.s,
                runSpacing: AppSpacing.s,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  AppSegmented<_GraphMode>(
                    selected: mode,
                    onChanged: (m) => setState(() => _mode = m),
                    segments: [
                      AppSegment(
                        value: _GraphMode.map,
                        label: l10n.graphModeMap,
                      ),
                      AppSegment(
                        value: _GraphMode.list,
                        label: l10n.graphModeList,
                      ),
                    ],
                  ),
                  AppChip(
                    label: l10n.graphFilterAll,
                    selected: _grade == null,
                    onPressed: () => setState(() => _grade = null),
                  ),
                  for (final grade in Grade.values)
                    AppChip(
                      label: l10n.gradeLabel(grade),
                      selected: _grade == grade,
                      onPressed: () => setState(() => _grade = grade),
                    ),
                  AppChip(
                    label: l10n.graphFilterWeak,
                    icon: AppIcons.growth,
                    selected: _weakOnly,
                    onPressed: () => setState(() => _weakOnly = !_weakOnly),
                  ),
                  AppChip(
                    label: l10n.graphFindBlocker,
                    icon: AppIcons.route,
                    selected: _chain.isNotEmpty,
                    onPressed: () => _findBlocker(snapshot),
                  ),
                  AppChip(
                    label: l10n.graphLegend,
                    icon: AppIcons.info,
                    selected: _legend,
                    onPressed: () => setState(() => _legend = !_legend),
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
              ],
              if (snapshot != null && snapshot.isEmpty) ...[
                const SizedBox(height: AppSpacing.m),
                AppCallout(
                  tone: AppTone.hint,
                  icon: AppIcons.diagnosis,
                  message: l10n.graphColdStartTitle,
                  actionLabel: l10n.graphColdStartAction,
                  onAction: () => context.go(AppRoutes.practice),
                ),
              ] else if (counts != null) ...[
                const SizedBox(height: AppSpacing.s),
                Text(
                  l10n.graphSummary(
                    counts[KpStatus.mastered] ?? 0,
                    counts[KpStatus.solid] ?? 0,
                    counts[KpStatus.learning] ?? 0,
                  ),
                  style: context.textStyles.labelLarge?.copyWith(
                    color: context.colors.onSurfaceVariant,
                  ),
                ),
              ],
            ],
          ),
        ),
        Expanded(
          child: wide && selectedPoint != null
              ? Row(
                  children: [
                    Expanded(child: content),
                    const AppDivider(vertical: true),
                    SizedBox(
                      width: AppSizes.graphPanelWidth,
                      child: SingleChildScrollView(
                        padding: AppInsets.dialog,
                        child: GraphDetailPanel(
                          point: selectedPoint,
                          snapshot: snapshot,
                          onSelect: _select,
                          onClose: () => _select(null),
                        ),
                      ),
                    ),
                  ],
                )
              : content,
        ),
      ],
    );
  }
}
