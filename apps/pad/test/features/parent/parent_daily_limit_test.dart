import 'package:aiclass_pad/app/router/app_routes.dart';
import 'package:aiclass_pad/design_system/design_system.dart';
import 'package:aiclass_pad/features/parent/presentation/parent_gate_controller.dart';
import 'package:aiclass_pad/shared/data/settings_providers.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/app_harness.dart';

/// 家长模式里的「每天最多练几组」。
void main() {
  Future<AppHarness> openParent(WidgetTester tester) async {
    final h = AppHarness(tester);
    await h.start();
    await tester.runAsync(
      () =>
          h.container.read(parentGateProvider.notifier).setPinAndUnlock('1234'),
    );
    h.go(AppRoutes.parent);
    await h.settle(20);
    return h;
  }

  /// 「不限」在页面上出现两次（每日使用时长、每天最多练几组），后一行是练习组数。
  Finder chip(String label) => label == '不限'
      ? find.widgetWithText(AppChip, label).last
      : find.widgetWithText(AppChip, label);

  bool selected(WidgetTester tester, String label) =>
      tester.widget<AppChip>(chip(label)).selected;

  testWidgets('默认不限；点「3 组」选中并存盘，再点「不限」改回来', (tester) async {
    final h = await openParent(tester);
    expect(find.text('每天最多练几组'), findsOneWidget);
    expect(find.textContaining('错题复习不受限制'), findsOneWidget);
    for (final label in ['不限', '2 组', '3 组', '4 组', '5 组']) {
      await tester.ensureVisible(chip(label));
      expect(chip(label), findsOneWidget, reason: label);
    }
    expect(selected(tester, '不限'), isTrue);

    await tester.tap(chip('3 组'));
    await h.settle(8);
    expect(h.container.read(parentSettingsProvider).dailySetLimit, 3);
    expect(selected(tester, '3 组'), isTrue);
    expect(selected(tester, '不限'), isFalse);
    final saved = await tester.runAsync(
      () => h.container.read(parentSettingsStoreProvider).load(),
    );
    expect(saved!.dailySetLimit, 3);

    await tester.tap(chip('不限'));
    await h.settle(8);
    expect(h.container.read(parentSettingsProvider).dailySetLimit, 0);
    await h.finish();
  });
}
