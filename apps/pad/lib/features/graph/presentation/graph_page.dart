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
import '../domain/graph_initial_selection.dart';
import 'graph_selection.dart';
import 'widgets/graph_detail_panel.dart';
import 'widgets/graph_legend.dart';
import 'widgets/graph_list.dart';
import 'widgets/graph_map.dart';
import 'widgets/graph_stage.dart';
import 'widgets/skill_detail_panel.dart';
import 'widgets/skill_list.dart';
import 'widgets/skill_map.dart';

enum _GraphMode { map, list }

/// AI 知识图谱：一科的地图（默认初中数学；筛选栏的科目胶囊和练习页共用当前科目），按掌握情况着色。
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
  bool _initialSelectionApplied = false;
  int _selectionRequest = 0;
  String? _pendingReturnedSelection;
  String? _initialFocus;
  MasteryChange? _returnChange;
  bool _weakOnly = false;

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

  /// 被盖住或翻到别的页（`TickerMode` 关着）时，数据再怎么变也不重建：沿用最后一次建好的界面，
  /// 回到前台时补一次（docs/tech/performance.md 规则 7）。后台期间什么都没变，回来时连这一次也省了。
  Widget? _frozen;

  /// 上一次 build 时在不在前台；最后一次真正建界面时是不是真的在这一页上（前台且地址对）。
  var _wasShown = true;
  var _builtVisible = false;

  /// 后台期间有过 build（数据、尺寸或状态变了），回到前台要重建。
  var _dirty = false;

  /// 最后一次真正建界面用的输入，用来判断回前台时要不要重建。
  ({
    KnowledgeCatalog? catalog,
    LearningSnapshot? snapshot,
    String? selectedId,
    Object nameOf,
    MasteryChange? returned,
    SkillCatalog? skills,
    WindowSizeClass windowSize,
    double textScale,
  })?
  _builtFrom;

  /// 布局只和目录有关，目录不变就不重算。
  KnowledgeCatalog? _layoutFor;
  GraphLayout? _layout;
  SkillCatalog? _skillLayoutFor;
  KnowledgeCatalog? _skillLayoutCatalog;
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
    // 换科目时目录换了、细则表没换：两个都要对上
    if (!identical(_skillLayoutFor, skills) ||
        !identical(_skillLayoutCatalog, catalog)) {
      _skillLayoutFor = skills;
      _skillLayoutCatalog = catalog;
      _skillLayout = SkillLayout.compute(catalog.all, skills.ofKp);
    }
    return _skillLayout!;
  }

  /// 换了科目：地图换成那一科，选中、局部图、补学链、返回的定位都清掉，像第一次打开一样重新定位。
  void _resetForSubject() {
    setState(() {
      _initialized = false;
      _initialSelectionApplied = false;
      _initialFocus = null;
      _trailFrom = null;
      _shownFocus = null;
      _chain = const [];
      final restore = _skillsBeforeChain;
      _skillsBeforeChain = null;
      if (restore != null) _skills = restore;
      _returnChange = null;
      _pendingReturnedSelection = null;
    });
    _selectionRequest++;
    ref.read(graphSelectionProvider.notifier).select(null);
  }

  /// 这一科有章的年级（年级下拉只列这些）。
  static List<Grade> _gradesOf(KnowledgeCatalog catalog) => [
    for (final g in Grade.values)
      if (catalog.all.any((p) => p.grade == g)) g,
  ];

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
    // 手动操作优先，取消尚未提交的默认选中请求。
    _selectionRequest++;
    if (_skills && id != null && _grade != null) {
      final kp = ref.read(skillCatalogProvider).value?.byId(id)?.kpId ?? id;
      if (ref.read(knowledgeCatalogProvider).value?.byId(kp) != null) {
        _focusChapter(kp);
      }
    }
    ref.read(graphSelectionProvider.notifier).select(id);
  }

  void _scheduleSelection(
    String chapter,
    SkillCatalog skills, {
    bool replace = false,
  }) {
    final request = ++_selectionRequest;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || request != _selectionRequest) return;
      if (!replace && ref.read(graphSelectionProvider) != null) return;
      final id = _skills
          ? skills.ofKp(chapter).firstOrNull?.id ?? chapter
          : chapter;
      _select(id);
    });
  }

  void _tapNode(String id) {
    _select(ref.read(graphSelectionProvider) == id ? null : id);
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
    // 卡点只看这一科的（学情是九科一张表）
    final catalog = ref.read(subjectCatalogProvider);
    final stuck =
        [
          for (final id in snapshot.stuck)
            if (catalog?.byId(id) != null) id,
        ]..sort((a, b) {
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
        onSelect: _tapNode,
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
    final map = SkillMap(
      layout: focused == null ? _skillLayoutOf(catalog, skills) : _localLayout!,
      catalog: skills,
      points: {for (final p in catalog.all) p.id: p},
      snapshot: snapshot,
      kpName: nameOf,
      onSelect: _tapNode,
      onBackgroundTap: () => _select(null),
      selected: selectedId,
      gradeFilter: _grade,
      termFilter: _term,
      weakOnly: _weakOnly,
      obscuredRight: obscuredRight,
      local: focused != null,
    );
    return map;
  }

  /// 局部章节导航与筛选同处工具栏，画布不为它预留标题行。
  List<Widget> _chapterControls(KnowledgeCatalog catalog, SkillCatalog skills) {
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
    if (focused == null) return const [];
    final order = scope.any((p) => p.id == focused.id) ? scope : catalog.all;
    final index = order.indexWhere((p) => p.id == focused.id);
    void move(int to) {
      setState(() {
        _initialFocus = order[to].id;
        _trailFrom = null;
      });
      _select(null);
    }

    final nameOf = ref.read(kpNameProvider);
    final l10n = context.l10n;
    final backTo = _trailFrom != null && _trailFrom != focused.id
        ? _trailFrom
        : null;
    final successors = _successorsOf(focused.id, catalog, skills);
    return [
      ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: context.scaled(AppSizes.graphChapterNavigationWidth),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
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
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: context.textStyles.titleSmall,
              ),
            ),
            AppIconButton(
              tooltip: l10n.graphNextTopic,
              icon: AppIcons.chevronRight,
              onPressed: index >= 0 && index + 1 < order.length
                  ? () => move(index + 1)
                  : null,
            ),
          ],
        ),
      ),
      if (backTo != null)
        HubPill(
          appearance: HubPillAppearance.graphFilter,
          icon: AppIcons.chevronLeft,
          label: l10n.graphBackTo(nameOf(backTo)),
          onTap: _backToTrail,
        ),
      if (successors.isNotEmpty)
        Text(
          l10n.graphAfterThis,
          style: context.textStyles.labelMedium?.copyWith(
            color: HubPalette.onHubMuted,
          ),
        ),
      for (final id in successors)
        HubPill(
          appearance: HubPillAppearance.graphFilter,
          label: nameOf(id),
          onTap: () {
            _focusChapter(id);
            _select(null);
          },
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    // 先读：回到前台（开关变了）时这里会重新走一遍
    final shown = TickerMode.valuesOf(context).enabled;
    // 在这一页上：前台，而且地址就是图谱（翻页拖动中前台已经开了，地址要等翻定才变）
    final visible =
        shown &&
        GoRouter.of(context).routeInformationProvider.value.uri.path ==
            AppRoutes.graph;
    final catalog = ref.watch(subjectCatalogProvider);
    final subject = ref.watch(practiceSubjectProvider);
    final snapshot = ref.watch(learningSnapshotProvider).value;
    final selectedId = ref.watch(graphSelectionProvider);
    final nameOf = ref.watch(kpNameProvider);
    // 这两个只有 _body 用，但必须在这里读：Riverpod 只认最近一次 build 里读过的，
    // 沿用旧界面的那几次 build 要是不读，后台期间它们变了就没人知道
    final returned = ref.watch(graphReturnFocusProvider);
    final skills = ref.watch(skillCatalogProvider).value;
    final windowSize = context.windowSize;
    final textScale = MediaQuery.textScalerOf(context).scale(1);
    final wide = windowSize.atLeastExpanded;

    ref.listen(graphSelectionProvider, (previous, next) {
      if (next != null && previous == null && !wide) unawaited(_openSheet());
    });
    ref.listen(practiceSubjectProvider, (previous, next) {
      if (previous != next) _resetForSubject();
    });

    // 看不见就不重建（第一次还是要建，翻到这一页时才不会卡一下）
    final frozen = _frozen;
    final from = _builtFrom;
    if (frozen != null && from != null) {
      final changed =
          !identical(catalog, from.catalog) ||
          !identical(snapshot, from.snapshot) ||
          selectedId != from.selectedId ||
          !identical(nameOf, from.nameOf) ||
          !identical(returned, from.returned) ||
          !identical(skills, from.skills) ||
          windowSize != from.windowSize ||
          textScale != from.textScale;
      if (!shown) {
        // 刚翻走那一次 build 只是开关变了；已经在后台又来 build，就是数据、尺寸或状态变了
        if (changed || !_wasShown) _dirty = true;
        _wasShown = false;
        return frozen;
      }
      if (!_wasShown && _builtVisible && !_dirty && !changed) {
        // 刚回到前台，后台期间什么都没变，冻住的又是在这一页上建的：沿用
        _wasShown = true;
        return frozen;
      }
    }
    _wasShown = shown;
    _builtVisible = visible;
    _dirty = false;
    _builtFrom = (
      catalog: catalog,
      snapshot: snapshot,
      selectedId: selectedId,
      nameOf: nameOf,
      returned: returned,
      skills: skills,
      windowSize: windowSize,
      textScale: textScale,
    );

    return _frozen = Column(
      children: [
        Expanded(
          child: catalog == null
              ? const LoadingView()
              : _body(
                  context,
                  catalog: catalog,
                  subject: subject,
                  snapshot: snapshot,
                  selectedId: selectedId,
                  nameOf: nameOf,
                  returned: returned,
                  skills: skills,
                  visible: visible,
                  wide: wide,
                ),
        ),
      ],
    );
  }

  Widget _body(
    BuildContext context, {
    required KnowledgeCatalog catalog,
    required Subject subject,
    required LearningSnapshot? snapshot,
    required String? selectedId,
    required String Function(String) nameOf,
    required MasteryChange? returned,
    required SkillCatalog? skills,
    required bool visible,
    required bool wide,
  }) {
    final points = catalog.all;
    final grades = _gradesOf(catalog);
    if (!_initialized && snapshot != null) {
      _initialized = true;
      _grade = nearestGrade(grades, ref.read(studentGradeProvider));
      final month = ref.read(clockProvider).now().month;
      _term = month >= 3 && month <= 8 ? Term.lower : Term.upper;
      _initialFocus =
          returned?.kpId ??
          initialGraphChapter(
            snapshot,
            grade: _grade!,
            term: _term!,
            subject: subject,
          );
      final initial = catalog.byId(_initialFocus ?? '');
      if (initial != null) {
        _grade = initial.grade;
        _term = initial.term;
      }
    }
    // 图谱标签页会保留状态，每次从练习返回都接收新的定位，而非只在首次打开处理。
    if (returned != null && !identical(returned, _returnChange)) {
      _returnChange = returned;
      _initialFocus = returned.kpId;
      _trailFrom = null;
      final point = catalog.byId(returned.kpId);
      if (point != null) {
        _pendingReturnedSelection = point.id;
        _grade = point.grade;
        _term = point.term;
      }
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) ref.read(graphReturnFocusProvider.notifier).focus(null);
      });
    }
    if (visible && snapshot != null && skills != null) {
      final pending = _pendingReturnedSelection;
      if (pending != null) {
        _pendingReturnedSelection = null;
        _initialSelectionApplied = true;
        _scheduleSelection(pending, skills, replace: true);
      } else if (!_initialSelectionApplied) {
        _initialSelectionApplied = true;
        final month = ref.read(clockProvider).now().month;
        final chapter = selectedId == null
            ? initialGraphChapter(
                snapshot,
                grade: nearestGrade(grades, ref.read(studentGradeProvider)),
                term: month >= 3 && month <= 8 ? Term.lower : Term.upper,
                subject: subject,
              )
            : skills.byId(selectedId)?.kpId ?? selectedId;
        final point = chapter == null ? null : catalog.byId(chapter);
        if (point != null) {
          _initialFocus = point.id;
          _grade = point.grade;
          _term = point.term;
          if (selectedId == null) _scheduleSelection(point.id, skills);
        }
      }
    }
    // 年级下拉只列这一科有的年级：选着的年级这一科没有（从别的科目切过来）时换成最近的一个
    if (_grade case final grade? when !grades.contains(grade)) {
      _grade = nearestGrade(grades, grade);
    }
    final focus = _initialFocus;
    final mode = _modeFor(context);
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
            bounded: true,
          )
        : selectedPoint != null
        ? GraphDetailPanel(
            point: selectedPoint,
            snapshot: snapshot,
            onSelect: _select,
            bounded: true,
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
            onSelect: _tapNode,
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
              onSelect: _tapNode,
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
            ConstrainedBox(
              key: const ValueKey('graph-filters'),
              constraints: BoxConstraints(
                maxHeight: math.max(constraints.maxHeight / 2, 0),
              ),
              child: SingleChildScrollView(
                child: _filters(
                  context,
                  mode: mode,
                  snapshot: snapshot,
                  catalog: catalog,
                  subject: subject,
                  grades: grades,
                  skills: skills,
                ),
              ),
            ),
            SizedBox(height: insets.gap),
            Expanded(
              child: GraphNodeArea(
                canvas: canvas,
                panel: panel,
                legend: const GraphLegend(),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// 透明工具栏：通用下拉、筛选、章节导航与没有学情时的提示。
  Widget _filters(
    BuildContext context, {
    required _GraphMode mode,
    required LearningSnapshot? snapshot,
    required KnowledgeCatalog catalog,
    required Subject subject,
    required List<Grade> grades,
    required SkillCatalog? skills,
  }) {
    final l10n = context.l10n;
    final month = ref.read(clockProvider).now().month;
    final currentTerm = month >= 3 && month <= 8 ? Term.lower : Term.upper;
    Widget filterSelect<T>({
      required Key key,
      required String label,
      required T value,
      required List<AppSelectItem<T>> items,
      required ValueChanged<T> onChanged,
    }) => AppSelect<T>(
      key: key,
      label: label,
      value: value,
      items: items,
      onChanged: onChanged,
      triggerBuilder: (context, text, onTap) => HubPill(
        appearance: HubPillAppearance.graphFilter,
        label: text,
        trailingIcon: AppIcons.expandMore,
        onTap: onTap,
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        HubSwipeLock(
          child: SingleChildScrollView(
            key: const ValueKey('graph-toolbar-scroll'),
            scrollDirection: Axis.horizontal,
            child: Row(
              spacing: AppSpacing.s,
              mainAxisSize: MainAxisSize.min,
              children: [
                const SubjectSelect(graphFilter: true),
                filterSelect<_GraphMode>(
                  key: const ValueKey('graph-view-select'),
                  label: l10n.graphViewSelect,
                  value: mode,
                  items: [
                    AppSelectItem(
                      value: _GraphMode.map,
                      label: l10n.graphModeMap,
                    ),
                    AppSelectItem(
                      value: _GraphMode.list,
                      label: l10n.graphModeList,
                    ),
                  ],
                  onChanged: (value) => setState(() => _mode = value),
                ),
                filterSelect<Grade?>(
                  key: const ValueKey('graph-grade-select'),
                  label: l10n.graphGradeSelect,
                  value: _grade,
                  items: [
                    AppSelectItem(value: null, label: l10n.graphFilterAll),
                    for (final grade in grades)
                      AppSelectItem(
                        value: grade,
                        label: l10n.gradeLabel(grade),
                      ),
                  ],
                  onChanged: (grade) => setState(() {
                    _grade = grade;
                    _term = null;
                    _initialFocus = null;
                    _trailFrom = null;
                    _returnChange = null;
                    ref.read(graphReturnFocusProvider.notifier).focus(null);
                  }),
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
                  label: _term == null || _term == currentTerm
                      ? l10n.graphFilterCurrentTerm
                      : _term == Term.upper
                      ? l10n.practiceTermUp
                      : l10n.practiceTermDown,
                  selected: _term != null,
                  onTap: () => setState(() {
                    _grade ??= nearestGrade(
                      grades,
                      ref.read(studentGradeProvider),
                    );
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
                if (_skills && skills != null && mode == _GraphMode.map)
                  ..._chapterControls(catalog, skills),
              ],
            ),
          ),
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
        if (snapshot != null && snapshot.isEmptyFor(subject)) ...[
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
