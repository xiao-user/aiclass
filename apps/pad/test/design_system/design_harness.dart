// 设计系统测试的共用外壳：和真正的 App 一样，MaterialApp + AppTheme + AppDesignScope
// （forui 主题、提示条宿主）。组件离开这层外壳会取不到主题。
import 'dart:ui' show ImageFilter;

import 'package:aiclass_pad/design_system/design_system.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// 带设计系统的应用。[home] 的底色是页面底色（`surface`）。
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

/// 模拟系统的"减少动态效果"。要改平台层的开关：Flutter 的 `MediaQuery.disableAnimations`
/// 和 forui 的动画开关都从这里读，只改 `MediaQuery` 的话 forui 不会跟着变。
void disableAnimationsFor(WidgetTester tester) {
  tester.platformDispatcher.accessibilityFeaturesTestValue =
      const FakeAccessibilityFeatures(disableAnimations: true);
  addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
}

/// 把 [child] 放在左上角、宽 [width] 的容器里居中（宽度固定，方便断言"撑满"）。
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

/// 组件里画底色和形状的那一层（第一个带 [ShapeDecoration] 的 `DecoratedBox`；按压下沉的底边不算）。
/// forui 升级后组件内部的层次变了，只需要改这一处。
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

/// 画在内容上面的描边那一层（前景的 [ShapeDecoration]）。卡片、分段控件的边框画在这一层，
/// 免得被满铺的内容盖住。
ShapeDecoration borderOf(WidgetTester tester, Finder component) {
  final boxes = find.descendant(
    of: component,
    matching: find.byWidgetPredicate(
      (w) =>
          w is DecoratedBox &&
          w.position == DecorationPosition.foreground &&
          w.decoration is ShapeDecoration,
    ),
  );
  expect(boxes, findsWidgets, reason: '$component 里没有前景描边');
  return tester.widget<DecoratedBox>(boxes.first).decoration as ShapeDecoration;
}

ShapeDecoration shapeOf(WidgetTester tester, Finder component) {
  final box = shapeBox(component);
  expect(box, findsOneWidget, reason: '$component 里没有带形状的底');
  return tester.widget<DecoratedBox>(box).decoration as ShapeDecoration;
}

/// 文字当前生效的样式（含 forui 通过 DefaultTextStyle 传下来的颜色）。
TextStyle textStyleOf(WidgetTester tester, Finder text) =>
    DefaultTextStyle.of(tester.element(text)).style;

/// 图标当前生效的主题（颜色、尺寸）。
IconThemeData iconThemeOf(WidgetTester tester, Finder icon) =>
    IconTheme.of(tester.element(icon));

/// 组件里第一个有颜色的底（`BoxDecoration` 或 `ShapeDecoration` 都算）。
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

/// 组件按下时的缩放比例（1 = 没缩）。forui 用只改绘制的变换做按压反馈，
/// 不改布局，量尺寸看不出来，所以从它的 `Bounce` 渲染对象里读动画值。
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

/// 当前所有遮罩滤镜（forui 的弹窗、面板用 `BackdropFilter` + 颜色滤镜压暗背景，不用 `ModalBarrier` 的颜色）。
List<ImageFilter> barrierFilters(WidgetTester tester) => tester
    .widgetList<BackdropFilter>(find.byType(BackdropFilter))
    .map((w) => w.filter)
    .whereType<ImageFilter>()
    .toList();
