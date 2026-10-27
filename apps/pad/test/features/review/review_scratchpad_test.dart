import 'package:aiclass_pad/app/router/app_routes.dart';
import 'package:aiclass_pad/design_system/design_system.dart';
import 'package:aiclass_pad/features/review/presentation/review_session_page.dart';
import 'package:aiclass_pad/shared/ink/ink_models.dart';
import 'package:aiclass_pad/shared/ink/ink_surface.dart';
import 'package:aiclass_pad/shared/ink/scratchpad_layer.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/app_harness.dart';

/// 复习的草稿纸：和讲题、练习一样，内容区左下角的悬浮按钮 + 盖住内容区的半透明弹层，竖屏、横屏都有。
/// 示例数据里有 2 道今天到期的错题。
void main() {
  // 作答区的页边距：横屏 左右 32、上下 24；中等窗口四边 24
  const wideMargin = EdgeInsets.symmetric(
    horizontal: AppSpacing.xxl,
    vertical: AppSpacing.xl,
  );
  const portraitMargin = EdgeInsets.all(AppSpacing.xl);

  Future<AppHarness> open(
    WidgetTester tester, {
    Size size = const Size(1180, 820),
  }) async {
    final h = AppHarness(tester);
    await h.start(size: size);
    h.go('${AppRoutes.practice}?tab=review');
    await h.settle(30);
    await tester.tap(find.byType(HubHeroBlock));
    await h.settle(30);
    expect(find.byType(ReviewSessionPage), findsOneWidget);
    return h;
  }

  Rect layerRect(WidgetTester tester) =>
      tester.getRect(find.byType(ScratchpadLayer));
  Rect panelRect(WidgetTester tester) =>
      tester.getRect(find.byType(AppFloatingPanel));
  Finder collapse() => find.descendant(
    of: find.byType(AppFloatingPanel),
    matching: find.text('收起'),
  );

  Future<void> openPad(AppHarness h) async {
    await h.tester.tap(find.byType(AppFab));
    await h.settle(10);
  }

  testWidgets('横屏：左下角一个草稿纸按钮；点开的弹层盖住题目和右边的按钮，开着时点不到它们', (tester) async {
    final h = await open(tester);
    final layer = layerRect(tester);
    final fab = tester.getRect(find.byType(AppFab));
    expect(find.text('草稿纸'), findsOneWidget);
    expect(fab.left, layer.left + wideMargin.left);
    expect(fab.bottom, layer.bottom - wideMargin.bottom);
    expect(find.byType(InkSurface), findsNothing, reason: '不再有常驻的草稿纸');

    final reveal = find.text('我做好了，看答案');
    final revealCenter = tester.getCenter(reveal);
    await openPad(h);
    expect(panelRect(tester), wideMargin.deflateRect(layer));
    expect(panelRect(tester).contains(revealCenter), isTrue);
    await tester.tap(reveal, warnIfMissed: false);
    await h.settle(10);
    expect(find.text('做对了'), findsNothing, reason: '弹层开着，下面的按钮点不到');

    await tester.tap(collapse());
    await h.settle(10);
    await tester.tap(reveal);
    await h.settle(10);
    expect(find.text('做对了'), findsOneWidget);
    await h.finish();
  });

  testWidgets('竖屏（中等窗口）：题目和按钮是一列滚动的，左下角同样有草稿纸按钮', (tester) async {
    final h = await open(tester, size: const Size(700, 1000));
    final layer = layerRect(tester);
    final fab = tester.getRect(find.byType(AppFab));
    expect(fab.left, layer.left + portraitMargin.left);
    expect(fab.bottom, layer.bottom - portraitMargin.bottom);

    await openPad(h);
    expect(panelRect(tester), portraitMargin.deflateRect(layer));
    await tester.tap(collapse());
    await h.settle(10);
    expect(find.byType(AppFloatingPanel), findsNothing);
    await h.finish();
  });

  testWidgets('很宽的窗口：内容最宽 1200 居中，草稿纸的层在这个宽度里，弹层盖住的就是这块内容', (tester) async {
    final h = await open(tester, size: const Size(1500, 900));
    final layer = layerRect(tester);
    expect(layer.width, AppSizes.contentMaxWidth);
    expect(layer.left, (1500 - AppSizes.contentMaxWidth) / 2);

    await openPad(h);
    expect(panelRect(tester), wideMargin.deflateRect(layer));
    await h.finish();
  });

  testWidgets('做完这一题进下一题：草稿纸清空', (tester) async {
    final h = await open(tester);
    await openPad(h);
    final pad = tester
        .widget<ScratchpadLayer>(find.byType(ScratchpadLayer))
        .controller!;
    pad.commitStroke('s1', const [InkPoint(1, 1, 0.5), InkPoint(9, 9, 0.5)]);
    await tester.tap(collapse());
    await h.settle(10);

    await tester.tap(find.text('我做好了，看答案'));
    await h.settle(10);
    await tester.tap(find.text('做对了'));
    await h.settle(20);
    expect(find.textContaining('第 2 / 2 题'), findsOneWidget);
    expect(pad.strokes, isEmpty);
    await h.finish();
  });
}
