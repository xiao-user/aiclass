import 'package:aiclass_pad/app/router/app_routes.dart';
import 'package:aiclass_pad/design_system/design_system.dart';
import 'package:aiclass_pad/features/practice/data/mock/mock_practice_bank.dart';
import 'package:aiclass_pad/features/practice/data/practice_providers.dart';
import 'package:aiclass_pad/features/practice/presentation/practice_flow_controller.dart';
import 'package:aiclass_pad/shared/data/settings_providers.dart';
import 'package:aiclass_pad/shared/domain/enums.dart';
import 'package:aiclass_pad/shared/domain/parent_settings.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/app_harness.dart';

/// 家长设的"每天最多练几组"做满之后，各个页面怎么表现：推荐和「开始」先停一停，错题复习不受限制。
void main() {
  /// [limit] 组为上限，今天已经做完 [done] 组。
  Future<AppHarness> start(
    WidgetTester tester, {
    required int limit,
    int done = 0,
    Size size = const Size(1180, 820),
  }) async {
    final h = AppHarness(tester);
    await h.start(
      size: size,
      overrides: [
        initialParentSettingsProvider.overrideWithValue(
          ParentSettings(dailySetLimit: limit),
        ),
      ],
    );
    // 页面还没打开时先把今天做完的组数写好（页面开着时写库会让测试卡住）
    await tester.runAsync(() async {
      await h.container.read(practiceDailyCountsProvider.future);
      for (var i = 0; i < done; i++) {
        await h.container.read(practiceDailyCountsProvider.notifier).countSet();
      }
    });
    return h;
  }

  Future<void> answer(AppHarness h, {bool correct = true}) async {
    final flow = h.container.read(practiceFlowProvider) as FlowActive;
    final entry = mockBank.firstWhere((e) => e.id == flow.planned.id);
    if (entry.type == ProblemType.choice) {
      await h.tester.tap(find.text(entry.answer.toUpperCase()));
    } else {
      await h.tester.enterText(find.byType(EditableText).first, entry.answer);
    }
    await h.settle(4);
    await h.tester.tap(find.text('检查'));
    await h.settle(10);
  }

  group('做满之后', () {
    testWidgets('练习页：主推块换成"都做完了"，没有「开始」和"换一组"；复习和章节入口还在', (tester) async {
      final h = await start(tester, limit: 2, done: 2);
      h.go(AppRoutes.practice);
      await h.settle(30);

      expect(find.text('今天约定的 2 组练习都做完了'), findsOneWidget);
      expect(find.textContaining('到期错题仍可复习'), findsOneWidget);
      expect(find.byType(HubActionPill), findsNothing);
      expect(find.text('开始'), findsNothing);
      expect(find.text('换一组'), findsNothing);
      expect(find.text('挑战一下'), findsNothing);
      // 错题复习本来就不受限制；章节是自己挑着练的入口，也还在
      expect(find.text('按章节练'), findsOneWidget);
      expect(find.text('错题复习'), findsWidgets);
      await h.finish();
    });

    testWidgets('首页：下一步也是"都做完了"（绿色，没有行动胶囊）', (tester) async {
      final h = await start(tester, limit: 1, done: 1);
      h.go(AppRoutes.home);
      await h.settle(30);

      expect(find.text('今天约定的 1 组练习都做完了'), findsOneWidget);
      expect(find.text('AI 推荐'), findsOneWidget);
      expect(find.byType(HubActionPill), findsNothing);
      await h.finish();
    });

    testWidgets('知识点页点「练这一章」：提示条说今天做完了，不进入做题', (tester) async {
      final h = await start(tester, limit: 1, done: 1);
      h.go(AppRoutes.practiceKp('m7a-linear-eq'));
      await h.settle(30);

      await tester.tap(find.text('练这一章'));
      await h.settle(20);
      expect(find.text('今天约定的练习都做完了，明天再来吧'), findsOneWidget);
      expect(find.text('检查'), findsNothing);
      await h.finish();
    });

    testWidgets('一组做完又正好做满：小结页没有「再来一组」「练这个」，有一条成功提示，「完成」还在', (tester) async {
      final h = await start(tester, limit: 1);
      h.go(AppRoutes.practice);
      await h.settle(30);
      expect(find.byType(HubHeroBlock), findsOneWidget, reason: '还没做满：照常推荐');
      await tester.tap(find.byType(HubHeroBlock).first);
      await h.settle(30);

      final total =
          (h.container.read(practiceFlowProvider) as FlowActive).total;
      for (var i = 0; i < total; i++) {
        await answer(h);
        await tester.tap(find.text(i == total - 1 ? '看小结' : '继续'));
        await h.settle(20);
      }
      await h.settle(30);

      expect(find.text('掌握度变化'), findsOneWidget);
      expect(find.text('再来一组'), findsNothing);
      expect(find.text('练这个'), findsNothing);
      expect(find.textContaining('今天约定的 1 组练习都做完了'), findsOneWidget);
      expect(find.text('完成'), findsOneWidget);
      await h.finish();
    });
  });

  group('没做满或不限', () {
    testWidgets('还差一组：照常推荐，有「开始」', (tester) async {
      final h = await start(tester, limit: 3, done: 2);
      h.go(AppRoutes.practice);
      await h.settle(30);
      expect(find.byType(HubHeroBlock), findsOneWidget);
      expect(find.textContaining('都做完了'), findsNothing);
      await h.finish();
    });

    testWidgets('不限（0）：做多少组都照常推荐', (tester) async {
      final h = await start(tester, limit: 0, done: 5);
      h.go(AppRoutes.practice);
      await h.settle(30);
      expect(find.byType(HubHeroBlock), findsOneWidget);
      expect(find.textContaining('都做完了'), findsNothing);
      await h.finish();
    });
  });
}
