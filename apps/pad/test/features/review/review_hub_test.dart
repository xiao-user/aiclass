import 'package:aiclass_pad/app/router/app_routes.dart';
import 'package:aiclass_pad/core/utils/clock.dart';
import 'package:aiclass_pad/design_system/design_system.dart';
import 'package:aiclass_pad/features/review/presentation/review_session_page.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers.dart';
import '../../support/app_harness.dart';

/// 错题复习的枢纽页内容（练习页的「错题复习」页签）。示例数据里有 3 道错题，其中 2 道今天到期。
void main() {
  Future<AppHarness> open(WidgetTester tester, {FakeClock? clock}) async {
    final h = AppHarness(tester);
    await h.start(
      overrides: [if (clock != null) clockProvider.overrideWithValue(clock)],
    );
    h.go('${AppRoutes.practice}?tab=review');
    await h.settle(30);
    return h;
  }

  testWidgets('今天待复习几道、多久；未来 7 天的预测；已掌握 / 复习中的数字', (tester) async {
    final h = await open(tester);
    expect(find.text('今天要复习 2 道'), findsOneWidget);
    expect(find.text('大约 2 分钟'), findsOneWidget);
    expect(find.text('开始复习'), findsNothing);
    expect(find.text('未来 7 天'), findsOneWidget);
    expect(find.text('今天'), findsOneWidget, reason: '预测的第一根柱子是今天');
    expect(find.text('已掌握'), findsOneWidget);
    expect(find.text('复习中'), findsOneWidget);
    expect(find.text('已掌握 0 / 3 道'), findsOneWidget);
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

  testWidgets('今天的复习都做完了：主推块变绿，写"今天的复习完成了"，没有行动胶囊', (tester) async {
    final h = await open(
      tester,
      clock: FakeClock(DateTime.now().subtract(const Duration(days: 10))),
    );
    expect(find.text('今天的复习完成了'), findsOneWidget);
    expect(find.byType(HubActionPill), findsNothing);
    await h.finish();
  });
}
