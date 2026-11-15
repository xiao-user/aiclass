import 'package:aiclass_pad/app/router/app_routes.dart';
import 'package:aiclass_pad/design_system/design_system.dart';
import 'package:aiclass_pad/features/graph/presentation/graph_selection.dart';
import 'package:aiclass_pad/features/graph/presentation/widgets/graph_legend.dart';
import 'package:aiclass_pad/features/graph/presentation/widgets/graph_map.dart';
import 'package:aiclass_pad/features/graph/presentation/widgets/graph_stage.dart';
import 'package:aiclass_pad/features/graph/presentation/widgets/skill_map.dart';
import 'package:aiclass_pad/features/learning/learning.dart';
import 'package:aiclass_pad/shared/domain/enums.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/app_harness.dart';
import '../../support/graph_controls.dart';

/// 「展开细则」：31 个章级节点展开成 285 个细分知识点。
void main() {
  testWidgets('默认局部图无标题占位，七个细则可点；筛选不变，全部保留全目录', (tester) async {
    final h = AppHarness(tester);
    await h.start(grade: Grade.grade7);
    h.go(AppRoutes.graph);
    await h.settle(24);
    await clearGraphSelection(h);
    expect(find.text('AI 知识图谱'), findsNothing);
    final map = tester.widget<SkillMap>(find.byType(SkillMap));
    expect(map.local, isTrue);
    expect(map.layout.nodes, hasLength(7));
    expect(find.text('有理数 · 7 个细则'), findsOneWidget);
    expect(find.textContaining('细则尚无独立掌握度'), findsNothing);
    for (final name in [
      '正数与负数',
      '有理数的分类',
      '数轴',
      '相反数',
      '绝对值',
      '有理数比较大小',
      '有理数的实际意义',
    ]) {
      expect(find.text(name).hitTestable(), findsOneWidget, reason: name);
    }
    final area = tester.getRect(find.byType(GraphNodeArea));
    final filter = tester.getRect(find.byKey(const ValueKey('graph-filters')));
    expect(
      filter.top,
      HubInsets.resolve(const Size(1180, 820)).top +
          (tester.view.padding.top / tester.view.devicePixelRatio).clamp(
            AppSpacing.xl,
            double.infinity,
          ),
    );
    expect(
      tester.getRect(find.byType(InteractiveViewer)),
      area,
      reason: '图例和章节导航不占用画布高度',
    );
    final toolbar = find.byKey(const ValueKey('graph-filters'));
    // 科目下拉排第一个，年级下拉跟在它后面同一行
    final firstControl = tester.getRect(
      find.byKey(const ValueKey('subject-select')),
    );
    expect(firstControl.topLeft, filter.topLeft, reason: '筛选栏没有四周内边距');
    final gradeControl = tester.getRect(
      find.byKey(const ValueKey('graph-view-select')),
    );
    expect(gradeControl.left, greaterThan(firstControl.right));
    expect(gradeControl.top, firstControl.top);
    expect(
      find.descendant(
        of: toolbar,
        matching: find.byWidgetPredicate(
          (w) => w is AppIconButton && w.tooltip == '下一个知识点',
        ),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byType(GraphNodeArea),
        matching: find.text('有理数 · 7 个细则'),
      ),
      findsNothing,
    );
    await selectGraphOption(tester, h, '全部');
    await h.settle(24);
    expect(
      tester.widget<SkillMap>(find.byType(SkillMap)).layout.nodes,
      hasLength(285),
    );
    await h.finish();
  });

  testWidgets('无标题图例固定左下，统计移到浮层顶部，关闭详情不重置镜头', (tester) async {
    final h = AppHarness(tester);
    await h.start(grade: Grade.grade7);
    await h.practiced({
      'm7a-rational': [PracticeOutcome.independent],
    });
    h.go(AppRoutes.graph);
    await h.settle(24);
    await clearGraphSelection(h);
    final summary = find.byType(GraphLegend);
    expect(find.text('图例'), findsNothing);
    expect(find.textContaining('已掌握 0 ·'), findsNothing);
    final before = tester.getRect(summary);
    final area = tester.getRect(find.byType(GraphNodeArea));
    expect(before.left, closeTo(area.left + GraphNodeArea.panelInset, 0.1));
    expect(before.bottom, closeTo(area.bottom - GraphNodeArea.panelInset, 0.1));
    final viewer = find.byType(InteractiveViewer);
    await tester.dragFrom(tester.getCenter(viewer), const Offset(40, 20));
    await h.settle(10);
    expect(tester.getRect(summary), before);
    await tester.tap(find.text('有理数的实际意义'));
    await h.settle(24);
    expect(find.text('练这个细则'), findsOneWidget);
    expect(tester.getRect(summary), before);
    final front = tester.getRect(
      find.byWidgetPredicate(
        (w) => w is HubPanel && w.style == HubPanelStyle.overlay,
      ),
    );
    final selected = tester.getRect(
      find.descendant(
        of: find.byType(SkillMap),
        matching: find.text('有理数的实际意义'),
      ),
    );
    expect(selected.right, lessThan(front.left));
    // 图例悬浮在画布上，不再为它压缩地图和详情面板。
    expect(tester.getRect(viewer), area);
    expect(front.bottom, closeTo(area.bottom - GraphNodeArea.panelInset, 0.1));
    final controller = tester
        .widget<InteractiveViewer>(viewer)
        .transformationController!;
    final matrix = controller.value.clone();
    await dismissGraphDetails(tester);
    await h.settle(24);
    expect(controller.value.storage[0], matrix.storage[0]);
    expect(tester.getRect(summary), before);
    await h.finish();
  });

  testWidgets('章节切换与练习返回定位细则；再入图谱保留镜头', (tester) async {
    final h = AppHarness(tester);
    await h.start(grade: Grade.grade7);
    h.go(AppRoutes.graph);
    await h.settle(24);
    await clearGraphSelection(h);
    await tester.tap(
      find.byWidgetPredicate(
        (w) => w is AppIconButton && w.tooltip == '下一个知识点',
      ),
    );
    await h.settle(24);
    expect(find.textContaining('有理数的运算 ·'), findsOneWidget);
    final controller = tester
        .widget<InteractiveViewer>(find.byType(InteractiveViewer))
        .transformationController!;
    await tester.dragFrom(
      tester.getCenter(find.byType(InteractiveViewer)),
      const Offset(40, 0),
    );
    await h.settle(12);
    final before = controller.value.clone();
    h.go(AppRoutes.practice);
    await h.settle(12);
    h.go(AppRoutes.graph);
    await h.settle(24);
    await clearGraphSelection(h);
    expect(controller.value, before);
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
    await h.settle(24);
    expect(find.text('二次函数 · 13 个细则'), findsOneWidget);
    expect(
      tester.widget<SkillMap>(find.byType(SkillMap)).gradeFilter,
      Grade.grade9,
    );
    await h.finish();
  });

  /// 九年级学生：二次函数卡点，前置「一元二次方程」「整式的乘法与因式分解」也弱。
  const stuck = {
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
      PracticeOutcome.wrong,
      PracticeOutcome.wrong,
    ],
  };

  double opacityOfChapter(WidgetTester tester, String name) => nodeOpacity(
    tester,
    find.descendant(of: find.byType(GraphMap), matching: find.text(name)),
  );

  testWidgets('展开细则时找卡点：切到章级图画补学链、不被年级压暗、镜头放进整条链；再点一次回到原来的局部细则图', (
    tester,
  ) async {
    final h = AppHarness(tester);
    await h.start(grade: Grade.grade9);
    await h.practiced(stuck, difficulty: 3);
    h.go(AppRoutes.graph);
    await h.settle(24);
    await clearGraphSelection(h);
    expect(find.byType(SkillMap), findsOneWidget);
    expect(find.byType(GraphMap), findsNothing);

    await tester.tap(find.text('找卡点'));
    await h.settle(30);
    // 学情和补学链都按章记：切到章级图，细则图让位，「展开细则」暂时关掉
    expect(find.byType(SkillMap), findsNothing);
    final map = tester.widget<GraphMap>(find.byType(GraphMap));
    expect(map.chain.first, 'm8a-polynomial-mult');
    expect(map.chain.last, 'm9a-quadratic-function');
    HubPill pill(String label) => tester.widget<HubPill>(
      find.ancestor(of: find.text(label), matching: find.byType(HubPill)),
    );
    expect(pill('展开细则').selected, isFalse);
    expect(pill('找卡点').selected, isTrue);

    // 年级筛选是九年级，补学链上八年级的章不被压暗；不在链上的章淡出
    expect(opacityOfChapter(tester, '整式的乘法与因式分解'), 1);
    expect(opacityOfChapter(tester, '二次函数'), 1);
    expect(opacityOfChapter(tester, '有理数'), lessThan(1));

    // 镜头：整条链（含画出来的中间章）都在没被详情面板盖住的可见区里，缩放不小于 0.55
    final viewer = tester.widget<InteractiveViewer>(
      find.byType(InteractiveViewer),
    );
    final matrix = viewer.transformationController!.value;
    expect(matrix.storage[0], inInclusiveRange(0.55, 1.0));
    final box = tester.getRect(find.byType(InteractiveViewer));
    final visible = Rect.fromLTRB(
      box.left,
      box.top,
      box.right - GraphNodeArea.obscuredRight,
      box.bottom,
    );
    final shown = {
      ...map.chain,
      for (final edge in map.layout.remedialEdges(map.chain)) ...[
        edge.from,
        edge.to,
      ],
    };
    expect(shown.length, greaterThanOrEqualTo(map.chain.length));
    for (final id in shown) {
      final at =
          MatrixUtils.transformPoint(matrix, map.layout.positions[id]!) +
          box.topLeft;
      expect(visible.contains(at), isTrue, reason: '$id 在可见区外：$at / $visible');
    }

    // 再点一次：路径结束，回到原来的局部细则图
    await tester.tap(find.text('找卡点').first);
    await h.settle(30);
    expect(find.byType(SkillMap), findsOneWidget);
    expect(find.byType(GraphMap), findsNothing);
    expect(pill('展开细则').selected, isTrue);
    expect(pill('找卡点').selected, isFalse);
    await h.finish();
  });

  testWidgets('找卡点之后手动点「展开细则」：路径结束，直接显示局部细则图', (tester) async {
    final h = AppHarness(tester);
    await h.start(grade: Grade.grade9);
    await h.practiced(stuck, difficulty: 3);
    h.go(AppRoutes.graph);
    await h.settle(24);
    await clearGraphSelection(h);
    await tester.tap(find.text('找卡点'));
    await h.settle(30);
    expect(find.byType(GraphMap), findsOneWidget);

    await tester.tap(find.text('展开细则'));
    await h.settle(30);
    expect(find.byType(SkillMap), findsOneWidget);
    expect(find.byType(GraphMap), findsNothing);
    final pill = tester.widget<HubPill>(
      find.ancestor(of: find.text('找卡点'), matching: find.byType(HubPill)),
    );
    expect(pill.selected, isFalse, reason: '手动切换视图就结束了路径');
    await h.finish();
  });

  testWidgets('找卡点之后手动切视图，再到章级图找卡点：关掉路径仍停在章级图，不被旧记录拉回展开细则', (tester) async {
    final h = AppHarness(tester);
    await h.start(grade: Grade.grade9);
    await h.practiced(stuck, difficulty: 3);
    h.go(AppRoutes.graph);
    await h.settle(24);
    await clearGraphSelection(h);
    await tester.tap(find.text('找卡点'));
    await h.settle(30);
    await tester.tap(find.text('展开细则')); // 手动切回展开细则：路径结束
    await h.settle(30);
    expect(find.byType(SkillMap), findsOneWidget);
    await tester.tap(find.text('展开细则')); // 再手动切到章级图
    await h.settle(30);
    expect(find.byType(GraphMap), findsOneWidget);
    // 找卡点从选中的章追起：先关掉详情，从最近出错的卡点追
    await dismissGraphDetails(tester);
    await h.settle(30);

    await tester.tap(find.text('找卡点'));
    await h.settle(30);
    expect(tester.widget<GraphMap>(find.byType(GraphMap)).chain, isNotEmpty);
    await tester.tap(find.text('找卡点')); // 关掉路径
    await h.settle(30);
    expect(find.byType(GraphMap), findsOneWidget, reason: '找卡点之前就是章级图');
    expect(find.byType(SkillMap), findsNothing);
    expect(tester.widget<GraphMap>(find.byType(GraphMap)).chain, isEmpty);
    await h.finish();
  });

  testWidgets('展开细则：地图上出现细则；点一个，右边是它的详情，先学后学可以点', (tester) async {
    final h = AppHarness(tester);
    await h.start(grade: Grade.grade7);
    h.go(AppRoutes.graph);
    await h.settle(24);
    await clearGraphSelection(h);
    // 首次进入直接是局部细则图。
    expect(find.text('正数与负数'), findsOneWidget);
    expect(find.text('正数与负数'), findsOneWidget);
    expect(find.text('用字母表示数'), findsNothing);
    expect(find.text('二次函数的顶点式'), findsNothing);

    await tester.tap(find.text('正数与负数'));
    await h.settle(24);
    // 详情：说明、易错、例子、后学、所在章、按钮
    expect(find.textContaining('能用正数、负数表示具有相反意义的量'), findsOneWidget);
    expect(find.text('常见易错'), findsOneWidget);
    expect(find.textContaining('· 把 0 当成正数'), findsOneWidget);
    expect(find.text('例子'), findsOneWidget);
    expect(find.text('学了它之后能学'), findsOneWidget);
    expect(find.text('所在章：有理数'), findsOneWidget);
    expect(find.text('AI 生成'), findsWidgets);
    expect(find.text('练这个细则'), findsOneWidget);
    expect(find.text('练这一章'), findsOneWidget);
    expect(find.text('看这一章的题'), findsOneWidget);

    // 点后学的那个，详情换成它
    await tester.ensureVisible(find.text('有理数的分类').last);
    await tester.tap(find.text('有理数的分类').last);
    await h.settle(24);
    expect(find.textContaining('能把有理数按整数、分数'), findsOneWidget);
    expect(find.text('先学'), findsOneWidget);
    await h.finish();
  });

  group('展开细则后的地图：窗口比地图宽（刚适配好、居中）时，轻轻拖一下、缩放一下也不会弹到左上角', () {
    Future<(AppHarness, TransformationController, Finder)> open(
      WidgetTester tester,
    ) async {
      final h = AppHarness(tester);
      await h.start(size: const Size(2000, 1000), grade: Grade.grade7);
      h.go(AppRoutes.graph);
      await h.settle(24);
      await clearGraphSelection(h);
      await selectGraphOption(tester, h, '全部');
      await h.settle(24);
      final viewer = find.byType(InteractiveViewer);
      final controller = tester
          .widget<InteractiveViewer>(viewer)
          .transformationController!;
      expect(
        controller.value.storage[12],
        greaterThan(100),
        reason: '地图比窗口窄，适配后居中',
      );
      return (h, controller, viewer);
    }

    testWidgets('轻轻拖一下：位置跟着手走', (tester) async {
      final (h, controller, viewer) = await open(tester);
      final fit = controller.value.clone();

      await tester.dragFrom(tester.getCenter(viewer), const Offset(60, 0));
      await h.settle(10);
      final dragged = controller.value;
      expect(dragged.storage[12] - fit.storage[12], inInclusiveRange(1, 60));
      expect(dragged.storage[0], fit.storage[0]);
      await h.finish();
    });

    testWidgets('双指张开：以两指中点为中心放大', (tester) async {
      final (h, controller, viewer) = await open(tester);
      final center = tester.getCenter(viewer);
      final local = tester.getSize(viewer).center(Offset.zero);
      final fit = controller.value.clone();

      final a = await tester.startGesture(center + const Offset(-100, 0));
      final b = await tester.startGesture(center + const Offset(100, 0));
      await tester.pump(const Duration(milliseconds: 16));
      for (final reach in const [110.0, 120.0, 130.0, 140.0]) {
        await a.moveTo(center + Offset(-reach, 0));
        await b.moveTo(center + Offset(reach, 0));
        await tester.pump(const Duration(milliseconds: 16));
      }
      await a.up();
      await b.up();
      await h.settle(10);

      final zoomed = controller.value;
      expect(zoomed.storage[0], greaterThan(fit.storage[0] * 1.02));
      // 画布中心下面的那个点，放大后还在中心附近（弹到左上角的话差上百像素）
      final scene =
          (local - Offset(fit.storage[12], fit.storage[13])) / fit.storage[0];
      final went =
          scene * zoomed.storage[0] +
          Offset(zoomed.storage[12], zoomed.storage[13]);
      expect((went - local).distance, lessThan(25));
      await h.finish();
    });
  });

  testWidgets('点"所在章"回到章级详情；关掉展开细则回到 31 个节点', (tester) async {
    final h = AppHarness(tester);
    await h.start(grade: Grade.grade7);
    h.go(AppRoutes.graph);
    await h.settle(24);
    await clearGraphSelection(h);

    await tester.tap(find.text('正数与负数'));
    await h.settle(24);
    await tester.ensureVisible(find.text('所在章：有理数'));
    await tester.tap(find.text('所在章：有理数'));
    await h.settle(24);
    // 章级详情：状态说明和这一章的细则列表
    expect(find.text('为什么'), findsOneWidget);
    expect(find.text('本章的知识点（7）'), findsOneWidget);

    // 选中一个细则之后关掉展开：改成选中它所在的章（详情里的细则列表里也有同名的，点地图上的那个）
    await tester.tap(find.text('正数与负数').first);
    await h.settle(24);
    await tester.tap(find.text('展开细则'));
    await h.settle(24);
    expect(find.text('本章的知识点（7）'), findsOneWidget);
    expect(find.text('为什么'), findsOneWidget);
    await h.finish();
  });

  testWidgets('窄窗口 + 大字号：自动用列表，展开细则后按章级点分组列出细则，点一个从底部升起详情', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final h = AppHarness(tester);
    await h.start(size: const Size(480, 900), grade: Grade.grade7);
    h.go(AppRoutes.graph);
    await h.settle(24);
    await clearGraphSelection(h);

    // 列表里：章级知识点的标题行 + 它下面的细则
    expect(find.textContaining('有理数 · 第一章'), findsOneWidget);
    expect(find.text('正数与负数'), findsOneWidget);
    expect(find.textContaining('能用正数、负数表示'), findsOneWidget);

    await tester.tap(find.text('正数与负数'));
    await h.settle(24);
    expect(find.text('常见易错'), findsOneWidget);
    expect(find.text('所在章：有理数'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await h.finish();
  });

  testWidgets('展开细则时年级筛选照常：只高亮那个年级的章，列表里只列那个年级', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final h = AppHarness(tester);
    await h.start(size: const Size(480, 900), grade: Grade.grade7);
    h.go(AppRoutes.graph);
    await h.settle(24);
    await clearGraphSelection(h);

    await selectGraphOption(tester, h, '九年级');
    await h.settle(24);
    expect(find.text('正数与负数'), findsNothing);
    expect(find.textContaining('一元二次方程 · 第'), findsOneWidget);
    await h.finish();
  });
}
