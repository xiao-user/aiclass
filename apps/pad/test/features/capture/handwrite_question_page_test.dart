import 'dart:async';
import 'dart:typed_data';

import 'package:aiclass_pad/app/router/app_router.dart';
import 'package:aiclass_pad/app/router/app_routes.dart';
import 'package:aiclass_pad/core/error/app_exception.dart';
import 'package:aiclass_pad/design_system/design_system.dart';
import 'package:aiclass_pad/features/capture/data/image_pipeline.dart';
import 'package:aiclass_pad/features/capture/domain/capture_models.dart';
import 'package:aiclass_pad/features/capture/presentation/capture_flow_controller.dart';
import 'package:aiclass_pad/shared/ink/ink_controller.dart';
import 'package:aiclass_pad/shared/ink/ink_models.dart';
import 'package:aiclass_pad/shared/ink/ink_surface.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

import '../../support/app_harness.dart';
import '../../support/pad_actions.dart';

void main() {
  Future<void> until(AppHarness h, bool Function() done) async {
    for (var i = 0; i < 120; i++) {
      if (done()) return;
      await h.tester.pump(const Duration(milliseconds: 50));
      await h.tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
    }
    fail('手写识别流程没有到达预期状态');
  }

  Future<AppHarness> open(
    WidgetTester tester,
    _HeldPreparePipeline pipeline,
  ) async {
    final h = AppHarness(tester);
    await h.start(
      overrides: [imagePipelineProvider.overrideWithValue(pipeline)],
    );
    h.go(AppRoutes.handwrite);
    await h.settle();
    final ink = tester.widget<InkSurface>(find.byType(InkSurface)).controller;
    ink
      ..begin(const Offset(80, 80), 0.5)
      ..extend(const Offset(160, 160), 0.5)
      ..end();
    await tester.pump();
    await tester.tap(padAction('识别'));
    await until(h, () => pipeline.prepared != null);
    addTearDown(() {
      if (!pipeline.release.isCompleted) pipeline.release.complete();
      pipeline.prepared?.source.dispose();
    });
    return h;
  }

  testWidgets('工具托盘悬浮于纸面内并留安全距离，识别紧邻清空；选铅笔后笔触不变', (tester) async {
    final h = AppHarness(tester);
    await h.start();
    h.go(AppRoutes.handwrite);
    await h.settle();

    final canvas = tester.getRect(find.byType(InkSurface));
    final tray = tester.getRect(find.byType(AppToolTray));
    final recognize = tester.getRect(padAction('识别'));
    expect(canvas.contains(tray.topLeft), isTrue, reason: '托盘悬浮在完整画布内');
    expect(canvas.contains(tray.bottomRight), isTrue);
    expect(tray.contains(recognize.center), isTrue);
    expect(canvas.bottom - tray.bottom, AppSpacing.xl);
    expect(tray.bottom, 820 - AppSpacing.xl - AppSpacing.xl);
    expect(find.text('把题目写在下面，写完点「识别」。'), findsNothing);
    final clear = tester.getRect(
      find.byWidgetPredicate((w) => w is AppTrayButton && w.tooltip == '清空'),
    );
    final button = padAction('识别');
    expect(tester.getRect(button).left - clear.right, AppSpacing.s);
    expect(find.byType(AppActionBar), findsNothing);
    expect(
      find.descendant(of: find.byType(AppToolTray), matching: button),
      findsOneWidget,
    );
    expect(tray.center.dx, closeTo(canvas.center.dx, 0.5));

    final ink = tester.widget<InkSurface>(find.byType(InkSurface)).controller;
    expect(ink.tool, InkTool.pen);
    await tester.tap(
      find.byWidgetPredicate((w) => w is AppTrayTool && w.label == '铅笔'),
    );
    await tester.pump(const Duration(milliseconds: 300));
    expect(ink.tool, InkTool.pencil);
    ink
      ..begin(const Offset(80, 80), 0.5)
      ..extend(const Offset(160, 160), 0.5)
      ..end();
    expect(ink.strokes.single.brush, InkBrush.pencil);

    await tester.pump();
    await tester.tap(find.bySemanticsLabel('撤销').first);
    await tester.pump(const Duration(milliseconds: 300));
    expect(ink.strokes, isEmpty, reason: '托盘上的撤销接在这一页的画布上');
    await h.finish();
  });

  for (final size in [const Size(820, 1180), const Size(320, 700)]) {
    testWidgets('手写页 $size：托盘悬浮在纸面内，底部保留安全区、页边距和 24dp', (tester) async {
      final h = AppHarness(tester);
      await h.start(size: size);
      tester.view
        ..padding = const FakeViewPadding(bottom: 34)
        ..viewPadding = const FakeViewPadding(bottom: 34);
      h.go(AppRoutes.handwrite);
      await h.settle();
      final tray = tester.getRect(find.byType(AppToolTray));
      final canvas = tester.getRect(find.byType(InkSurface));
      final pageInsets = PageBody.paddingFor(
        tester.element(find.byType(InkSurface)).windowSize,
      );
      expect(canvas.bottom, size.height - 34 - pageInsets.bottom);
      expect(tray.bottom, canvas.bottom - AppSpacing.xl);
      expect(canvas.contains(tray.center), isTrue);
      final action = find.byWidgetPredicate(
        (w) => w is AppTrayButton && w.tooltip == '识别',
      );
      expect(
        find.descendant(of: find.byType(AppToolTray), matching: action),
        findsOneWidget,
      );
      expect(find.byType(AppActionBar), findsNothing);
      expect(tray.contains(tester.getRect(action).center), isTrue);
      expect(tester.takeException(), isNull);
      await h.finish();
    });
  }

  testWidgets('清空确认覆盖整个窗口，包含顶栏；取消保留、确认才清除', (tester) async {
    final h = AppHarness(tester);
    await h.start();
    h.go(AppRoutes.handwrite);
    await h.settle();
    final ink = tester.widget<InkSurface>(find.byType(InkSurface)).controller;
    ink.commitStroke('clear-me', const [InkPoint(80, 80, 0.5)]);
    await tester.pump();
    final clear = find.byWidgetPredicate(
      (w) => w is AppTrayButton && w.tooltip == '清空',
    );
    await tester.tap(clear);
    await h.settle();
    final barrier = find.byType(ModalBarrier).last;
    expect(tester.getRect(barrier), const Rect.fromLTWH(0, 0, 1180, 820));
    expect(
      tester.widget<ModalBarrier>(barrier).color,
      tester.element(find.byType(AppDialog)).appColors.scrim,
    );
    expect(find.text('清空所有笔迹？'), findsOneWidget);
    expect(find.byKey(const ValueKey('circle-ask-entry')), findsNothing);
    await tester.tapAt(const Offset(1150, 20));
    await h.settle();
    expect(h.location, AppRoutes.handwrite);
    expect(ink.strokes, hasLength(1));
    expect(find.byKey(const ValueKey('circle-ask-entry')), findsOneWidget);
    await tester.tap(clear);
    await h.settle();
    await tester.tap(find.text('清空'));
    await h.settle();
    expect(ink.strokes, isEmpty);
    expect(tester.widget<AppTrayButton>(padAction('识别')).onPressed, isNull);
    await h.finish();
  });

  group('从讲题页草稿纸的「当新题问」带来的笔迹', () {
    InkStroke line(String id, double x1, double y1, double x2, double y2) =>
        InkStroke(
          id: id,
          points: [InkPoint(x1, y1, 0.5), InkPoint(x2, y2, 0.5)],
          color: InkColor.blue,
          width: 3,
          brush: InkBrush.pencil,
        );

    Future<AppHarness> openWith(
      WidgetTester tester,
      Object? extra, {
      List<Override> overrides = const [],
    }) async {
      final h = AppHarness(tester);
      await h.start(overrides: overrides);
      unawaited(
        h.container
            .read(appRouterProvider)
            .push(AppRoutes.handwrite, extra: extra),
      );
      await h.settle();
      return h;
    }

    InkController canvas(WidgetTester tester) =>
        tester.widget<InkSurface>(find.byType(InkSurface)).controller;

    testWidgets('放得下的原样放在画布上：一笔一笔、颜色笔触都在，识别键可点', (tester) async {
      final strokes = [
        line('a', 100, 100, 300, 100),
        line('b', 100, 150, 200, 200),
      ];
      final h = await openWith(tester, strokes);

      final ink = canvas(tester);
      expect(ink.strokes.map((s) => s.id), ['a', 'b']);
      expect(ink.strokes.first.points.map((p) => (p.x, p.y)), [
        (100, 100),
        (300, 100),
      ]);
      expect(ink.strokes.first.color, InkColor.blue);
      expect(ink.strokes.first.brush, InkBrush.pencil);
      expect(
        tester.widget<AppTrayButton>(padAction('识别')).onPressed,
        isNotNull,
      );
      await h.finish();
    });

    testWidgets('比画布大的缩小进画布，位置关系不变，一笔都不出界', (tester) async {
      final strokes = [
        line('wide', 0, 0, 3000, 0),
        line('tall', 1500, 0, 1500, 2000),
      ];
      final h = await openWith(tester, strokes);

      final size = tester.getSize(find.byType(InkSurface));
      final points = [for (final s in canvas(tester).strokes) ...s.points];
      for (final p in points) {
        expect(p.x, inInclusiveRange(16, size.width - 16));
        expect(p.y, inInclusiveRange(16, size.height - 16));
      }
      final wide = canvas(tester).strokes[0].points;
      final tall = canvas(tester).strokes[1].points;
      expect(
        (wide[0].x + wide[1].x) / 2,
        closeTo(tall[0].x, 0.001),
        reason: '竖线仍在横线正中间',
      );
      expect(tall[0].y, closeTo(wide[0].y, 0.001), reason: '竖线仍从横线上起笔');
      await h.finish();
    });

    testWidgets('带来的笔迹点「识别」会导出去识别，和自己写的一样', (tester) async {
      final pipeline = _HeldPreparePipeline();
      final h = await openWith(
        tester,
        [line('a', 100, 100, 300, 100)],
        overrides: [imagePipelineProvider.overrideWithValue(pipeline)],
      );
      await tester.tap(padAction('识别'));
      await until(h, () => pipeline.prepared != null);
      addTearDown(() {
        if (!pipeline.release.isCompleted) pipeline.release.complete();
        pipeline.prepared?.source.dispose();
      });
      expect(pipeline.prepared, isNotNull);
      await h.finish();
    });

    testWidgets('带来的笔迹能用托盘清空：清空后识别键不可点', (tester) async {
      final h = await openWith(tester, [line('a', 100, 100, 300, 100)]);
      canvas(tester).clear();
      await tester.pump();
      expect(canvas(tester).strokes, isEmpty);
      expect(tester.widget<AppTrayButton>(padAction('识别')).onPressed, isNull);
      await h.finish();
    });

    testWidgets('什么都没带（从首页进来）：画布是空的', (tester) async {
      final h = await openWith(tester, null);
      expect(canvas(tester).strokes, isEmpty);
      await h.finish();
    });

    testWidgets('带来的不是笔迹（别处误传了别的东西）：当作没带，画布是空的', (tester) async {
      final h = await openWith(tester, '不是笔迹');
      expect(canvas(tester).strokes, isEmpty);
      await h.finish();
    });
  });

  testWidgets('手写图片还在准备时退出：迟到的源图被释放', (tester) async {
    final pipeline = _HeldPreparePipeline();
    final h = await open(tester, pipeline);
    final prepared = pipeline.prepared!;
    h.go(AppRoutes.home);
    await h.settle();
    expect(h.container.read(captureFlowProvider).stage, CaptureStage.idle);
    pipeline.release.complete();
    await until(h, () => pipeline.returned);
    await h.settle(2);
    await tester.runAsync(() async {
      await expectLater(
        const ImagePipeline().process(prepared, Quad.inset()),
        throwsA(isA<CancelledException>()),
      );
    });
    expect(h.location, AppRoutes.home);
    await h.finish();
  });

  testWidgets('手写识别进入讲题时保留源图，返回手写页后释放', (tester) async {
    final pipeline = _HeldPreparePipeline();
    final h = await open(tester, pipeline);
    final prepared = pipeline.prepared!;
    pipeline.release.complete();
    await until(h, () => h.location == AppRoutes.solve);
    await h.settle();
    expect(
      h.container.read(captureFlowProvider).prepared?.source,
      same(prepared.source),
    );
    final processed = await tester.runAsync(
      () => const ImagePipeline().process(prepared, Quad.inset()),
    );
    expect(processed, isNotNull);
    h.container.read(appRouterProvider).pop();
    await until(h, () => h.location == AppRoutes.handwrite);
    await h.settle();
    expect(h.container.read(captureFlowProvider).prepared, isNull);
    await tester.runAsync(() async {
      await expectLater(
        const ImagePipeline().process(prepared, Quad.inset()),
        throwsA(isA<CancelledException>()),
      );
    });
    await h.finish();
  });
}

class _HeldPreparePipeline extends ImagePipeline {
  final release = Completer<void>();
  PreparedImage? prepared;
  bool returned = false;

  @override
  Future<PreparedImage> prepare(
    Uint8List raw, {
    bool detectDocument = false,
  }) async {
    final result = await super.prepare(raw, detectDocument: detectDocument);
    prepared = result;
    await release.future;
    returned = true;
    return result;
  }
}
