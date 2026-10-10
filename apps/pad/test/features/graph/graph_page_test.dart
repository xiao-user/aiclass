import 'package:aiclass_pad/app/router/app_router.dart';
import 'package:aiclass_pad/app/router/app_routes.dart';
import 'package:aiclass_pad/design_system/design_system.dart';
import 'package:aiclass_pad/features/learning/learning.dart';
import 'package:aiclass_pad/features/practice/presentation/practice_flow_controller.dart';
import 'package:aiclass_pad/shared/data/settings_providers.dart';
import 'package:aiclass_pad/shared/domain/app_preferences.dart';
import 'package:aiclass_pad/shared/domain/enums.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/app_harness.dart';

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

void main() {
  group('地图', () {
    testWidgets('新学生：所有章都在，全是"未学"，提示做一组小测点亮图谱', (tester) async {
      final h = AppHarness(tester);
      await h.start();
      h.go(AppRoutes.graph);
      await h.settle(24);

      expect(find.text('AI 知识图谱'), findsOneWidget);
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
      h.go(AppRoutes.graph);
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
      await tester.tap(find.byIcon(AppIcons.close));
      await h.settle(20);
      expect(find.text('为什么'), findsNothing);
      await h.finish();
    });

    testWidgets('「练这个」开始这个知识点（或先补的前置）的练习', (tester) async {
      final h = AppHarness(tester);
      await h.start(grade: Grade.grade9);
      h.go(AppRoutes.graph);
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

    testWidgets('详情面板里内容很长也不会把「练这个」挤出屏幕：它钉在面板底部', (tester) async {
      final h = AppHarness(tester);
      await h.start(grade: Grade.grade9);
      await h.practiced(_stuck, difficulty: 3);
      h.go(AppRoutes.graph);
      await h.settle(24);
      await tester.tap(find.text('二次函数'));
      await h.settle(24);

      final button = find.widgetWithText(AppButton, '先补「一元二次方程」');
      expect(button, findsOneWidget);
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
      h.go(AppRoutes.graph);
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

    testWidgets('找卡点：没有卡点时告诉学生"没发现"', (tester) async {
      final h = AppHarness(tester);
      await h.start(grade: Grade.grade9);
      h.go(AppRoutes.graph);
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
      h.go(AppRoutes.graph);
      await h.settle(24);

      await tester.tap(find.text('列表'));
      await h.settle(20);
      expect(find.text('七年级上册'), findsOneWidget);
      expect(find.text('有把握'), findsWidgets);
      // 列表是惰性的：九年级的行在屏幕下面，先筛到九年级
      await tester.tap(find.text('九年级'));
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
      h.go(AppRoutes.graph);
      await h.settle(24);

      // 没有地图：列表里有章节编号
      expect(find.text('第一章'), findsWidgets);

      await tester.tap(find.text('九年级'));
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
      h.go(AppRoutes.graph);
      await h.settle(24);
      expect(find.text('第一章'), findsWidgets);
      await h.finish();
    });
  });

  testWidgets('每个节点有读屏说明：名字、状态、掌握度', (tester) async {
    final h = AppHarness(tester);
    await h.start(grade: Grade.grade9);
    await h.practiced(_stuck, difficulty: 3);
    h.go(AppRoutes.graph);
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
    h.go(AppRoutes.graph);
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
