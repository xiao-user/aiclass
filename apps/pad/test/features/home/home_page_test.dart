import 'package:aiclass_pad/app/router/app_routes.dart';
import 'package:aiclass_pad/core/utils/clock.dart';
import 'package:aiclass_pad/design_system/design_system.dart';
import 'package:aiclass_pad/features/tutor/domain/tutor_session.dart';
import 'package:aiclass_pad/features/tutor/tutor.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers.dart';
import '../../support/app_harness.dart';

void main() {
  testWidgets('提问入口已迁至练习，窄窗整卡滚动可达且没有相册入口', (tester) async {
    final h = AppHarness(tester);
    await h.start(size: const Size(420, 860));
    await h.settle(24);
    expect(find.text('手写提问'), findsNothing);
    expect(find.text('问一问'), findsNothing);
    h.go(AppRoutes.practice);
    await h.settle(24);
    expect(find.text('从相册导入'), findsNothing);
    for (final label in ['手写提问', '问一问', '试一试']) {
      final card = find.ancestor(
        of: find.text(label),
        matching: find.byType(HubBlock),
      );
      expect(card, findsOneWidget);
      expect(tester.widget<HubBlock>(card).onTap, isNotNull);
      await tester.ensureVisible(card);
      await h.settle(12);
      expect(find.text(label).hitTestable(), findsOneWidget);
    }
    // 点文字之外的卡内区域也能进入，主操作不依赖单独按钮。
    final handwrite = find.ancestor(
      of: find.text('手写提问'),
      matching: find.byType(HubBlock),
    );
    await tester.ensureVisible(handwrite);
    await h.settle(12);
    await tester.tapAt(
      tester.getTopRight(handwrite) + const Offset(-AppSpacing.l, AppSpacing.l),
    );
    await h.settle(24);
    expect(h.location, AppRoutes.handwrite);
    await tester.tap(find.byIcon(AppIcons.arrowBack));
    await h.settle(24);
    expect(h.location, AppRoutes.practice);
    await h.finish();
  });

  testWidgets('首页移除知识概览，保留推荐与独立提问入口', (tester) async {
    final h = AppHarness(tester);
    await h.start();
    await h.settle(20);
    expect(find.text('AI 推荐'), findsOneWidget);
    expect(find.text('摸底小测'), findsOneWidget);
    expect(find.text('我的知识点'), findsNothing);
    expect(find.byType(HubSummaryPanel), findsNothing);
    await h.finish();
  });

  testWidgets('点下一步的「开始」：直接进入做题', (tester) async {
    final h = AppHarness(tester);
    await h.start();
    await h.settle(20);
    await tester.tap(find.byType(HubHeroBlock).first);
    await h.settle(40);
    expect(find.text('检查'), findsOneWidget);
    await h.finish();
  });

  testWidgets('没做完的一组：下一步变成「继续上次的练习」', (tester) async {
    final h = AppHarness(tester);
    await h.start();
    await h.settle(20);
    await tester.tap(find.byType(HubHeroBlock).first);
    await h.settle(40);
    // 做完第一题再退出，留下一组没做完的
    await tester.tap(find.text('A'));
    await h.settle(5);
    await tester.tap(find.text('检查'));
    await h.settle(20);
    await tester.tap(find.text('继续'));
    await h.settle(20);
    await tester.tap(find.byIcon(AppIcons.close));
    await h.settle(10);
    await tester.tap(find.text('退出'));
    await h.settle(30);

    h.go(AppRoutes.home);
    await h.settle(30);
    expect(find.text('继续上次的练习'), findsOneWidget);
    expect(find.byType(HubActionPill), findsNothing);
    expect(find.text('继续'), findsNothing);
    await tester.tap(find.text('继续上次的练习'));
    await h.settle(30);
    expect(find.text('检查'), findsOneWidget);
    await h.finish();
  });

  testWidgets('窄窗：下一步在拍题卡前面', (tester) async {
    final h = AppHarness(tester);
    await h.start(size: const Size(420, 860));
    await h.settle(20);
    final next = tester.getTopLeft(find.text('AI 推荐')).dy;
    final capture = tester.getTopLeft(find.text('拍题问 AI')).dy;
    expect(next, lessThan(capture));
    await h.finish();
  });

  group('枢纽页：功能块', () {
    testWidgets('有数据时：主推块和常用卡，三个提问入口已迁出，一屏装得下', (tester) async {
      final h = AppHarness(tester);
      await h.start();
      await h.settle(20);

      expect(find.text('拍题问 AI'), findsOneWidget);
      expect(find.text('今日任务'), findsOneWidget);
      final today = find.ancestor(
        of: find.text('今日任务'),
        matching: find.byType(HubBlock),
      );
      final taskIcon = find.descendant(
        of: today,
        matching: find.byIcon(AppIcons.filled(AppIcons.review)),
      );
      expect(taskIcon, findsOneWidget);
      expect(
        tester.getCenter(taskIcon).dy,
        closeTo(tester.getCenter(find.text('今日任务')).dy, 1),
      );
      expect(find.text('我的知识点'), findsNothing);
      expect(find.text('最近的错题'), findsOneWidget);
      expect(find.text('本周进步'), findsNothing);
      expect(find.text('试一试'), findsNothing);
      expect(find.byType(HubBlock), findsNWidgets(4));
      expect(
        find.descendant(
          of: find.byType(HubMosaic),
          matching: find.byType(SingleChildScrollView),
        ),
        findsNothing,
      );
      expect(find.byType(HubActionPill), findsNothing);
      await h.finish();
    });

    testWidgets('顶带：问候 + 今天学了多久；没有数据（新装）时没有本周进步、最近错题', (tester) async {
      final h = AppHarness(tester);
      await h.start(demoData: false);
      await h.settle(20);

      expect(find.textContaining('小明'), findsOneWidget);
      expect(find.textContaining('今天已使用'), findsOneWidget);
      expect(find.text('本周进步'), findsNothing, reason: '没有数据时不放 0，也不催促');
      expect(find.text('最近的错题'), findsNothing);
      expect(find.text('拍题问 AI'), findsOneWidget);
      await h.finish();
    });

    testWidgets('拍题和手写为独立卡，首页没有相册入口', (tester) async {
      final h = AppHarness(tester);
      await h.start();
      await h.settle(20);
      expect(find.text('从相册导入'), findsNothing);
      expect(find.text('试一试'), findsNothing);
      h.go(AppRoutes.practice);
      await h.settle(24);
      await tester.tap(find.text('手写提问'));
      await h.settle(20);
      expect(h.location, AppRoutes.handwrite);
      h.go(AppRoutes.home);
      await h.settle(20);

      await tester.tap(find.text('拍题问 AI'));
      await h.settle(20);
      expect(h.location, AppRoutes.capture);
      await h.finish();
    });

    testWidgets('今日任务：有到期的错题就写几道，点进复习', (tester) async {
      final h = AppHarness(tester);
      await h.start();
      await h.settle(20);
      // 示例数据里有 2 道今天到期的错题
      final task = find.ancestor(
        of: find.text('今日任务'),
        matching: find.byType(HubBlock),
      );
      expect(
        find.descendant(of: task, matching: find.text('任务数：2')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: task, matching: find.byType(HubPill)),
        findsNothing,
      );
      expect(tester.widget<HubBlock>(task).value, isNull);
      expect(tester.widget<HubBlock>(task).subtitleMaxLines, 1);
      await tester.tap(find.text('今日任务'));
      await h.settle(20);
      expect(h.location, AppRoutes.reviewSession);
      await h.finish();
    });

    testWidgets('没有到期复习时不再展示任务或已移除的概览', (tester) async {
      final h = AppHarness(tester);
      await h.start(
        overrides: [
          clockProvider.overrideWithValue(
            FakeClock(DateTime.now().subtract(const Duration(days: 10))),
          ),
        ],
      );
      await h.settle(20);
      expect(find.text('今天的复习完成了'), findsNothing);
      expect(find.text('今日任务'), findsNothing, reason: '没有任务时不占独立色块');
      expect(h.location, AppRoutes.home);
      await h.finish();
    });

    testWidgets('最近的错题：单行摘要，整卡进详情，不再单列查看按钮', (tester) async {
      final h = AppHarness(tester);
      await h.start();
      await h.settle(20);

      expect(find.text('查看全部'), findsNothing);
      final card = tester.widget<HubBlock>(
        find.ancestor(of: find.text('最近的错题'), matching: find.byType(HubBlock)),
      );
      expect(card.detailMaxLines, 1);
      expect(card.footer, isNull);
      await tester.tap(find.text('最近的错题'));
      await h.settle(20);
      expect(h.location, startsWith('${AppRoutes.mistakes}/'));
      await h.finish();
    });

    testWidgets('三个入口都在练习主网格中，使用常规卡片而非底部长条', (tester) async {
      final h = AppHarness(tester);
      await h.start();
      await h.settle(20);
      Rect card(String label) => tester.getRect(
        find.ancestor(of: find.text(label), matching: find.byType(HubBlock)),
      );
      expect(find.text('手写提问'), findsNothing);
      expect(find.text('问一问'), findsNothing);
      expect(find.text('试一试'), findsNothing);
      h.go(AppRoutes.practice);
      await h.settle(24);
      for (final label in ['手写提问', '问一问', '试一试']) {
        final rect = card(label);
        expect(rect.height, greaterThanOrEqualTo(AppSizes.hubCellMinHeight));
        expect(rect.width / rect.height, lessThan(3));
        final block = tester.widget<HubBlock>(
          find.ancestor(of: find.text(label), matching: find.byType(HubBlock)),
        );
        expect(block.inlineHeader, isFalse);
      }
      expect(
        tester.widget<HubMosaic>(find.byType(HubMosaic)).shortcuts,
        isEmpty,
      );
      await h.finish();
    });

    testWidgets('试一试：点进示例讲题', (tester) async {
      final h = AppHarness(tester);
      await h.start();
      await h.settle(20);
      h.go(AppRoutes.practice);
      await h.settle(24);
      await tester.tap(find.text('试一试'));
      await h.settle(30);
      expect(h.location, startsWith('${AppRoutes.home}/tutor/'));
      await h.finish();
    });

    testWidgets('有没做完的讲题：出现「继续上次的讲题」，点进去接着讲', (tester) async {
      final h = AppHarness(tester);
      await h.start();
      final problem = loadDemoContent().problems.first.problem;
      final repository = h.container.read(tutorSessionRepositoryProvider);
      final session = await tester.runAsync(() async {
        final created = await repository.create(problem);
        // 有了第一轮回复才算"可以继续"
        final started = created.copyWith(
          turns: [TutorTurn(id: 't1', role: TurnRole.values.first)],
        );
        await repository.save(started);
        return started;
      });
      await h.settle(20);

      expect(find.text('继续上次的讲题'), findsOneWidget);
      expect(find.text('继续'), findsNothing);
      final resume = tester.widget<HubBlock>(
        find.ancestor(
          of: find.text('继续上次的讲题'),
          matching: find.byType(HubBlock),
        ),
      );
      expect(resume.detailMaxLines, 1);
      expect(resume.footer, isNull);
      await tester.tap(find.text('继续上次的讲题'));
      await h.settle(30);
      expect(h.location, AppRoutes.tutor(session!.id));
      await h.finish();
    });
  });
}
