import 'dart:ui' show ImageFilter;

import 'package:aiclass_pad/design_system/design_system.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Widget designApp(
  Widget home, {
  Brightness brightness = Brightness.light,
  TextScaler textScaler = TextScaler.noScaling,
}) {
  return MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: AppTheme.light(),
    darkTheme: AppTheme.dark(),
    themeMode: brightness == Brightness.dark ? ThemeMode.dark : ThemeMode.light,
    localizationsDelegates: AppDesignScope.localizationsDelegates,
    supportedLocales: const [Locale('zh', 'CN')],
    locale: const Locale('zh', 'CN'),
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(textScaler: textScaler),
      child: AppDesignScope(child: child!),
    ),
    home: Builder(
      builder: (context) =>
          ColoredBox(color: context.colors.surface, child: home),
    ),
  );
}

void disableAnimationsFor(WidgetTester tester) {
  tester.platformDispatcher.accessibilityFeaturesTestValue =
      const FakeAccessibilityFeatures(disableAnimations: true);
  addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
}

Future<void> pumpDesign(
  WidgetTester tester,
  Widget child, {
  Brightness brightness = Brightness.light,
  double width = 800,
  TextScaler textScaler = TextScaler.noScaling,
}) {
  return tester.pumpWidget(
    designApp(
      Align(
        alignment: Alignment.topLeft,
        child: SizedBox(
          width: width,
          child: Center(child: child),
        ),
      ),
      brightness: brightness,
      textScaler: textScaler,
    ),
  );
}

Finder shapeBox(Finder component) => find
    .descendant(
      of: component,
      matching: find.byWidgetPredicate(
        (w) =>
            w is DecoratedBox &&
            w.key != PressDepth.edgeKey &&
            w.position == DecorationPosition.background &&
            w.decoration is ShapeDecoration,
      ),
    )
    .first;

ShapeDecoration shapeOf(WidgetTester tester, Finder component) {
  final box = shapeBox(component);
  expect(box, findsOneWidget, reason: '$component 里没有带形状的底');
  return tester.widget<DecoratedBox>(box).decoration as ShapeDecoration;
}

TextStyle textStyleOf(WidgetTester tester, Finder text) =>
    DefaultTextStyle.of(tester.element(text)).style;

IconThemeData iconThemeOf(WidgetTester tester, Finder icon) =>
    IconTheme.of(tester.element(icon));

Color? fillColorOf(WidgetTester tester, Finder component) {
  final boxes = tester.widgetList<DecoratedBox>(
    find.descendant(of: component, matching: find.byType(DecoratedBox)),
  );
  for (final box in boxes) {
    final d = box.decoration;
    final color = d is ShapeDecoration
        ? d.color
        : d is BoxDecoration
        ? d.color
        : null;
    if (color != null) return color;
  }
  return null;
}

double pressScaleOf(WidgetTester tester, Finder component) {
  final bounce = find.descendant(
    of: component,
    matching: find.byWidgetPredicate(
      (w) => w.runtimeType.toString() == 'Bounce',
    ),
  );
  expect(bounce, findsWidgets, reason: '$component 里没有按压反馈（Bounce）');
  final property = tester
      .renderObject(bounce.first)
      .toDiagnosticsNode()
      .getProperties()
      .firstWhere((p) => p.name == 'bounce');
  return (property.value! as Animation<double>).value;
}

List<ImageFilter> barrierFilters(WidgetTester tester) => tester
    .widgetList<BackdropFilter>(find.byType(BackdropFilter))
    .map((w) => w.filter)
    .whereType<ImageFilter>()
    .toList();
