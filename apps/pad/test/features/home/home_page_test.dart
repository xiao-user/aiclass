import 'package:aiclass_pad/app/router/app_router.dart';
import 'package:aiclass_pad/app/router/app_routes.dart';
import 'package:aiclass_pad/core/utils/clock.dart';
import 'package:aiclass_pad/design_system/design_system.dart';
import 'package:aiclass_pad/features/learning/learning.dart';
import 'package:aiclass_pad/features/tutor/domain/tutor_session.dart';
import 'package:aiclass_pad/features/tutor/tutor.dart';
import 'package:aiclass_pad/shared/domain/enums.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers.dart';
import '../../support/app_harness.dart';

void main() {
  testWidgets('新学生：下一步是摸底小测，知识点数量来自真实图谱，无箭头且保留小测入口', (tester) async {
    final h = AppHarness(tester);
    await h.start();
    await h.settle(20);

    expect(find.text('AI 推荐'), findsOneWidget);
    expect(find.text('摸底小测'), findsOneWidget);
    expect(find.text('拍题问 AI'), findsOneWidget);
    expect(find.text('我的知识点'), findsOneWidget);
    final snapshot = h.container.read(learningSnapshotProvider).value!;
    expect(
      find.text('已掌握 0\n未掌握 ${snapshot.graph.all.length}'),
      findsOneWidget,
    );
    final summary = find.ancestor(
      of: find.text('我的知识点'),
      matching: find.byType(HubSummaryRow),
    );
    expect(
      find.descendant(
        of: summary,
        matching: find.byIcon(AppIcons.chevronRight),
      ),
      findsNothing,
    );
    await tester.tap(find.text('我的知识点'));
    await h.settle(24);
    expect(h.location, AppRoutes.practice);
    expect(find.text('知识诊断'), findsNothing);
    expect(find.text('即将上线'), findsNothing);
    await h.finish();
  });

  testWidgets('有学情：下一步是最需要巩固的那一组；图谱卡有数字和卡点提醒；点图谱卡进图谱', (tester) async {
    final h = AppHarness(tester);
    await h.start(grade: Grade.grade9);
    await h.practiced({
      'm7a-rational': List.filled(6, PracticeOutcome.independent),
      'm8a-polynomial-mult': List.filled(3, PracticeOutcome.wrong),
      'm9a-quadratic-eq': List.filled(3, PracticeOutcome.wrong),
      'm9a-quadratic-function': [
        PracticeOutcome.wrong,
        PracticeOutcome.independent,
        PracticeOutcome.wrong,
        PracticeOutcome.wrong,
      ],
    }, difficulty: 3);
    await h.settle(60);

    expect(find.text('AI 推荐'), findsOneWidget);
    expect(find.text('摸底小测'), findsNothing);
    expect(find.text('为你精选'), findsWidgets);
    expect(find.textContaining('已掌握'), findsWidgets);
    expect(find.textContaining('卡住了'), findsOneWidget);

    await tester.tap(find.text('我的知识点'));
    await h.settle(24);
    final router = h.container.read(appRouterProvider);
    expect(
      router.routerDelegate.currentConfiguration.uri.path,
      AppRoutes.graph,
    );
    await h.finish();
  });

  testWidgets('点下一步的「开始」：直接进入做题', (tester) async {
    final h = AppHarness(tester);
    await h.start();
    await h.settle(20);
    await tester.tap(find.text('开始').first);
    await h.settle(40);
    expect(find.text('检查'), findsOneWidget);
    await h.finish();
  });

  testWidgets('没做完的一组：下一步变成「继续上次的练习」', (tester) async {
    final h = AppHarness(tester);
    await h.start();
    await h.settle(20);
    await tester.tap(find.text('开始').first);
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
    final action = find.byType(HubActionPill);
    final resume = tester.widget<Text>(
      find.descendant(of: action, matching: find.text('继续')),
    );
    expect(resume.style?.color, HubPalette.blockAccent);
    final arrow = tester.widget<Icon>(
      find.descendant(of: action, matching: find.byType(Icon)),
    );
    expect(arrow.color, HubPalette.blockAccent);
    expect(arrow.icon?.fontFamily, 'CentralIcons');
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
    testWidgets('有数据时：主推块 + 拍题、今日任务、图谱、最近错题、本周进步、试一试；一屏装得下，没有滚动', (
      tester,
    ) async {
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
      expect(find.text('我的知识点'), findsOneWidget);
      expect(find.text('最近的错题'), findsOneWidget);
      expect(find.text('本周进步'), findsOneWidget);
      expect(find.text('试一试'), findsOneWidget);
      expect(find.byType(HubBlock), findsNWidgets(5));
      expect(
        find.descendant(
          of: find.byType(HubMosaic),
          matching: find.byType(SingleChildScrollView),
        ),
        findsNothing,
      );
      expect(find.byType(HubActionPill), findsOneWidget);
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

    testWidgets('拍题块：点整块进拍题；手写提问去手写页；也有「从相册导入」', (tester) async {
      final h = AppHarness(tester);
      await h.start();
      await h.settle(20);
      expect(find.text('从相册导入'), findsOneWidget);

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
        find.descendant(of: task, matching: find.text('2')),
        findsOneWidget,
      );
      expect(find.text('道待复习 · 约 2 分钟'), findsOneWidget);
      await tester.tap(find.text('今日任务'));
      await h.settle(20);
      expect(h.location, AppRoutes.reviewSession);
      await h.finish();
    });

    testWidgets('今日任务：都复习完了写"今天的复习完成了"，点不动', (tester) async {
      final h = AppHarness(tester);
      await h.start(
        overrides: [
          clockProvider.overrideWithValue(
            FakeClock(DateTime.now().subtract(const Duration(days: 10))),
          ),
        ],
      );
      await h.settle(20);
      expect(find.text('今天的复习完成了'), findsOneWidget);
      expect(find.text('今日任务'), findsNothing, reason: '完成态收进概览，不占独立色块');
      expect(h.location, AppRoutes.home);
      await h.finish();
    });

    testWidgets('最近的错题：点进详情；「查看全部」去错题本', (tester) async {
      final h = AppHarness(tester);
      await h.start();
      await h.settle(20);

      await tester.tap(find.text('查看全部'));
      await h.settle(20);
      expect(h.location, AppRoutes.mistakes);
      h.go(AppRoutes.home);
      await h.settle(20);

      await tester.tap(find.text('最近的错题'));
      await h.settle(20);
      expect(h.location, startsWith('${AppRoutes.mistakes}/'));
      await h.finish();
    });

    testWidgets('本周进步：讲完几道、独立完成几道', (tester) async {
      final h = AppHarness(tester);
      await h.start();
      await h.settle(20);
      expect(find.byType(HubSummaryPanel), findsOneWidget);
      final completed = find.ancestor(
        of: find.text('讲完的题'),
        matching: find.byType(HubMetric),
      );
      final independent = find.ancestor(
        of: find.text('独立完成'),
        matching: find.byType(HubMetric),
      );
      expect(
        find.descendant(of: completed, matching: find.text('1')),
        findsOneWidget,
      );
      // 示例讲题用过 L1，不能计为独立完成。
      expect(independent, findsNothing);
      final repository = h.container.read(tutorSessionRepositoryProvider);
      final now = h.container.read(clockProvider).now();
      await tester.runAsync(() async {
        final session = await repository.create(
          loadDemoContent().problems.first.problem,
        );
        await repository.save(
          session.copyWith(
            completedAt: now,
            phase: TutorPhase.completed,
            outcome: const SessionOutcome(
              solved: true,
              hintsUsed: 0,
              maxHintLevel: 0,
              wrongAttempts: 0,
            ),
          ),
        );
      });
      await h.settle(20);
      expect(
        find.descendant(of: completed, matching: find.text('2')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: independent, matching: find.text('1')),
        findsOneWidget,
        reason: '只有新完成的零提示讲题计为独立完成',
      );
      await h.finish();
    });

    testWidgets('试一试：点进示例讲题', (tester) async {
      final h = AppHarness(tester);
      await h.start();
      await h.settle(20);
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
      final resume = find.ancestor(
        of: find.text('继续'),
        matching: find.byType(HubPill),
      );
      expect(
        tester.widget<Text>(find.text('继续')).style?.color,
        HubPalette.onHub,
      );
      final icon = tester.widget<Icon>(
        find.descendant(of: resume, matching: find.byType(Icon)),
      );
      expect(icon.color, HubPalette.onHub);
      expect(icon.icon, AppIcons.filled(AppIcons.play));
      expect(icon.icon?.fontFamily, 'CentralIcons');
      await tester.tap(find.text('继续上次的讲题'));
      await h.settle(30);
      expect(h.location, AppRoutes.tutor(session!.id));
      await h.finish();
    });
  });
}
