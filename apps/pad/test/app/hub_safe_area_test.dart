import 'dart:async';

import 'package:aiclass_pad/app/router/app_router.dart';
import 'package:aiclass_pad/app/router/app_routes.dart';
import 'package:aiclass_pad/core/connectivity/connectivity.dart';
import 'package:aiclass_pad/design_system/design_system.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/app_harness.dart';

final _online = NotifierProvider<_Online, bool>(_Online.new);

class _Online extends Notifier<bool> {
  @override
  bool build() => true;
  void set(bool value) => state = value;
}

void main() {
  testWidgets('冷启动安全区0到24以及打开功能页返回，五页顶栏位置不突跳', (tester) async {
    final h = AppHarness(tester);
    await h.start();
    Finder header() => find.byType(HubTopBar).evaluate().isEmpty
        ? find.byType(HubPager)
        : find.byType(HubTopBar);
    for (final route in [
      AppRoutes.home,
      AppRoutes.practice,
      AppRoutes.graph,
      AppRoutes.mistakes,
      AppRoutes.me,
    ]) {
      h.go(route);
      await h.settle(15);
      tester.view.padding = FakeViewPadding.zero;
      tester.view.viewPadding = FakeViewPadding.zero;
      await tester.pump();
      final top = tester.getTopLeft(header()).dy;
      expect(top, AppSpacing.xl);
      tester.view.padding = const FakeViewPadding(top: 24);
      tester.view.viewPadding = const FakeViewPadding(top: 24);
      await tester.pump();
      expect(tester.getTopLeft(header()).dy, top);
      unawaited(h.container.read(appRouterProvider).push(AppRoutes.ask));
      await h.settle(12);
      h.container.read(appRouterProvider).pop();
      await h.settle(12);
      expect(tester.getTopLeft(header()).dy, top);
    }
    await h.finish();
  });

  testWidgets('离线横幅显隐只占自身高度，不重复增加顶部安全区', (tester) async {
    final h = AppHarness(tester);
    await h.start(
      overrides: [isOnlineProvider.overrideWith((ref) => ref.watch(_online))],
    );
    Finder header() => find.byType(HubTopBar);
    await h.settle(12);
    final top = tester.getTopLeft(header()).dy;
    h.container.read(_online.notifier).set(false);
    await h.settle(12);
    expect(tester.getTopLeft(header()).dy, greaterThan(top));
    h.container.read(_online.notifier).set(true);
    await h.settle(12);
    expect(tester.getTopLeft(header()).dy, top);
    await h.finish();
  });
}
