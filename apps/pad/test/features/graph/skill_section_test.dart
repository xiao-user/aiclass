import 'package:aiclass_pad/app/router/app_routes.dart';
import 'package:aiclass_pad/design_system/design_system.dart';
import 'package:aiclass_pad/shared/domain/enums.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/app_harness.dart';
import '../../support/graph_controls.dart';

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
  testWidgets('横屏：点一个章级知识点，详情里列出它的细分知识点，带 AI 生成标识', (tester) async {
    final h = AppHarness(tester);
    await h.start(grade: Grade.grade9);
    await _openChapters(h, tester);
    await h.settle(24);

    await tester.tap(find.text('二次函数'));
    await h.settle(24);

    expect(find.text('本章的知识点（13）'), findsOneWidget);
    expect(find.text('二次函数的顶点式'), findsOneWidget);
    expect(find.text('二次函数的应用'), findsOneWidget);
    // 说明、易错、例子
    expect(find.textContaining('能由顶点式读出顶点、对称轴'), findsOneWidget);
    expect(find.textContaining('易错：读错 h 的符号'), findsOneWidget);
    expect(find.textContaining('例：写出 y = −2(x − 1)² + 3 的顶点'), findsOneWidget);
    // 先学：别的章级知识点里的，带上章名
    expect(
      find.textContaining('先学：一次函数的概念（一次函数）、一元二次方程的概念（一元二次方程）'),
      findsOneWidget,
    );
    expect(find.text('AI 生成'), findsWidgets);
    // 钉在底部的按钮没有被挤出去
    expect(find.text('看这一章的题'), findsOneWidget);
    await h.finish();
  });

  testWidgets('互相容易混淆的两个细分知识点，两边都显示"易混"', (tester) async {
    final h = AppHarness(tester);
    await h.start(grade: Grade.grade7);
    await _openChapters(h, tester);
    await h.settle(24);

    await tester.tap(find.text('相交线与平行线'));
    await h.settle(24);

    // 数据里只在"平行线的判定"一边写了易混，"平行线的性质"这边靠反向查找
    expect(find.textContaining('易混：平行线的性质'), findsOneWidget);
    expect(find.textContaining('易混：平行线的判定'), findsOneWidget);
    await h.finish();
  });

  testWidgets('窄窗口 + 大字号：底部面板里也能排下，不溢出', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final h = AppHarness(tester);
    await h.start(size: const Size(480, 900), grade: Grade.grade7);
    await _openChapters(h, tester);
    await h.settle(24);

    await tester.tap(find.text('有理数').first);
    await h.settle(24);

    expect(find.text('本章的知识点（7）'), findsOneWidget);
    expect(find.text('正数与负数'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await h.finish();
  });
}
