import 'package:aiclass_pad/app/router/app_routes.dart';
import 'package:aiclass_pad/design_system/design_system.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/app_harness.dart';

void main() {
  testWidgets('五个主页面共用同一背景，翻页半程背景不跟随平移', (tester) async {
    final h = AppHarness(tester);
    await h.start();
    final backdrop = find.byType(HubBackdrop);
    final image = find.byKey(const ValueKey('hub-backdrop-image'));
    expect(backdrop, findsOneWidget);
    expect(image, findsOneWidget);
    expect(
      tester
          .widget<RawImage>(
            find.descendant(of: image, matching: find.byType(RawImage)),
          )
          .image,
      isNotNull,
      reason: '背景素材实际解码成功，没有落入深色兜底',
    );
    expect(
      find.ancestor(of: backdrop, matching: find.byType(HubPager)),
      findsNothing,
    );
    final backdropElement = tester.element(backdrop);
    final imageElement = tester.element(image);
    final bounds = tester.getRect(backdrop);
    final imageBounds = tester.getRect(image);
    final gesture = await tester.startGesture(const Offset(900, 450));
    await gesture.moveBy(const Offset(-30, 0));
    await tester.pump();
    await gesture.moveBy(const Offset(-400, 0));
    await tester.pump(const Duration(milliseconds: 16));
    final pager = HubPagerScope.maybeOf(tester.element(find.byType(HubDock)))!;
    expect(pager.position.value, inExclusiveRange(0, 1), reason: '前景正在翻页');
    expect(tester.getRect(backdrop), bounds);
    expect(tester.getRect(image), imageBounds);
    expect(tester.element(image), same(imageElement));
    await gesture.up();
    await h.settle(20);
    for (final route in [
      AppRoutes.home,
      AppRoutes.practice,
      AppRoutes.graph,
      AppRoutes.mistakes,
      AppRoutes.me,
    ]) {
      h.go(route);
      await h.settle(16);
      expect(backdrop, findsOneWidget, reason: route);
      expect(tester.element(backdrop), same(backdropElement), reason: route);
      expect(tester.element(image), same(imageElement), reason: route);
      expect(tester.getRect(image), imageBounds, reason: route);
    }
    expect(tester.takeException(), isNull);
    await h.finish();
  });
}
