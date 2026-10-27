import 'package:aiclass_pad/app/router/app_routes.dart';
import 'package:aiclass_pad/core/utils/clock.dart';
import 'package:aiclass_pad/design_system/design_system.dart';
import 'package:aiclass_pad/features/graph/presentation/widgets/graph_mastery_overview.dart';
import 'package:aiclass_pad/features/learning/learning.dart';
import 'package:aiclass_pad/shared/domain/enums.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/app_harness.dart';
import '../../support/graph_controls.dart';
import '../../support/graph_mastery_fixture.dart';

void main() {
  testWidgets('未测试不显示虚构分数，章级统计按真实目录计数', (tester) async {
    final h = AppHarness(tester);
    await h.start(grade: Grade.grade7, demoData: false);
    h.go(AppRoutes.graph);
    await h.settle(24);
    await clearGraphSelection(h);
    await tester.tap(find.text('正数与负数'));
    await h.settle(24);
    final overview = find.byType(GraphMasteryOverview);
    final metrics = tester
        .widgetList<HubMetric>(
          find.descendant(
            of: find.byType(GraphMasteryOverview),
            matching: find.byType(HubMetric),
          ),
        )
        .toList();
    expect(metrics.map((metric) => metric.label), ['已掌握', '学习中']);
    expect(
      metrics.every((metric) => metric.textAlign == TextAlign.center),
      isTrue,
    );
    final score = tester.widget<HubMasteryValue>(find.byType(HubMasteryValue));
    expect(find.text('已掌握 / 全部图谱'), findsNothing);
    expect(find.text('未测试图谱'), findsNothing);
    expect(find.text('全图学情 · 按章统计'), findsNothing);
    expect(find.byIcon(AppIcons.close), findsNothing);
    expect(score.value, '未测试');
    expect(score.unknown, isTrue);
    expect(score.label, '所在章掌握度');
    expect(
      find.descendant(of: overview, matching: find.text('0')),
      findsNWidgets(2),
    );
    expect(find.textContaining('细则暂无独立掌握度'), findsOneWidget);
    expect(find.text('练这个细则').hitTestable(), findsOneWidget);
    await h.finish();
  });

  testWidgets('细则显示所属章的真实百分比，保留独立口径与可滚动的知识详情', (tester) async {
    final h = AppHarness(tester);
    await h.start(
      grade: Grade.grade7,
      demoData: false,
      overrides: [clockProvider.overrideWithValue(const GraphFixtureClock())],
    );
    final repository = h.container.read(learningRepositoryProvider);
    await tester.runAsync(() => repository.saveMastery(graphMasteryFixture()));
    h.go(AppRoutes.graph);
    await h.settle(24);
    await clearGraphSelection(h);
    await tester.tap(find.text('正数与负数'));
    await h.settle(24);
    final score = tester.widget<HubMasteryValue>(find.byType(HubMasteryValue));
    expect(score.value, '40%');
    expect(score.label, '所在章掌握度');
    final overview = find.byType(GraphMasteryOverview);
    expect(
      find.descendant(of: overview, matching: find.text('1')),
      findsNWidgets(2),
    );
    final primary = tester.getRect(find.text('练这个细则'));
    final contentBlock = tester.widget<HubBlock>(
      find.ancestor(
        of: find.byType(HubMasteryValue),
        matching: find.byType(HubBlock),
      ),
    );
    for (final label in ['练这个细则', '常见易错', '所在章：有理数']) {
      expect(
        tester.widget<HubBlock>(
          find.ancestor(of: find.text(label), matching: find.byType(HubBlock)),
        ),
        same(contentBlock),
        reason: '概览、操作与全部详情在同一个蓝色块内',
      );
    }
    await tester.ensureVisible(find.text('常见易错'));
    await h.settle(12);
    expect(find.text('常见易错').hitTestable(), findsOneWidget);
    expect(
      tester.getRect(find.text('练这个细则')),
      isNot(primary),
      reason: '按钮随完整内容流滚动，没有固定底栏',
    );
    await tester.ensureVisible(find.text('所在章：有理数'));
    await h.settle(12);
    expect(find.text('所在章：有理数').hitTestable(), findsOneWidget);
    await tester.ensureVisible(find.text('练这个细则'));
    await h.settle(12);
    expect(find.text('练这个细则').hitTestable(), findsOneWidget);
    await tester.ensureVisible(find.byType(HubMasteryValue));
    await h.settle(12);
    expect(find.byType(HubMasteryValue).hitTestable(), findsOneWidget);
    await dismissGraphDetails(tester);
    await h.settle(24);
    expect(find.byType(GraphMasteryOverview), findsNothing);
    await h.finish();
  });
}
