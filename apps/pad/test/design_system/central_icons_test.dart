import 'package:aiclass_pad/app/router/app_routes.dart';
import 'package:aiclass_pad/design_system/design_system.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/app_harness.dart';

void main() {
  testWidgets('Hub and functional pages use Central; navigation PNGs stay', (
    tester,
  ) async {
    final h = AppHarness(tester);
    await h.start();
    final camera = find.byIcon(AppIcons.filled(AppIcons.camera));
    expect(camera, findsOneWidget);
    expect(find.byIcon(AppIcons.camera), findsNothing);
    expect(AppIcons.filled(AppIcons.camera), isNot(AppIcons.camera));
    for (final route in [
      AppRoutes.home,
      AppRoutes.practice,
      AppRoutes.graph,
      AppRoutes.mistakes,
      AppRoutes.mistakeList,
      AppRoutes.me,
      AppRoutes.settings,
      AppRoutes.handwrite,
    ]) {
      h.go(route);
      await h.settle(24);
      final icons = tester.widgetList<Icon>(find.byType(Icon));
      expect(icons, isNotEmpty, reason: route);
      for (final icon in icons) {
        expect(icon.icon?.fontFamily, 'CentralIcons', reason: route);
      }
      if (route == AppRoutes.me || route == AppRoutes.mistakes) {
        final heroTag = find.descendant(
          of: find.byType(HubHeroBlock),
          matching: find.byType(HubPill),
        );
        expect(heroTag, findsOneWidget);
        expect(
          tester
              .widget<Text>(
                find.descendant(of: heroTag, matching: find.byType(Text)),
              )
              .style
              ?.color,
          HubPalette.onHub,
        );
        for (final icon in tester.widgetList<Icon>(
          find.descendant(of: heroTag, matching: find.byType(Icon)),
        )) {
          expect(icon.color, HubPalette.onHub);
        }
      }
      if (route == AppRoutes.mistakeList) {
        expect(find.byIcon(AppIcons.expandMore), findsWidgets);
        await tester.tap(find.text('错因'));
        await h.settle(12);
        expect(find.text('全部错因'), findsOneWidget);
        for (final icon in tester.widgetList<Icon>(find.byType(Icon))) {
          expect(icon.icon?.fontFamily, 'CentralIcons');
        }
      }
      if (route == AppRoutes.home) {
        for (final asset in [
          HubAssets.home,
          HubAssets.practice,
          HubAssets.graph,
          HubAssets.mistakes,
          HubAssets.me,
        ]) {
          expect(find.byKey(ValueKey(asset)), findsOneWidget);
        }
      }
    }
    await h.finish();
  });

  testWidgets(
    'Cards use the full touch target; redundant action pills are absent',
    (tester) async {
      final h = AppHarness(tester);
      await h.start();
      h.go(AppRoutes.home);
      await h.settle(24);
      final cardPills = find.descendant(
        of: find.byType(HubBlock),
        matching: find.byType(HubPill),
      );
      var actionCount = 0;
      for (final element in cardPills.evaluate()) {
        final pill = element.widget as HubPill;
        final finder = find.byWidget(pill);
        final height = tester.getSize(finder).height;
        if (pill.action || pill.onTap != null) {
          actionCount++;
          expect(height, AppSizes.hubActionHeight, reason: pill.label);
          expect(
            tester.getSize(finder).width,
            greaterThanOrEqualTo(AppSizes.hubActionMinWidth),
            reason: pill.label,
          );
          final text = tester.widget<Text>(
            find.descendant(of: finder, matching: find.text(pill.label)),
          );
          expect(text.style?.fontSize, element.textStyles.labelLarge?.fontSize);
          expect(text.style?.fontWeight, FontWeight.w700);
          expect(text.style?.color, HubPalette.onHub);
          for (final icon in tester.widgetList<Icon>(
            find.descendant(of: finder, matching: find.byType(Icon)),
          )) {
            expect(icon.color, HubPalette.onHub);
            expect(icon.icon?.fontFamily, 'CentralIcons');
          }
        } else {
          expect(height, AppSizes.hubPillHeight, reason: pill.label);
        }
      }
      expect(actionCount, 0);
      expect(find.byType(HubActionPill), findsNothing);
      h.go(AppRoutes.practice);
      await h.settle(24);
      for (final title in ['手写提问', '问一问', '试一试']) {
        final card = find.ancestor(
          of: find.text(title),
          matching: find.byType(HubBlock),
        );
        expect(card, findsOneWidget);
        expect(tester.widget<HubBlock>(card).onTap, isNotNull);
        expect(
          tester.getSize(card).height,
          greaterThanOrEqualTo(AppSizes.minTouchTarget),
        );
        for (final icon in tester.widgetList<Icon>(
          find.descendant(of: card, matching: find.byType(Icon)),
        )) {
          expect(icon.icon?.fontFamily, 'CentralIcons');
        }
      }
      await h.finish();
    },
  );
}
