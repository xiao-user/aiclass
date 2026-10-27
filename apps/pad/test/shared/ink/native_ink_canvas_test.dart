import 'dart:typed_data';

import 'package:aiclass_pad/core/config/app_config.dart';
import 'package:aiclass_pad/design_system/design_system.dart';
import 'package:aiclass_pad/shared/ink/ink_canvas.dart';
import 'package:aiclass_pad/shared/ink/ink_controller.dart';
import 'package:aiclass_pad/shared/ink/ink_models.dart';
import 'package:aiclass_pad/shared/ink/ink_surface.dart';
import 'package:aiclass_pad/shared/ink/native_ink_canvas.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// 原生手写画布与 InkController 的同步（docs/tech/native-ink.md「分工」）。
/// 用假的平台视图和通道代替 PencilKit：记录发给原生的命令，模拟原生发来的事件。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late List<MethodCall> toNative;
  late MethodChannel canvasChannel;
  // 原生侧收到这个命令时报错（模拟原生画布出问题）
  String? failOn;

  // 原生画布只在 iOS / 安卓上创建平台视图；由测试框架设置和还原目标平台
  final ios = TargetPlatformVariant.only(TargetPlatform.iOS);

  setUp(() {
    toNative = [];
    failOn = null;
    messenger.setMockMethodCallHandler(SystemChannels.platform_views, (
      call,
    ) async {
      if (call.method == 'create') {
        final id = (call.arguments as Map)['id'] as int;
        canvasChannel = MethodChannel('native_ink/$id');
        messenger.setMockMethodCallHandler(canvasChannel, (call) async {
          toNative.add(call);
          if (call.method == failOn) {
            throw PlatformException(code: 'ink', message: 'broken');
          }
          return null;
        });
      }
      return null;
    });
  });

  tearDown(() {
    messenger.setMockMethodCallHandler(SystemChannels.platform_views, null);
  });

  Future<void> fromNative(
    WidgetTester tester,
    String method, [
    Object? args,
  ]) async {
    await messenger.handlePlatformMessage(
      canvasChannel.name,
      const StandardMethodCodec().encodeMethodCall(MethodCall(method, args)),
      (_) {},
    );
    await tester.pump();
  }

  Future<InkController> pumpCanvas(
    WidgetTester tester, {
    List<InkStroke> strokes = const [],
  }) async {
    final controller = InkController(strokes: strokes);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(body: NativeInkCanvas(controller: controller)),
      ),
    );
    await tester.pump();
    return controller;
  }

  List<String> methods() => [for (final c in toNative) c.method];

  Map<String, Object> strokeMap(String id) => {
    'id': id,
    'color': 0xFF000000,
    'width': 3.0,
    'points': Float64List.fromList([10, 10, 0.5, 20, 20, 0.6]),
  };

  testWidgets('创建后下发已有笔迹、当前的笔和"只用笔书写"设置', (tester) async {
    await pumpCanvas(
      tester,
      strokes: const [
        InkStroke(
          id: 'old',
          points: [InkPoint(1, 1, 0.5)],
          color: InkColor.blue,
          width: 3,
        ),
      ],
    );
    expect(methods(), ['setStrokes', 'setTool', 'setStylusOnly']);
    final strokes = (toNative.first.arguments as Map)['strokes'] as List;
    expect((strokes.single as Map)['id'], 'old');
    expect((toNative[1].arguments as Map)['tool'], 'pen');
  }, variant: ios);

  testWidgets('原生写完一笔 → 记入控制器；撤销 / 重做同步到原生画布', (tester) async {
    final controller = await pumpCanvas(tester);
    toNative.clear();

    await fromNative(tester, 'strokeFinished', {'stroke': strokeMap('n1')});
    expect(controller.strokes.single.id, 'n1');
    expect(controller.strokes.single.points, hasLength(2));
    // 笔迹本来就在原生画布上，不需要再发回去
    expect(toNative, isEmpty);

    controller.undo();
    await tester.pump();
    expect(methods(), ['removeStrokes']);

    controller.redo();
    await tester.pump();
    expect(methods(), ['removeStrokes', 'addStroke']);
  }, variant: ios);

  testWidgets('橡皮：原生报告位置，控制器判断擦掉哪一笔并同步删除', (tester) async {
    final controller = await pumpCanvas(tester);
    await fromNative(tester, 'strokeFinished', {'stroke': strokeMap('n1')});
    controller.selectTool(InkTool.eraser);
    await tester.pump();
    expect((toNative.last.arguments as Map)['tool'], 'eraser');

    toNative.clear();
    await fromNative(tester, 'eraseAt', {'x': 15.0, 'y': 15.0});
    expect(controller.strokes, isEmpty);
    expect(methods(), ['removeStrokes']);

    // 撤销擦除：笔迹要回到原来的位置，整体重新下发
    controller.undo();
    await tester.pump();
    expect(methods().last, 'addStroke');
  }, variant: ios);

  testWidgets('检测到手写笔后自动开启"只用笔书写"', (tester) async {
    final controller = await pumpCanvas(tester);
    toNative.clear();
    await fromNative(tester, 'stylusDetected');
    expect(controller.stylusOnly, isTrue);
    expect(toNative.single.method, 'setStylusOnly');
    expect((toNative.single.arguments as Map)['value'], isTrue);
  }, variant: ios);

  /// 铅笔是 Dart 这边的笔触（更细、颜色向纸色靠近的实色），原生那边没有新工具：
  /// 仍然是 `setTool(pen, 颜色, 粗细)`（docs/tech/native-ink.md「铅笔」）。
  group('铅笔', () {
    Map<Object?, Object?> lastTool() =>
        toNative.lastWhere((c) => c.method == 'setTool').arguments as Map;
    double luminance(Object? argb) => Color(argb! as int).computeLuminance();

    testWidgets('选铅笔：对原生仍是 pen 工具，颜色是更浅的实色、粗细 2；换回笔就恢复', (tester) async {
      final controller = await pumpCanvas(tester);
      final pen = Map.of(lastTool());
      expect(pen['tool'], 'pen');
      expect(pen['width'], 3.0);

      controller.selectTool(InkTool.pencil);
      await tester.pump();
      final pencil = lastTool();
      expect(pencil['tool'], 'pen', reason: '原生没有铅笔这个工具');
      expect(pencil['width'], 2.0);
      expect(pencil['color'], isNot(pen['color']));
      expect(Color(pencil['color']! as int).a, 1, reason: '实色，不用透明度');
      expect(luminance(pencil['color']), greaterThan(luminance(pen['color'])));

      controller.selectTool(InkTool.pen);
      await tester.pump();
      expect(lastTool(), pen);
    }, variant: ios);

    testWidgets('选铅笔再换笔色：新颜色也按铅笔调浅', (tester) async {
      final controller = await pumpCanvas(tester);
      controller.selectTool(InkTool.pencil);
      await tester.pump();
      final black = lastTool();
      controller.selectColor(InkColor.red);
      await tester.pump();
      final red = lastTool();
      expect(red['tool'], 'pen');
      expect(red['width'], 2.0);
      expect(red['color'], isNot(black['color']));
      expect(controller.tool, InkTool.pencil);
    }, variant: ios);

    testWidgets('原生写完一笔时选的是铅笔：记成铅笔、粗细 2；清空再撤销，重新下发的还是铅笔的颜色和粗细', (tester) async {
      final controller = await pumpCanvas(tester);
      controller.selectTool(InkTool.pencil);
      await tester.pump();
      final pencilColor = lastTool()['color'];
      toNative.clear();

      await fromNative(tester, 'strokeFinished', {'stroke': strokeMap('n1')});
      expect(controller.strokes.single.brush, InkBrush.pencil);
      expect(controller.strokes.single.width, 2);
      expect(toNative, isEmpty, reason: '笔迹本来就在原生画布上');

      controller.clear();
      await tester.pump();
      controller.undo();
      await tester.pump();
      final added = toNative.lastWhere((c) => c.method == 'addStroke');
      final stroke = (added.arguments as Map)['stroke'] as Map;
      expect(stroke['color'], pencilColor);
      expect(stroke['width'], 2.0);
    }, variant: ios);

    testWidgets('载入存档里的铅笔笔迹：下发的颜色比同色的笔浅、粗细 2', (tester) async {
      await pumpCanvas(
        tester,
        strokes: const [
          InkStroke(
            id: 'pen',
            points: [InkPoint(1, 1, 0.5)],
            color: InkColor.primary,
            width: 3,
          ),
          InkStroke(
            id: 'pencil',
            points: [InkPoint(1, 5, 0.5)],
            color: InkColor.primary,
            width: 2,
            brush: InkBrush.pencil,
          ),
        ],
      );
      final sent = ((toNative.first.arguments as Map)['strokes'] as List)
          .cast<Map<Object?, Object?>>();
      expect(sent.map((s) => s['id']), ['pen', 'pencil']);
      expect(sent[1]['width'], 2.0);
      expect(
        luminance(sent[1]['color']),
        greaterThan(luminance(sent[0]['color'])),
      );
    }, variant: ios);
  });

  group('InkSurface', () {
    const pluginChannel = MethodChannel('native_ink');

    setUp(() {
      messenger.setMockMethodCallHandler(
        pluginChannel,
        (call) async => call.method == 'isAvailable',
      );
    });

    tearDown(() => messenger.setMockMethodCallHandler(pluginChannel, null));

    AppConfig config({required bool nativeInk}) => AppConfig(
      environment: AppEnvironment.dev,
      apiBaseUrl: 'http://localhost',
      useMockServices: true,
      seedDemoData: false,
      appVersion: 'test',
      nativeInk: nativeInk,
    );

    Future<void> pumpSurface(
      WidgetTester tester,
      InkController controller, {
      bool nativeInk = true,
      bool showPaper = true,
    }) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appConfigProvider.overrideWithValue(config(nativeInk: nativeInk)),
          ],
          child: MaterialApp(
            theme: AppTheme.light(),
            home: Scaffold(
              body: InkSurface(controller: controller, showPaper: showPaper),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump();
    }

    testWidgets('平台支持时用原生画布', (tester) async {
      await pumpSurface(tester, InkController());
      expect(find.byType(NativeInkCanvas), findsOneWidget);
    }, variant: ios);

    testWidgets('启动参数 NATIVE_INK=false 时用 Flutter 版', (tester) async {
      await pumpSurface(tester, InkController(), nativeInk: false);
      expect(find.byType(NativeInkCanvas), findsNothing);
      expect(find.byType(InkCanvas), findsOneWidget);
    }, variant: ios);

    /// 画布下面那层不透明的纸（`AppColors.paper`）。
    Finder paperUnder(Finder canvas) => find.descendant(
      of: canvas,
      matching: find.byWidgetPredicate(
        (w) => w is ColoredBox && w.color == AppColors.light.paper,
      ),
    );

    testWidgets('showPaper 默认开：原生版和 Flutter 版都在画布下面铺一层不透明的纸', (tester) async {
      await pumpSurface(tester, InkController());
      expect(paperUnder(find.byType(NativeInkCanvas)), findsOneWidget);

      await pumpSurface(tester, InkController(), nativeInk: false);
      expect(paperUnder(find.byType(InkCanvas)), findsOneWidget);
    }, variant: ios);

    testWidgets('showPaper: false：不铺纸，由外面的容器给底色（草稿纸弹层的半透明纸）；画布照常在', (
      tester,
    ) async {
      await pumpSurface(tester, InkController(), showPaper: false);
      expect(find.byType(NativeInkCanvas), findsOneWidget);
      expect(paperUnder(find.byType(NativeInkCanvas)), findsNothing);

      await pumpSurface(
        tester,
        InkController(),
        nativeInk: false,
        showPaper: false,
      );
      expect(find.byType(InkCanvas), findsOneWidget);
      expect(paperUnder(find.byType(InkCanvas)), findsNothing);
    }, variant: ios);

    testWidgets('原生画布出错：当场换成 Flutter 版，已写的笔迹不丢', (tester) async {
      failOn = 'setStrokes';
      final controller = InkController(
        strokes: const [
          InkStroke(
            id: 'old',
            points: [InkPoint(1, 1, 0.5)],
            color: InkColor.primary,
            width: 3,
          ),
        ],
      );
      await pumpSurface(tester, controller);
      await tester.pump();

      expect(find.byType(NativeInkCanvas), findsNothing);
      expect(find.byType(InkCanvas), findsOneWidget);
      expect(controller.strokes.single.id, 'old');
    }, variant: ios);
  });
}
