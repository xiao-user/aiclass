import 'package:aiclass_pad/app/router/app_routes.dart';
import 'package:aiclass_pad/design_system/design_system.dart';
import 'package:aiclass_pad/features/graph/presentation/graph_selection.dart';
import 'package:aiclass_pad/features/graph/presentation/widgets/graph_stage.dart';
import 'package:aiclass_pad/features/graph/presentation/widgets/skill_map.dart';
import 'package:aiclass_pad/features/learning/learning.dart';
import 'package:aiclass_pad/shared/domain/enums.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/app_harness.dart';

/// 「展开细则」：31 个章级节点展开成 285 个细分知识点。
void main() {
  testWidgets('默认局部图无标题占位，七个细则可点；筛选不变，全部保留全目录', (tester) async {
    final h = AppHarness(tester);
    await h.start(grade: Grade.grade7);
    h.go(AppRoutes.graph);
    await h.settle(24);
    expect(find.text('AI 知识图谱'), findsNothing);
    final map = tester.widget<SkillMap>(find.byType(SkillMap));
    expect(map.local, isTrue);
    expect(map.layout.nodes, hasLength(7));
    expect(find.text('有理数 · 7 个细则'), findsOneWidget);
    expect(find.textContaining('细则尚无独立掌握度'), findsOneWidget);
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
    final filter = tester.getRect(
      find.byWidgetPredicate(
        (w) => w is HubPanel && w.style == HubPanelStyle.glass,
      ),
    );
    expect(filter.top, HubInsets.resolve(const Size(1180, 820)).top);
    expect(area.bottom - area.top, greaterThanOrEqualTo(480));
    await tester.tap(find.text('全部'));
    await h.settle(24);
    expect(
      tester.widget<SkillMap>(find.byType(SkillMap)).layout.nodes,
      hasLength(285),
    );
    await h.finish();
  });

  testWidgets('章级摘要固定左下，拖图与详情均不覆盖它，关闭详情不重置镜头', (tester) async {
    final h = AppHarness(tester);
    await h.start(grade: Grade.grade7);
    await h.practiced({
      'm7a-rational': [PracticeOutcome.independent],
    });
    h.go(AppRoutes.graph);
    await h.settle(24);
    final summary = find.textContaining('全图 · 章级统计');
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
    expect(selected.bottom, lessThan(before.top));
    final controller = tester
        .widget<InteractiveViewer>(viewer)
        .transformationController!;
    final matrix = controller.value.clone();
    await tester.tap(find.byIcon(AppIcons.close));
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

  testWidgets('局部找卡点包含原目标和补学前置，退出路径后不残留旧节点', (tester) async {
    final h = AppHarness(tester);
    await h.start(grade: Grade.grade9);
    await h.practiced({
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
    }, difficulty: 3);
    h.go(AppRoutes.graph);
    await h.settle(24);
    await tester.tap(find.text('找卡点'));
    await h.settle(24);
    var map = tester.widget<SkillMap>(find.byType(SkillMap));
    expect(
      map.layout.nodes.keys.any(
        (id) => id.startsWith('m9a-quadratic-function.'),
      ),
      isTrue,
    );
    expect(
      map.layout.nodes.keys.any((id) => id.startsWith('m8a-polynomial-mult.')),
      isTrue,
    );
    // 只点筛选条上的开关，局部标题同名。
    await tester.tap(find.text('找卡点').first);
    await h.settle(24);
    map = tester.widget<SkillMap>(find.byType(SkillMap));
    expect(
      map.layout.nodes.keys.any(
        (id) => id.startsWith('m9a-quadratic-function.'),
      ),
      isFalse,
    );
    await h.finish();
  });

  testWidgets('展开细则：地图上出现细则；点一个，右边是它的详情，先学后学可以点', (tester) async {
    final h = AppHarness(tester);
    await h.start(grade: Grade.grade7);
    h.go(AppRoutes.graph);
    await h.settle(24);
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
      await tester.tap(find.text('全部'));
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

    await tester.tap(find.text('九年级'));
    await h.settle(24);
    expect(find.text('正数与负数'), findsNothing);
    expect(find.textContaining('一元二次方程 · 第'), findsOneWidget);
    await h.finish();
  });
}
