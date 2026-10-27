import 'package:aiclass_pad/app/router/app_routes.dart';
import 'package:aiclass_pad/core/utils/clock.dart';
import 'package:aiclass_pad/design_system/design_system.dart';
import 'package:aiclass_pad/features/mistakes/data/mistake_providers.dart';
import 'package:aiclass_pad/features/mistakes/domain/mistake_filter.dart';
import 'package:aiclass_pad/features/mistakes/presentation/mistake_book_controller.dart';
import 'package:aiclass_pad/features/review/presentation/review_session_page.dart';
import 'package:aiclass_pad/shared/domain/enums.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers.dart';
import '../../support/app_harness.dart';

/// 错题本（枢纽页）：待复习 + 全部 / 按知识点 / 按错因 / 最近错题几个块。
/// 示例数据里有 3 道错题：2 道今天到期，方法不会 2 道、计算失误 1 道。
void main() {
  Future<AppHarness> open(
    WidgetTester tester, {
    FakeClock? clock,
    bool demoData = true,
  }) async {
    final h = AppHarness(tester);
    await h.start(
      demoData: demoData,
      overrides: [if (clock != null) clockProvider.overrideWithValue(clock)],
    );
    h.go(AppRoutes.mistakes);
    await h.settle(30);
    return h;
  }

  testWidgets('没有错题：空状态，一个按钮「拍题问 AI」', (tester) async {
    final h = await open(tester, demoData: false);
    expect(find.text('还没有错题'), findsOneWidget);
    expect(find.byType(HubMosaic), findsNothing);
    await tester.tap(find.text('拍题问 AI'));
    await h.settle(20);
    expect(h.location, AppRoutes.capture);
    await h.finish();
  });

  testWidgets('有错题：主推块写几道到期，其余是全部、按知识点、按错因、最近错题；不滚动', (tester) async {
    final h = await open(tester);
    expect(find.text('2 道待复习'), findsOneWidget);
    expect(find.text('开始复习'), findsNothing);
    expect(find.text('全部错题'), findsOneWidget);
    expect(
      find.byType(HubSummaryPanel),
      findsOneWidget,
      reason: '分类与最近题目共用一个中性面板',
    );
    expect(find.byType(HubBlock), findsNWidgets(2));
    // 示例日期随当天移动；本周新增按实际周起点计算，不能写死成全部新增。
    final now = h.container.read(clockProvider).now();
    final added = h.container
        .read(allMistakesProvider)
        .requireValue
        .where((e) => !e.createdAt.isBefore(now.startOfWeek))
        .length;
    expect(
      find.text('共 3 道 · 本周新增 $added 道'),
      findsOneWidget,
      reason: '仅在顶部展示，不在块中重复',
    );
    expect(find.text('按知识点'), findsOneWidget);
    expect(find.text('按错因'), findsOneWidget);
    expect(find.text('最近错题'), findsOneWidget);
    expect(find.text('已掌握'), findsNothing, reason: '没有已掌握的就不放这一块');
    expect(find.byType(HubActionPill), findsNothing);
    expect(
      find.descendant(
        of: find.byType(HubMosaic),
        matching: find.byType(SingleChildScrollView),
      ),
      findsNothing,
    );
    await h.finish();
  });

  testWidgets('点主推块：进入复习', (tester) async {
    final h = await open(tester);
    await tester.tap(find.byType(HubHeroBlock));
    await h.settle(30);
    expect(find.byType(ReviewSessionPage), findsOneWidget);
    await h.finish();
  });

  testWidgets('点「全部错题」：设成不筛选，进入科目目录', (tester) async {
    final h = await open(tester);
    // 先留一个旧的筛选条件：进列表前要被重设
    h.container
        .read(mistakeFilterProvider.notifier)
        .update((f) => f.copyWith(cause: ErrorCause.careless));
    await tester.tap(find.text('全部错题'));
    await h.settle(30);
    expect(h.location, AppRoutes.mistakeSubjects);
    expect(h.container.read(mistakeFilterProvider).isDefault, isTrue);
    expect(h.container.read(filteredMistakesProvider), hasLength(3));
    await h.finish();
  });

  testWidgets('按错因：写着最多的几种，点一种进列表并带上这个错因', (tester) async {
    final h = await open(tester);
    expect(find.text('方法不会 · 2 道'), findsOneWidget);
    expect(find.text('计算失误 · 1 道'), findsOneWidget);
    await tester.tap(find.text('方法不会 · 2 道'));
    await h.settle(30);
    expect(h.location, AppRoutes.mistakeList);
    expect(h.container.read(mistakeFilterProvider).cause, ErrorCause.method);
    expect(h.container.read(filteredMistakesProvider), hasLength(2));
    await h.finish();
  });

  testWidgets('按知识点：点一个知识点进列表并带上它', (tester) async {
    final h = await open(tester);
    final rows = find.textContaining(' · 1 道');
    expect(rows, findsWidgets);
    await tester.tap(find.text('二次函数 · 1 道'));
    await h.settle(30);
    expect(h.location, AppRoutes.mistakeList);
    final filter = h.container.read(mistakeFilterProvider);
    expect(filter.knowledgePointId, isNotNull);
    expect(h.container.read(filteredMistakesProvider), hasLength(1));
    await h.finish();
  });

  testWidgets('最近错题：点进最新一道的详情', (tester) async {
    final h = await open(tester);
    await tester.tap(find.text('最近错题'));
    await h.settle(30);
    expect(h.location, startsWith('${AppRoutes.mistakes}/'));
    expect(h.location, isNot(AppRoutes.mistakeList));
    await h.finish();
  });

  testWidgets('都复习完了：主推块写"今天的复习完成了"，没有行动胶囊', (tester) async {
    final h = await open(
      tester,
      clock: FakeClock(DateTime.now().subtract(const Duration(days: 10))),
    );
    expect(find.text('今天的复习完成了'), findsOneWidget);
    expect(find.byType(HubActionPill), findsNothing);
    expect(find.text('开始复习'), findsNothing);
    await h.finish();
  });

  testWidgets('从错题列表返回：回到枢纽页，坞还在', (tester) async {
    final h = await open(tester);
    await tester.tap(find.text('全部错题'));
    await h.settle(30);
    expect(find.byType(HubDock), findsNothing);
    await tester.tap(find.byIcon(AppIcons.arrowBack));
    await h.settle(30);
    expect(h.location, AppRoutes.mistakes);
    expect(find.byType(HubDock), findsOneWidget);
    await h.finish();
  });

  testWidgets('MistakeFilter 默认值就是"不筛选"（进列表前重设用的）', (tester) async {
    expect(const MistakeFilter().isDefault, isTrue);
  });
}
