import 'package:aiclass_pad/app/router/app_routes.dart';
import 'package:aiclass_pad/design_system/design_system.dart';
import 'package:aiclass_pad/features/parent/presentation/parent_gate_controller.dart';
import 'package:aiclass_pad/shared/data/settings_providers.dart';
import 'package:aiclass_pad/shared/domain/parent_settings.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/app_harness.dart';

/// 家长模式里的「允许播放音效」总开关，以及孩子自己的设置页怎么跟着变。
void main() {
  Future<void> openParentPage(AppHarness h, WidgetTester tester) async {
    await tester.runAsync(
      () =>
          h.container.read(parentGateProvider.notifier).setPinAndUnlock('1234'),
    );
    h.go(AppRoutes.parent);
    await h.settle(20);
  }

  testWidgets('家长页：开关默认开；关掉后存进本地设置，再点一下又开了', (tester) async {
    final h = AppHarness(tester);
    await h.start();
    await openParentPage(h, tester);

    final tile = find.widgetWithText(AppSwitchTile, '允许播放音效');
    await tester.ensureVisible(tile);
    await h.settle(4);
    expect(tester.widget<AppSwitchTile>(tile).value, isTrue);
    expect(find.textContaining('触感不受影响'), findsOneWidget);

    await tester.tap(tile);
    await h.settle(6);
    expect(tester.widget<AppSwitchTile>(tile).value, isFalse);
    expect(h.container.read(parentSettingsProvider).soundAllowed, isFalse);
    final saved = await tester.runAsync(
      () => h.container.read(parentSettingsStoreProvider).load(),
    );
    expect(saved!.soundAllowed, isFalse);

    await tester.tap(tile);
    await h.settle(6);
    expect(h.container.read(parentSettingsProvider).soundAllowed, isTrue);
    await h.finish();
  });

  testWidgets('孩子的设置页：家长允许时音效能自己开关，有音量档', (tester) async {
    final h = AppHarness(tester);
    await h.start();
    h.go(AppRoutes.settings);
    await h.settle(20);

    final tile = find.widgetWithText(AppSwitchTile, '音效');
    await tester.ensureVisible(tile);
    await h.settle(4);
    expect(tester.widget<AppSwitchTile>(tile).onChanged, isNotNull);
    expect(tester.widget<AppSwitchTile>(tile).value, isTrue);
    expect(find.text('音量'), findsOneWidget);
    expect(find.text('家长已关闭了声音'), findsNothing);
    await h.finish();
  });

  testWidgets('孩子的设置页：家长关了音效，这一项变灰、写明原因、音量收起来；触感不受影响', (tester) async {
    final h = AppHarness(tester);
    await h.start(
      overrides: [
        initialParentSettingsProvider.overrideWithValue(
          const ParentSettings(soundAllowed: false),
        ),
      ],
    );
    h.go(AppRoutes.settings);
    await h.settle(20);

    final tile = find.widgetWithText(AppSwitchTile, '音效');
    await tester.ensureVisible(tile);
    await h.settle(4);
    final sound = tester.widget<AppSwitchTile>(tile);
    expect(sound.onChanged, isNull, reason: '不能自己打开');
    expect(sound.value, isFalse);
    expect(find.text('家长已关闭了声音'), findsOneWidget);
    expect(find.text('音量'), findsNothing);

    final haptics = find.widgetWithText(AppSwitchTile, '触感');
    expect(tester.widget<AppSwitchTile>(haptics).onChanged, isNotNull);
    await h.finish();
  });

  testWidgets('家长在家长页关掉后，孩子的设置页马上跟着变', (tester) async {
    final h = AppHarness(tester);
    await h.start();
    await openParentPage(h, tester);
    final tile = find.widgetWithText(AppSwitchTile, '允许播放音效');
    await tester.ensureVisible(tile);
    await h.settle(4);
    await tester.tap(tile);
    await h.settle(6);

    h.go(AppRoutes.settings);
    await h.settle(20);
    final sound = find.widgetWithText(AppSwitchTile, '音效');
    await tester.ensureVisible(sound);
    await h.settle(4);
    expect(tester.widget<AppSwitchTile>(sound).onChanged, isNull);
    expect(find.text('家长已关闭了声音'), findsOneWidget);
    await h.finish();
  });
}
