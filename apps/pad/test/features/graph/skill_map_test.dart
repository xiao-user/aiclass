import 'package:aiclass_pad/app/router/app_routes.dart';
import 'package:aiclass_pad/shared/domain/enums.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/app_harness.dart';

/// 「展开细则」：31 个章级节点展开成 285 个细分知识点。
void main() {
  testWidgets('展开细则：地图上出现细则；点一个，右边是它的详情，先学后学可以点', (tester) async {
    final h = AppHarness(tester);
    await h.start(grade: Grade.grade7);
    h.go(AppRoutes.graph);
    await h.settle(24);
    // 章级地图上还没有细则
    expect(find.text('正数与负数'), findsNothing);

    await tester.tap(find.text('展开细则'));
    await h.settle(24);
    expect(find.text('正数与负数'), findsOneWidget);
    expect(find.text('用字母表示数'), findsOneWidget);
    expect(find.text('二次函数的顶点式'), findsOneWidget);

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
      await tester.tap(find.text('展开细则'));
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

    await tester.tap(find.text('展开细则'));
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

    await tester.tap(find.text('展开细则'));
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

    await tester.tap(find.text('展开细则'));
    await h.settle(24);
    await tester.tap(find.text('九年级'));
    await h.settle(24);
    expect(find.text('正数与负数'), findsNothing);
    expect(find.textContaining('一元二次方程 · 第'), findsOneWidget);
    await h.finish();
  });
}
