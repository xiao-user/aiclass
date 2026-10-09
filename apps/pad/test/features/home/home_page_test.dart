import 'package:aiclass_pad/app/router/app_router.dart';
import 'package:aiclass_pad/app/router/app_routes.dart';
import 'package:aiclass_pad/design_system/design_system.dart';
import 'package:aiclass_pad/features/learning/learning.dart';
import 'package:aiclass_pad/shared/domain/enums.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/app_harness.dart';

void main() {
  testWidgets('新学生：下一步是摸底小测，图谱提示点亮，不再有"知识诊断即将上线"', (tester) async {
    final h = AppHarness(tester);
    await h.start();
    await h.settle(20);

    expect(find.text('AI 为你选好的下一步'), findsOneWidget);
    expect(find.textContaining('先做一组'), findsOneWidget);
    expect(find.text('拍题问 AI'), findsOneWidget);
    expect(find.text('我的知识图谱'), findsOneWidget);
    expect(find.text('做一组小测，点亮你的图谱'), findsOneWidget);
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

    expect(find.text('AI 为你选好的下一步'), findsOneWidget);
    expect(find.textContaining('先做一组'), findsNothing);
    expect(find.text('为你精选'), findsWidgets);
    expect(find.textContaining('已掌握'), findsWidgets);
    expect(find.textContaining('卡住了'), findsOneWidget);

    await tester.tap(find.text('我的知识图谱'));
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
    await h.finish();
  });

  testWidgets('窄窗：下一步在拍题卡前面', (tester) async {
    final h = AppHarness(tester);
    await h.start(size: const Size(420, 860));
    await h.settle(20);
    final next = tester.getTopLeft(find.text('AI 为你选好的下一步')).dy;
    final capture = tester.getTopLeft(find.text('拍题问 AI')).dy;
    expect(next, lessThan(capture));
    await h.finish();
  });
}
