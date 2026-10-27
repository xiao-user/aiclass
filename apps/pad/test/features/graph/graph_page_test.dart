import 'package:aiclass_pad/app/router/app_router.dart';
import 'package:aiclass_pad/app/router/app_routes.dart';
import 'package:aiclass_pad/core/utils/clock.dart';
import 'package:aiclass_pad/design_system/design_system.dart';
import 'package:aiclass_pad/features/graph/presentation/graph_selection.dart';
import 'package:aiclass_pad/features/graph/presentation/widgets/graph_list.dart';
import 'package:aiclass_pad/features/graph/presentation/widgets/graph_map.dart';
import 'package:aiclass_pad/features/graph/presentation/widgets/graph_stage.dart';
import 'package:aiclass_pad/features/graph/presentation/widgets/map_bounds.dart';
import 'package:aiclass_pad/features/learning/learning.dart';
import 'package:aiclass_pad/features/practice/presentation/practice_flow_controller.dart';
import 'package:aiclass_pad/shared/data/knowledge_catalog.dart';
import 'package:aiclass_pad/shared/data/settings_providers.dart';
import 'package:aiclass_pad/shared/domain/app_preferences.dart';
import 'package:aiclass_pad/shared/domain/enums.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/app_harness.dart';
import '../../support/graph_controls.dart';
import '../../support/graph_mastery_fixture.dart';

/// 九年级学生：二次函数卡点（最近错了几次，前置"一元二次方程"、"整式的乘法与因式分解"也弱）。
const _stuck = {
  'm7a-rational': [
    PracticeOutcome.independent,
    PracticeOutcome.independent,
    PracticeOutcome.independent,
    PracticeOutcome.independent,
    PracticeOutcome.independent,
    PracticeOutcome.independent,
  ],
  'm8a-polynomial-mult': [
    PracticeOutcome.wrong,
    PracticeOutcome.wrong,
    PracticeOutcome.wrong,
  ],
  'm9a-quadratic-eq': [
    PracticeOutcome.wrong,
    PracticeOutcome.wrong,
    PracticeOutcome.wrong,
  ],
  'm9a-quadratic-function': [
    PracticeOutcome.wrong,
    PracticeOutcome.independent,
    PracticeOutcome.wrong,
    PracticeOutcome.wrong,
  ],
};

Future<void> _openChapters(AppHarness h, WidgetTester tester) async {
  h.go(AppRoutes.graph);
  await h.settle(24);
  await clearGraphSelection(h);
  final toggle = tester.widget<HubPill>(
    find.ancestor(of: find.text('展开细则'), matching: find.byType(HubPill)),
  );
  if (toggle.selected) {
    await tester.tap(find.text('展开细则'));
    await h.settle(24);
  }
}

void main() {
  testWidgets('六种章状态与图例一一对应，选中不改状态色或学情', (tester) async {
    final h = AppHarness(tester);
    await h.start(
      grade: Grade.grade7,
      overrides: [clockProvider.overrideWithValue(const GraphFixtureClock())],
    );
    final repository = h.container.read(learningRepositoryProvider);
    await tester.runAsync(() => repository.saveMastery(graphMasteryFixture()));
    await _openChapters(h, tester);
    await h.settle(24);
    final hues = <HubHue?>{};
    for (final entry in {
      '有理数': HubHue.blue,
      '有理数的运算': HubHue.coral,
      '整式的加减': HubHue.cyan,
      '一元一次方程': HubHue.emerald,
      '一元一次方程的应用': HubHue.amber,
      '几何图形初步': null,
    }.entries) {
      final node = find
          .ancestor(
            of: find.descendant(
              of: find.byType(GraphMap),
              matching: find.text(entry.key),
            ),
            matching: find.byType(GestureDetector),
          )
          .first;
      final orb = tester.widget<HubGraphOrb>(
        find.descendant(of: node, matching: find.byType(HubGraphOrb)),
      );
      expect(orb.hue, entry.value, reason: entry.key);
      hues.add(orb.hue);
    }
    expect(hues, hasLength(6));
    expect(
      tester
          .widgetList<HubGraphLegendItem>(find.byType(HubGraphLegendItem))
          .map((w) => w.hue)
          .toSet(),
      hues,
    );
    final before = await tester.runAsync(repository.loadMastery);
    await tester.tap(
      find.descendant(of: find.byType(GraphMap), matching: find.text('有理数的运算')),
    );
    await h.settle(24);
    final selected = tester
        .widgetList<HubGraphOrb>(find.byType(HubGraphOrb))
        .singleWhere((orb) => orb.selected);
    expect(selected.hue, HubHue.coral);
    expect(await tester.runAsync(repository.loadMastery), before);
    await h.finish();
  });

  testWidgets('图谱保留紧凑深色筛选与触控，功能状态使用 Central 填充图标', (tester) async {
    final h = AppHarness(tester);
    await h.start();
    await h.practiced({
      'm7a-rational': [PracticeOutcome.independent],
    });
    await _openChapters(h, tester);
    await h.settle(24);

    Finder pill(String label) =>
        find.ancestor(of: find.text(label), matching: find.byType(HubPill));
    final toolbar = find.byKey(const ValueKey('graph-filters'));
    expect(find.byKey(const ValueKey('graph-view-select')), findsOneWidget);
    expect(find.byKey(const ValueKey('graph-grade-select')), findsOneWidget);
    // 下拉直接使用现有筛选胶囊：颜色、形状、字号、视觉高和内边距完全共用。
    final neighbor = tester.widget<DecoratedBox>(
      find
          .descendant(of: pill('薄弱点'), matching: find.byType(DecoratedBox))
          .first,
    );
    final neighborText = tester.widget<Text>(find.text('薄弱点'));
    for (final key in ['graph-view-select', 'graph-grade-select']) {
      final select = find.byKey(ValueKey(key));
      final trigger = find.descendant(
        of: select,
        matching: find.byType(HubPill),
      );
      expect(trigger, findsOneWidget);
      final box = find
          .descendant(of: trigger, matching: find.byType(DecoratedBox))
          .first;
      expect(tester.widget<DecoratedBox>(box).decoration, neighbor.decoration);
      expect(tester.getSize(box).height, AppSizes.hubPillHeight);
      final text = tester.widget<Text>(
        find.descendant(of: trigger, matching: find.byType(Text)),
      );
      expect(text.style, neighborText.style);
      final glyph = tester.widget<Icon>(
        find.descendant(of: trigger, matching: find.byType(Icon)),
      );
      expect(glyph.icon, AppIcons.expandMore);
      expect(glyph.size, AppIconSizes.xs);
      expect(glyph.color, HubPalette.onHub);
    }
    final viewWidth = tester
        .getSize(find.byKey(const ValueKey('graph-view-select')))
        .width;
    final gradeWidth = tester
        .getSize(find.byKey(const ValueKey('graph-grade-select')))
        .width;
    expect(viewWidth, lessThan(gradeWidth), reason: '文字自然宽度，不再固定两个控件同宽');
    expect(
      tester.getSize(find.byKey(const ValueKey('graph-view-select'))).height,
      greaterThanOrEqualTo(AppSizes.minTouchTarget),
    );
    expect(
      find.descendant(of: toolbar, matching: find.byType(HubPanel)),
      findsNothing,
    );
    expect(find.text('图例'), findsNothing);
    expect(find.textContaining('全图 · 章级统计'), findsNothing);
    expect(find.textContaining('节点颜色表示'), findsNothing);
    expect(find.byType(HubGraphLegendItem), findsNWidgets(6));
    final icon = tester.widget<Icon>(
      find.descendant(of: pill('展开细则'), matching: find.byType(Icon)),
    );
    expect(icon.icon, AppIcons.expandMore);
    expect(icon.size, AppIconSizes.xs);
    for (final entry in {
      '薄弱点': AppIcons.growth,
      '找卡点': AppIcons.route,
    }.entries) {
      final glyph = tester.widget<Icon>(
        find.descendant(of: pill(entry.key), matching: find.byType(Icon)),
      );
      expect(glyph.icon, AppIcons.filled(entry.value));
      expect(glyph.icon?.fontFamily, 'CentralIcons');
    }
    expect(
      find.descendant(
        of: find.byType(GraphMap),
        matching: find.byType(HubGraphOrb),
      ),
      findsWidgets,
    );

    await selectGraphOption(tester, h, '列表');
    await h.settle(24);
    expect(find.byType(GraphList), findsOneWidget);
    await h.finish();
  });

  testWidgets('默认当前年级本学期；练习返回已打开的图谱也聚焦真实变化，全部恢复全览', (tester) async {
    final h = AppHarness(tester);
    await h.start(grade: Grade.grade9);
    await _openChapters(h, tester);
    await h.settle(24);
    var map = tester.widget<GraphMap>(find.byType(GraphMap));
    expect(map.gradeFilter, Grade.grade9);
    expect(map.termFilter, Term.upper);
    expect(map.layout.edges, hasLength(51));
    h.container.read(graphSelectionProvider.notifier).select('m9a-circle');
    await h.settle(12);
    h.go(AppRoutes.practice);
    await h.settle(12);
    h.container
        .read(graphReturnFocusProvider.notifier)
        .focus(
          const MasteryChange(
            kpId: 'm9a-quadratic-function',
            before: 0.4,
            after: 0.55,
            statusBefore: KpStatus.learning,
            statusAfter: KpStatus.learning,
          ),
        );
    await _openChapters(h, tester);
    await h.settle(24);
    map = tester.widget<GraphMap>(find.byType(GraphMap));
    expect(map.focusId, 'm9a-quadratic-function');
    expect(map.selected, isNull, reason: '旧详情不会遮挡新变化');
    expect(find.textContaining('40% → 55%'), findsOneWidget);
    expect(map.layout.edges, hasLength(51));
    await selectGraphOption(tester, h, '全部');
    await h.settle(10);
    map = tester.widget<GraphMap>(find.byType(GraphMap));
    expect(map.focusId, isNull);
    expect(map.gradeFilter, isNull);
    expect(map.termFilter, isNull);
    expect(find.textContaining('40% → 55%'), findsNothing);
    await h.finish();
  });

  group('地图', () {
    testWidgets('新学生：所有章都在，全是"未学"，提示做一组小测点亮图谱', (tester) async {
      final h = AppHarness(tester);
      await h.start();
      await _openChapters(h, tester);
      await h.settle(24);

      expect(find.text('AI 知识图谱'), findsNothing);
      // 31 个知识点，每个都有名字
      for (final name in ['有理数', '三角形', '二次函数', '投影与视图', '概率初步']) {
        expect(find.text(name), findsOneWidget, reason: name);
      }
      // 六列：七上、七下、八上、八下、九上、九下
      expect(find.text('七年级上册'), findsOneWidget);
      expect(find.text('九年级下册'), findsOneWidget);
      expect(find.text('做一组 6 题的小测，点亮你的图谱'), findsOneWidget);

      await tester.tap(find.text('开始小测'));
      await h.settle(24);
      expect(find.text('摸底小测'), findsWidgets);
      await h.finish();
    });

    testWidgets('点一个知识点：横屏右边出现详情，说明为什么、前置、后续，可以练', (tester) async {
      final h = AppHarness(tester);
      await h.start(grade: Grade.grade9);
      await h.practiced(_stuck, difficulty: 3);
      await _openChapters(h, tester);
      await h.settle(24);
      expect(find.textContaining('已掌握'), findsWidgets);

      await tester.tap(find.text('二次函数'));
      await h.settle(24);
      expect(find.text('卡点'), findsWidgets);
      expect(find.text('为什么'), findsOneWidget);
      expect(find.textContaining('最近 4 次错了 3 次'), findsOneWidget);
      expect(find.textContaining('前置「'), findsOneWidget);
      expect(find.text('前置知识'), findsOneWidget);
      // 二次函数后面没有别的知识点了；点它的前置"一元二次方程"，后续里就有它
      expect(find.text('学了它之后能学'), findsNothing);
      // 有薄弱的前置：主按钮变成"先补……"
      expect(find.textContaining('先补「'), findsWidgets);
      expect(find.text('看这一章的题'), findsOneWidget);
      // 点节点有"嗒"的一声
      expect(h.feedback.player.sounds, contains(AppSound.select));

      await tester.tap(find.text('一元二次方程').first);
      await h.settle(20);
      expect(find.text('学了它之后能学'), findsOneWidget);

      // 关掉详情
      await dismissGraphDetails(tester);
      await h.settle(20);
      expect(find.text('为什么'), findsNothing);
      await h.finish();
    });

    testWidgets('「练这个」开始这个知识点（或先补的前置）的练习', (tester) async {
      final h = AppHarness(tester);
      await h.start(grade: Grade.grade9);
      await _openChapters(h, tester);
      await h.settle(24);

      await tester.tap(find.text('勾股定理'));
      await h.settle(20);
      await tester.tap(find.text('练这个'));
      await h.settle(40);
      expect(find.text('检查'), findsOneWidget);
      final flow = h.container.read(practiceFlowProvider) as FlowActive;
      expect(flow.session.plan.focusKp, 'm8b-pythagorean');
      await h.finish();
    });

    testWidgets('完整详情保留，蓝色内容块内的练习操作可滚动到达', (tester) async {
      final h = AppHarness(tester);
      await h.start(grade: Grade.grade9);
      await h.practiced(_stuck, difficulty: 3);
      await _openChapters(h, tester);
      await h.settle(24);
      await tester.tap(find.text('二次函数'));
      await h.settle(24);

      final button = find.widgetWithText(AppButton, '先补「一元二次方程」');
      expect(button, findsOneWidget);
      await tester.ensureVisible(button);
      await h.settle(12);
      expect(button.hitTestable(), findsOneWidget);
      final rect = tester.getRect(button);
      expect(rect.bottom, lessThanOrEqualTo(820), reason: '在窗口里');
      expect(
        rect.bottom,
        lessThan(tester.getTopLeft(find.byType(HubDock)).dy),
        reason: '在坞的上面，没被盖住',
      );
      await h.finish();
    });

    testWidgets('找卡点：沿着前置往回追，选中真正的漏洞', (tester) async {
      final h = AppHarness(tester);
      await h.start(grade: Grade.grade9);
      await h.practiced(_stuck, difficulty: 3);
      await _openChapters(h, tester);
      await h.settle(24);

      await tester.tap(find.text('找卡点'));
      await h.settle(30);
      // 补学链从最靠前的薄弱前置开始：整式的乘法与因式分解 → 一元二次方程 → 二次函数
      expect(find.textContaining('是拖后腿的地方'), findsOneWidget);
      expect(find.text('为什么'), findsOneWidget);
      // 再点一次取消
      await tester.tap(find.text('找卡点'));
      await h.settle(10);
      await h.finish();
    });

    testWidgets('选中一章：它的先学、后学不被年级筛选压暗，其余的章淡出；取消选中又按筛选压暗', (tester) async {
      final h = AppHarness(tester);
      await h.start(grade: Grade.grade9);
      await _openChapters(h, tester);
      await h.settle(24);
      final names = h.container.read(kpNameProvider);
      double opacityOf(String kpId) => tester
          .widget<AnimatedOpacity>(
            find
                .ancestor(
                  of: find.descendant(
                    of: find.byType(GraphMap),
                    matching: find.text(names(kpId)),
                  ),
                  matching: find.byType(AnimatedOpacity),
                )
                .first,
          )
          .opacity;

      // 没选中：年级筛选是九年级上学期，七年级、八年级的章压暗
      expect(opacityOf('m9a-quadratic-function'), 1);
      expect(opacityOf('m7a-rational'), lessThan(1));
      expect(opacityOf('m8a-polynomial-mult'), lessThan(1));

      await tester.tap(
        find.descendant(of: find.byType(GraphMap), matching: find.text('二次函数')),
      );
      await h.settle(30);
      final graph = h.container.read(learningSnapshotProvider).value!.graph;
      final related = {
        'm9a-quadratic-function',
        ...graph.ancestors('m9a-quadratic-function'),
        ...graph.descendants('m9a-quadratic-function'),
      };
      expect(related, contains('m8a-polynomial-mult'), reason: '先学里有八年级的章');
      expect(related, isNot(contains('m9a-circle')), reason: '圆与二次函数无关');
      for (final point
          in h.container.read(knowledgeCatalogProvider).value!.all) {
        if (related.contains(point.id)) {
          expect(opacityOf(point.id), 1, reason: '${point.id} 是它的先学或后学');
        } else {
          expect(opacityOf(point.id), lessThan(1), reason: '${point.id} 无关');
        }
      }

      await dismissGraphDetails(tester);
      await h.settle(30);
      expect(opacityOf('m9a-quadratic-function'), 1);
      expect(opacityOf('m8a-polynomial-mult'), lessThan(1));
      await h.finish();
    });

    testWidgets('找卡点：没有卡点时告诉学生"没发现"', (tester) async {
      final h = AppHarness(tester);
      await h.start(grade: Grade.grade9);
      await _openChapters(h, tester);
      await h.settle(24);
      await tester.tap(find.text('找卡点'));
      await h.settle(20);
      expect(find.text('没有发现明显的卡点，继续保持'), findsOneWidget);
      await h.finish();
    });
  });

  group('列表', () {
    testWidgets('手动切到列表：同样的知识点，带状态；点一行选中', (tester) async {
      final h = AppHarness(tester);
      await h.start(grade: Grade.grade9);
      await h.practiced(_stuck, difficulty: 3);
      await _openChapters(h, tester);
      await h.settle(24);
      await selectGraphOption(tester, h, '全部');
      await h.settle(10);

      await selectGraphOption(tester, h, '列表');
      await h.settle(20);
      expect(find.text('七年级上册'), findsOneWidget);
      expect(find.text('有把握'), findsWidgets);
      // 列表是惰性的：九年级的行在屏幕下面，先筛到九年级
      await selectGraphOption(tester, h, '九年级');
      await h.settle(20);
      expect(find.text('卡点'), findsWidgets);

      await tester.tap(find.text('二次函数'));
      await h.settle(20);
      expect(find.text('为什么'), findsOneWidget);
      await h.finish();
    });

    testWidgets('窄窗口自动用列表；年级筛选和"薄弱点"生效', (tester) async {
      final h = AppHarness(tester);
      await h.start(size: const Size(420, 860), grade: Grade.grade9);
      await h.practiced(_stuck, difficulty: 3);
      await _openChapters(h, tester);
      await h.settle(24);
      await selectGraphOption(tester, h, '全部');
      await h.settle(10);

      // 没有地图：列表里有章节编号
      expect(find.text('第一章'), findsWidgets);

      await selectGraphOption(tester, h, '九年级');
      await h.settle(20);
      expect(find.text('九年级上册'), findsOneWidget);
      expect(find.text('七年级上册'), findsNothing);

      await tester.tap(find.text('薄弱点'));
      await h.settle(20);
      // 只剩学习中、卡点、该复习的
      expect(find.text('二次函数'), findsOneWidget);
      expect(find.text('概率初步'), findsNothing);
      await h.finish();
    });

    testWidgets('字号放大到 130% 时自动用列表', (tester) async {
      final h = AppHarness(tester);
      await h.start(grade: Grade.grade9);
      await tester.runAsync(
        () => h.container
            .read(preferencesProvider.notifier)
            .update((p) => p.copyWith(textScale: TextScaleOption.extraLarge)),
      );
      await _openChapters(h, tester);
      await h.settle(24);
      await selectGraphOption(tester, h, '全部');
      await h.settle(10);
      expect(find.text('第一章'), findsWidgets);
      await h.finish();
    });
  });

  group('两个图层：筛选在上，知识节点区在下；详情面板叠在画布上', () {
    Finder panel(HubPanelStyle style) =>
        find.byWidgetPredicate((w) => w is HubPanel && w.style == style);

    /// 地图画布现在的缩放（同一张图选中前后不该变）。
    double mapScale(WidgetTester tester) => tester
        .widget<InteractiveViewer>(find.byType(InteractiveViewer))
        .transformationController!
        .value
        .storage[0];

    testWidgets('筛选块在上、节点区在下：中间隔一个块间隙，节点区撑满剩下的高度', (tester) async {
      final h = AppHarness(tester);
      await h.start(grade: Grade.grade9);
      await _openChapters(h, tester);
      await h.settle(24);

      final insets = HubInsets.resolve(const Size(1180, 820));
      final filter = tester.getRect(
        find.byKey(const ValueKey('graph-filters')),
      );
      final area = tester.getRect(panel(HubPanelStyle.deep));
      expect(
        area.top - filter.bottom,
        closeTo(insets.gap, 0.5),
        reason: '两块之间',
      );
      expect(filter.left, closeTo(insets.horizontal, 0.5));
      expect(area.left, filter.left);
      expect(area.right, filter.right);
      // 筛选块里是显示方式、年级和找卡点；节点区里是地图
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('graph-filters')),
          matching: find.text('找卡点'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: panel(HubPanelStyle.deep),
          matching: find.byType(GraphMap),
        ),
        findsOneWidget,
      );
      // 节点区一直铺到离坞一个下边距的地方
      final dock = tester.getRect(find.byType(HubDock));
      expect(dock.top - area.bottom, closeTo(insets.bottom, 0.5));
      expect(panel(HubPanelStyle.overlay), findsNothing, reason: '没选中时没有前层');
      await h.finish();
    });

    testWidgets('选中一个点：详情面板叠在画布右边，画布不让位、不重新适配', (tester) async {
      final h = AppHarness(tester);
      await h.start(grade: Grade.grade9);
      await h.practiced(_stuck, difficulty: 3);
      await _openChapters(h, tester);
      await h.settle(24);

      final map = find.byType(GraphMap);
      final mapBefore = tester.getRect(map);
      final scaleBefore = mapScale(tester);
      final area = tester.getRect(panel(HubPanelStyle.deep));

      await tester.tap(find.text('二次函数'));
      await h.settle(30);

      final front = tester.getRect(panel(HubPanelStyle.overlay));
      expect(front.width, AppSizes.graphPanelWidth);
      expect(front.right, closeTo(area.right - GraphNodeArea.panelInset, 0.5));
      expect(front.top, closeTo(area.top + GraphNodeArea.panelInset, 0.5));
      expect(
        front.bottom,
        lessThanOrEqualTo(area.bottom - GraphNodeArea.panelInset),
      );
      expect(tester.getRect(map), mapBefore, reason: '画布的大小没变：面板在它上面，不挤它');
      expect(front.overlaps(mapBefore), isTrue);
      expect(
        find.text('为什么').hitTestable(),
        findsOneWidget,
        reason: '面板在画布上面，点得到',
      );
      expect(mapScale(tester), closeTo(scaleBefore, 1e-6), reason: '选中不会改缩放');
      await h.finish();
    });

    testWidgets('选中的点被平移到面板左边，不被盖住', (tester) async {
      final h = AppHarness(tester);
      await h.start(grade: Grade.grade9);
      await _openChapters(h, tester);
      await h.settle(24);

      // 反比例函数在最右边的一列（九年级下册），本来就在面板将要盖住的地方
      final area = tester.getRect(panel(HubPanelStyle.deep));
      final label = find.descendant(
        of: find.byType(GraphMap),
        matching: find.text('反比例函数'),
      );
      expect(
        tester.getRect(label).left,
        greaterThan(area.right - GraphNodeArea.obscuredRight),
        reason: '选中前它在面板将要盖住的地方',
      );
      await tester.tap(label);
      await h.settle(30);
      final front = tester.getRect(panel(HubPanelStyle.overlay));
      final moved = tester.getRect(label);
      expect(moved.right, lessThanOrEqualTo(front.left));
      expect(moved.left, greaterThanOrEqualTo(area.left));
      await h.finish();
    });

    testWidgets('关掉详情：面板滑出，画布不动；再选另一个点，面板再滑入', (tester) async {
      final h = AppHarness(tester);
      await h.start(grade: Grade.grade9);
      await _openChapters(h, tester);
      await h.settle(24);
      final map = find.byType(GraphMap);
      final mapBefore = tester.getRect(map);

      await tester.tap(find.text('勾股定理'));
      await h.settle(30);
      expect(panel(HubPanelStyle.overlay), findsOneWidget);

      await dismissGraphDetails(tester);
      await h.settle(30);
      expect(panel(HubPanelStyle.overlay), findsNothing);
      expect(find.text('为什么'), findsNothing);
      expect(tester.getRect(map), mapBefore);

      await tester.tap(find.descendant(of: map, matching: find.text('勾股定理')));
      await h.settle(30);
      expect(panel(HubPanelStyle.overlay), findsOneWidget);
      await h.finish();
    });

    testWidgets('列表模式也一样：面板叠在列表上，列表的宽度不变', (tester) async {
      final h = AppHarness(tester);
      await h.start(grade: Grade.grade9);
      await _openChapters(h, tester);
      await h.settle(24);
      await selectGraphOption(tester, h, '列表');
      await h.settle(20);
      await selectGraphOption(tester, h, '九年级');
      await h.settle(20);
      final list = find.byType(GraphList);
      final before = tester.getRect(list);

      await tester.tap(find.text('二次函数'));
      await h.settle(30);
      expect(panel(HubPanelStyle.overlay), findsOneWidget);
      expect(tester.getRect(list), before);
      await h.finish();
    });

    testWidgets('窄窗口没有前层面板：选中一个点从底部弹出面板', (tester) async {
      final h = AppHarness(tester);
      await h.start(size: const Size(420, 860), grade: Grade.grade9);
      await _openChapters(h, tester);
      await h.settle(24);
      await selectGraphOption(tester, h, '九年级');
      await h.settle(20);
      await tester.tap(find.text('二次函数'));
      await h.settle(30);
      expect(panel(HubPanelStyle.overlay), findsNothing);
      expect(find.text('为什么'), findsOneWidget);
      await h.finish();
    });
  });

  group('画布的平移和缩放：刚适配好就拖、就缩放，不会弹到左上角', () {
    Matrix4 canvas(WidgetTester tester) => tester
        .widget<InteractiveViewer>(find.byType(InteractiveViewer))
        .transformationController!
        .value;

    Finder panel(HubPanelStyle style) =>
        find.byWidgetPredicate((w) => w is HubPanel && w.style == style);

    /// 缩放前画布上在 [at]（视口坐标）下面的那个点，缩放后跑到了视口的哪里。
    Offset whereItWent(Matrix4 before, Matrix4 after, Offset at) {
      final scene =
          (at - Offset(before.storage[12], before.storage[13])) /
          before.storage[0];
      return scene * after.storage[0] +
          Offset(after.storage[12], after.storage[13]);
    }

    for (final size in const [
      Size(1180, 820),
      Size(820, 1180),
      Size(1176, 706),
      Size(1600, 800),
    ]) {
      final name = '${size.width.toInt()} × ${size.height.toInt()}';

      testWidgets('$name：轻轻拖一下，位置跟着手走，不会弹到左上角', (tester) async {
        final h = AppHarness(tester);
        await h.start(size: size, grade: Grade.grade9);
        await _openChapters(h, tester);
        await h.settle(24);

        final center = tester.getCenter(find.byType(InteractiveViewer));
        final fit = canvas(tester).clone();
        final probe = TransformationController();
        final limits = MapBounds(transform: probe)
          ..content = tester.widget<GraphMap>(find.byType(GraphMap)).layout.size
          ..viewport = tester.getSize(find.byType(InteractiveViewer));
        addTearDown(() {
          limits.dispose();
          probe.dispose();
        });
        // 画布变高后初始镜头可能恰好贴边，朝有空间的方向拖，验证跟手而非越界。
        final fitOffset = Offset(fit.storage[12], fit.storage[13]);
        final dx =
            limits
                        .clampOffset(
                          fitOffset + const Offset(60, 0),
                          fit.storage[0],
                        )
                        .dx -
                    fitOffset.dx >
                1
            ? 60.0
            : -60.0;
        await tester.dragFrom(center, Offset(dx, 0));
        await h.settle(10);
        final right = canvas(tester).clone();
        // 拖动要先越过触摸容差，位移应同向且不超过手指移动距离。
        expect(
          (right.storage[12] - fit.storage[12]) * dx.sign,
          inInclusiveRange(1, 60.01),
        );
        expect(right.storage[13], fit.storage[13], reason: '横着拖，竖向不动');
        expect(right.storage[0], fit.storage[0], reason: '拖动不改缩放');

        final rightOffset = Offset(right.storage[12], right.storage[13]);
        final dy =
            limits
                        .clampOffset(
                          rightOffset + const Offset(0, 40),
                          right.storage[0],
                        )
                        .dy -
                    rightOffset.dy >
                1
            ? 40.0
            : -40.0;
        await tester.dragFrom(center, Offset(0, dy));
        await h.settle(10);
        final down = canvas(tester);
        expect(down.storage[12], right.storage[12], reason: '竖着拖，横向不动');
        expect(
          (down.storage[13] - right.storage[13]) * dy.sign,
          inInclusiveRange(1, 40),
        );
        await h.finish();
      });

      testWidgets('$name：双指张开一点，以两指中点为中心放大，位置不跳', (tester) async {
        final h = AppHarness(tester);
        await h.start(size: size, grade: Grade.grade9);
        await _openChapters(h, tester);
        await h.settle(24);

        // 全览居中后检查缩放中心，避免初始局部定位正好处于平移边界。
        await selectGraphOption(tester, h, '全部');
        await h.settle(12);
        final viewer = find.byType(InteractiveViewer);
        final center = tester.getCenter(viewer);
        final local = tester.getSize(viewer).center(Offset.zero);
        final fit = canvas(tester).clone();

        final a = await tester.startGesture(center + const Offset(-100, 0));
        final b = await tester.startGesture(center + const Offset(100, 0));
        await tester.pump(const Duration(milliseconds: 16));
        // 两根手指轮流外移（每步 10 px），中点始终在画布中心附近；手指落在节点上时，要走过 18 px 的触摸容差，缩放手势才会被认出来
        for (final reach in const [110.0, 120.0, 130.0, 140.0]) {
          await a.moveTo(center + Offset(-reach, 0));
          await b.moveTo(center + Offset(reach, 0));
          await tester.pump(const Duration(milliseconds: 16));
        }
        await a.up();
        await b.up();
        await h.settle(10);

        final zoomed = canvas(tester);
        expect(zoomed.storage[0], greaterThan(fit.storage[0] * 1.02));
        // 画布中心下面的那个点，放大后还在中心附近（弹到左上角的话差上百像素）
        final went = whereItWent(fit, zoomed, local);
        expect((went - local).distance, lessThan(25));
        await h.finish();
      });
    }

    testWidgets('拖到头停在范围边上，不会再往外；一个手势里反方向拖，立刻跟手', (tester) async {
      final h = AppHarness(tester);
      await h.start(grade: Grade.grade9);
      await _openChapters(h, tester);
      await h.settle(24);

      final center = tester.getCenter(find.byType(InteractiveViewer));
      final scale = canvas(tester).storage[0];
      final gesture = await tester.startGesture(center);
      for (var i = 0; i < 4; i++) {
        await gesture.moveBy(const Offset(-300, 0));
        await tester.pump(const Duration(milliseconds: 16));
      }
      // 地图比窗口窄：往左拖到头，地图（连四周的空白）贴着视口左边
      final atEdge = canvas(tester).storage[12];
      expect(atEdge, closeTo(MapBounds.margin * scale, 0.01));

      await gesture.moveBy(const Offset(50, 0));
      await tester.pump(const Duration(milliseconds: 16));
      expect(canvas(tester).storage[12] - atEdge, closeTo(50, 1));
      await gesture.up();
      await h.finish();
    });

    testWidgets('详情面板把右边的节点带出来；收起后画布回到普通范围里，下一次拖动不会突然跳', (tester) async {
      final h = AppHarness(tester);
      // 全览地图正好铺满宽度：往左的普通范围很小，面板盖住的节点要靠"面板在时多放行的那一段"才带得出来
      await h.start(size: const Size(900, 1000), grade: Grade.grade9);
      await _openChapters(h, tester);
      await h.settle(24);
      await selectGraphOption(tester, h, '全部');
      await h.settle(10);

      final map = find.byType(GraphMap);
      final layout = tester.widget<GraphMap>(map).layout.size;
      final viewport = tester.getSize(map);
      // 明确将画布适配到宽度；筛选行增加后不能依赖窗口高度恰好产生同一缩放。
      tester
          .widget<InteractiveViewer>(find.byType(InteractiveViewer))
          .transformationController!
          .value = Matrix4.identity()
        ..scaleByDouble(
          viewport.width / layout.width,
          viewport.width / layout.width,
          1,
          1,
        );
      await h.settle(5);
      final scale = canvas(tester).storage[0];
      // 没有面板时 x 方向的下限：地图的右边（连空白）贴着视口右边
      final normalLow =
          viewport.width - layout.width * scale - MapBounds.margin * scale;

      final label = find.descendant(of: map, matching: find.text('反比例函数'));
      await tester.tap(label);
      await h.settle(30);
      final front = tester.getRect(panel(HubPanelStyle.overlay));
      expect(
        tester.getRect(label).right,
        lessThanOrEqualTo(front.left),
        reason: '最右边的节点被带到了面板左边',
      );
      expect(
        canvas(tester).storage[12],
        lessThan(normalLow - 1),
        reason: '面板在时，画布停在普通范围之外',
      );

      await dismissGraphDetails(tester);
      await h.settle(30);
      expect(panel(HubPanelStyle.overlay), findsNothing);
      expect(
        canvas(tester).storage[12],
        closeTo(normalLow, 0.5),
        reason: '面板收起后，画布平滑回到范围里',
      );

      // 下一次拖动：位置跟着手走，没有突然跳回去
      final before = canvas(tester).storage[12];
      await tester.dragFrom(
        tester.getCenter(find.byType(InteractiveViewer)),
        const Offset(60, 0),
      );
      await h.settle(10);
      expect(canvas(tester).storage[12] - before, inInclusiveRange(1, 60.01));
      await h.finish();
    });
  });

  testWidgets('每个节点有读屏说明：名字、状态、掌握度', (tester) async {
    final h = AppHarness(tester);
    await h.start(grade: Grade.grade9);
    await h.practiced(_stuck, difficulty: 3);
    await _openChapters(h, tester);
    await h.settle(24);

    final handle = tester.ensureSemantics();
    expect(
      find.bySemanticsLabel(RegExp(r'^二次函数，卡点，掌握度 \d+%$')),
      findsOneWidget,
    );
    expect(find.bySemanticsLabel(RegExp(r'^投影与视图，未学$')), findsOneWidget);
    handle.dispose();
    await h.finish();
  });

  testWidgets('练完一组回来看图谱，掌握度更新了（路由回到图谱）', (tester) async {
    final h = AppHarness(tester);
    await h.start();
    await _openChapters(h, tester);
    await h.settle(24);
    final router = h.container.read(appRouterProvider);
    expect(
      router.routerDelegate.currentConfiguration.uri.path,
      AppRoutes.graph,
    );
    await h.practiced({
      'm7a-rational': [
        PracticeOutcome.independent,
        PracticeOutcome.independent,
      ],
    });
    await h.settle(10);
    expect(find.textContaining('已掌握'), findsWidgets);
    await h.finish();
  });
}
