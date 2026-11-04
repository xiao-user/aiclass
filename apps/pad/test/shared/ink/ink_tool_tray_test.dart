import 'package:aiclass_pad/design_system/design_system.dart';
import 'package:aiclass_pad/l10n/generated/app_localizations.dart';
import 'package:aiclass_pad/shared/feedback/feedback_providers.dart';
import 'package:aiclass_pad/shared/ink/ink_controller.dart';
import 'package:aiclass_pad/shared/ink/ink_models.dart';
import 'package:aiclass_pad/shared/ink/ink_tool_tray.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/recording_feedback.dart';

/// 手写工具托盘接在 InkController 上（docs/product/features/tutor.md「手写工具托盘」）。
void main() {
  late RecordingFeedback recording;
  late InkController controller;

  setUp(() {
    recording = RecordingFeedback();
    controller = InkController();
  });

  tearDown(() => controller.dispose());

  Future<void> pump(
    WidgetTester tester, {
    InkController? ink,
    List<InkTrayAction> actions = const [],
  }) async {
    tester.view
      ..physicalSize = const Size(1000, 400)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [appFeedbackProvider.overrideWithValue(recording.feedback)],
        child: MaterialApp(
          theme: AppTheme.light(),
          locale: const Locale('zh', 'CN'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: [
            AppLocalizations.delegate,
            ...AppDesignScope.localizationsDelegates,
          ],
          builder: (context, c) => AppDesignScope(child: c!),
          home: Center(
            child: InkToolTray(controller: ink ?? controller, actions: actions),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.tap(finder);
    await tester.pump(const Duration(milliseconds: 300));
  }

  Finder toolLabelled(String label) =>
      find.byWidgetPredicate((w) => w is AppTrayTool && w.label == label);
  AppTrayTool toolWidget(WidgetTester tester, String label) =>
      tester.widget<AppTrayTool>(toolLabelled(label));
  Finder swatch(String label) =>
      find.byWidgetPredicate((w) => w is AppColorSwatch && w.label == label);
  bool swatchSelected(WidgetTester tester, String label) =>
      tester.widget<AppColorSwatch>(swatch(label)).selected;
  AppTrayButton button(WidgetTester tester, String tooltip) =>
      tester.widget<AppTrayButton>(
        find.byWidgetPredicate(
          (w) => w is AppTrayButton && w.tooltip == tooltip,
        ),
      );

  void commit(InkController c) =>
      c.commitStroke('s${c.strokes.length}', const [InkPoint(40, 40, 0.5)]);

  group('初始', () {
    testWidgets('识别、当新题问与清空统一为圆形浅底图标按钮', (tester) async {
      await pump(
        tester,
        actions: [
          InkTrayAction(
            label: '识别',
            icon: AppIcons.scanDocument,
            onPressed: () {},
          ),
          InkTrayAction(label: '当新题问', icon: AppIcons.help, onPressed: () {}),
        ],
      );
      commit(controller);
      await tester.pump();
      Color? fill(String label) {
        final target = find.byWidgetPredicate(
          (w) => w is AppTrayButton && w.tooltip == label,
        );
        expect(
          tester.getSize(target),
          const Size.square(AppSizes.minTouchTarget),
        );
        final circle = find.descendant(
          of: target,
          matching: find.byWidgetPredicate(
            (w) =>
                w is DecoratedBox &&
                w.decoration is ShapeDecoration &&
                (w.decoration as ShapeDecoration).shape is CircleBorder,
          ),
        );
        expect(
          tester.getSize(circle),
          const Size.square(AppSizes.toolTrayButton),
        );
        expect(find.text(label), findsNothing);
        return (tester.widget<DecoratedBox>(circle).decoration
                as ShapeDecoration)
            .color;
      }

      expect(fill('识别'), fill('清空'));
      expect(fill('当新题问'), fill('清空'));
    });

    testWidgets('三件工具：笔、铅笔、橡皮，笔选中；三种笔色，黑色选中', (tester) async {
      await pump(tester);
      expect(find.byType(AppTrayTool), findsNWidgets(3));
      expect(toolWidget(tester, '笔').selected, isTrue);
      expect(toolWidget(tester, '铅笔').selected, isFalse);
      expect(toolWidget(tester, '橡皮').selected, isFalse);
      expect(find.byType(AppColorSwatch), findsNWidgets(3));
      expect(swatchSelected(tester, '黑色'), isTrue);
      expect(swatchSelected(tester, '蓝色'), isFalse);
      expect(swatchSelected(tester, '红色'), isFalse);
    });

    testWidgets('还没写字：撤销、重做、清空都不能用；没检测到笔时没有「只用笔书写」', (tester) async {
      await pump(tester);
      expect(button(tester, '撤销').onPressed, isNull);
      expect(button(tester, '重做').onPressed, isNull);
      expect(button(tester, '清空').onPressed, isNull);
      expect(find.text('只用笔书写'), findsNothing);
    });

    testWidgets('读屏：整个托盘是一个叫「书写工具」的分组', (tester) async {
      final handle = tester.ensureSemantics();
      await pump(tester);
      expect(find.bySemanticsLabel('书写工具'), findsWidgets);
      handle.dispose();
    });
  });

  group('选工具', () {
    testWidgets('点铅笔：控制器换成铅笔，之后写的一笔是铅笔', (tester) async {
      await pump(tester);
      await tap(tester, toolLabelled('铅笔'));
      expect(controller.tool, InkTool.pencil);
      expect(toolWidget(tester, '铅笔').selected, isTrue);
      expect(toolWidget(tester, '笔').selected, isFalse);
      commit(controller);
      expect(controller.strokes.single.brush, InkBrush.pencil);
    });

    testWidgets('点橡皮：三个笔色都不是选中的；这时点笔色，回到之前用的那支', (tester) async {
      await pump(tester);
      await tap(tester, toolLabelled('铅笔'));
      await tap(tester, toolLabelled('橡皮'));
      expect(controller.tool, InkTool.eraser);
      for (final name in ['黑色', '蓝色', '红色']) {
        expect(swatchSelected(tester, name), isFalse, reason: name);
      }

      await tap(tester, swatch('蓝色'));
      expect(controller.tool, InkTool.pencil, reason: '回到橡皮之前的铅笔，不是总回到笔');
      expect(controller.color, InkColor.blue);
      expect(swatchSelected(tester, '蓝色'), isTrue);
      expect(toolWidget(tester, '铅笔').selected, isTrue);
    });

    testWidgets('选笔色：只改颜色，笔触不变', (tester) async {
      await pump(tester);
      await tap(tester, swatch('红色'));
      expect(controller.color, InkColor.red);
      expect(controller.tool, InkTool.pen);
    });

    testWidgets('控制器那边换了工具（比如代码里选的），托盘跟着变', (tester) async {
      await pump(tester);
      controller.selectTool(InkTool.eraser);
      await tester.pump();
      expect(toolWidget(tester, '橡皮').selected, isTrue);
      expect(toolWidget(tester, '笔').selected, isFalse);
    });
  });

  group('撤销、重做、清空', () {
    testWidgets('写了一笔：撤销和清空能用；撤销后重做能用', (tester) async {
      await pump(tester);
      commit(controller);
      await tester.pump();
      expect(button(tester, '撤销').onPressed, isNotNull);
      expect(button(tester, '清空').onPressed, isNotNull);
      expect(button(tester, '重做').onPressed, isNull);

      await tap(tester, find.bySemanticsLabel('撤销'));
      expect(controller.strokes, isEmpty);
      expect(button(tester, '重做').onPressed, isNotNull);
      expect(button(tester, '撤销').onPressed, isNull);

      await tap(tester, find.bySemanticsLabel('重做'));
      expect(controller.strokes, hasLength(1));
    });

    testWidgets('清空：先问一句，取消不动，确认才清；问的是「清空所有笔迹？」', (tester) async {
      await pump(tester);
      commit(controller);
      await tester.pump();

      await tap(tester, find.bySemanticsLabel('清空'));
      await tester.pumpAndSettle();
      expect(find.text('清空所有笔迹？'), findsOneWidget);
      await tap(tester, find.text('取消'));
      await tester.pumpAndSettle();
      expect(controller.strokes, hasLength(1));

      await tap(tester, find.bySemanticsLabel('清空'));
      await tester.pumpAndSettle();
      await tap(tester, find.text('清空'));
      await tester.pumpAndSettle();
      expect(controller.strokes, isEmpty);
    });
  });

  group('手写笔', () {
    testWidgets('检测到手写笔后才出现「只用笔书写」，点它开关', (tester) async {
      await pump(tester);
      expect(find.text('只用笔书写'), findsNothing);

      controller.accepts(PointerDeviceKind.stylus);
      await tester.pump();
      expect(find.text('只用笔书写'), findsOneWidget);
      expect(controller.stylusOnly, isTrue, reason: '检测到笔后自动开启');

      await tap(tester, find.text('只用笔书写'));
      expect(controller.stylusOnly, isFalse);
      await tap(tester, find.text('只用笔书写'));
      expect(controller.stylusOnly, isTrue);
    });
  });

  group('其他', () {
    testWidgets('写字时控制器每个笔点都通知，托盘不跟着重建（里面的东西没变）', (tester) async {
      await pump(tester);
      controller.begin(const Offset(10, 10), 0.5);
      await tester.pump();
      expect(
        button(tester, '清空').onPressed,
        isNotNull,
        reason: '落笔的这一下，纸上就有东西可清了',
      );
      expect(button(tester, '撤销').onPressed, isNull, reason: '这一笔还没写完');

      final before = tester.widget(find.byType(AppToolTray));
      controller
        ..extend(const Offset(30, 10), 0.5)
        ..extend(const Offset(50, 12), 0.5);
      await tester.pump();
      expect(
        identical(tester.widget(find.byType(AppToolTray)), before),
        isTrue,
        reason: '后面的笔点没有改变托盘显示的任何东西，不该重建',
      );

      controller.end(); // 写完一笔：撤销变成能用
      await tester.pump();
      expect(button(tester, '撤销').onPressed, isNotNull);
    });

    testWidgets('换了一个控制器（拍题讲题页每道题一张纸）：托盘显示新控制器的状态，不再听旧的', (tester) async {
      final other = InkController()
        ..selectTool(InkTool.pencil)
        ..commitStroke('x', const [InkPoint(1, 1, 0.5)]);
      addTearDown(other.dispose);
      await pump(tester);
      await pump(tester, ink: other);
      expect(toolWidget(tester, '铅笔').selected, isTrue);
      expect(button(tester, '撤销').onPressed, isNotNull);

      controller.selectTool(InkTool.eraser); // 旧的变了，托盘不理
      await tester.pump();
      expect(toolWidget(tester, '橡皮').selected, isFalse);
      expect(toolWidget(tester, '铅笔').selected, isTrue);
    });

    testWidgets('专注区：切工具、选色、撤销、清空都没有声音和触感', (tester) async {
      await pump(tester);
      await tap(tester, toolLabelled('铅笔'));
      await tap(tester, toolLabelled('橡皮'));
      await tap(tester, swatch('红色'));
      commit(controller);
      await tester.pump();
      await tap(tester, find.bySemanticsLabel('撤销'));
      await tap(tester, find.bySemanticsLabel('重做'));
      expect(recording.player.played, isEmpty);
      expect(recording.haptics.performed, isEmpty);
    });

    testWidgets('每件工具读屏有名字，选中的读作已选中', (tester) async {
      final handle = tester.ensureSemantics();
      await pump(tester);
      await tap(tester, toolLabelled('橡皮'));
      for (final name in ['笔', '铅笔', '橡皮']) {
        final flags = tester
            .getSemantics(find.bySemanticsLabel(name).first)
            .getSemanticsData()
            .flagsCollection;
        expect(flags.isSelected.toBoolOrNull(), name == '橡皮', reason: name);
      }
      handle.dispose();
    });
  });
}
