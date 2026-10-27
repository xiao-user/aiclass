import 'dart:async';
import 'dart:typed_data';

import 'package:aiclass_pad/app/router/app_router.dart';
import 'package:aiclass_pad/app/router/app_routes.dart';
import 'package:aiclass_pad/core/error/app_exception.dart';
import 'package:aiclass_pad/design_system/design_system.dart';
import 'package:aiclass_pad/features/capture/data/image_pipeline.dart';
import 'package:aiclass_pad/features/capture/domain/capture_models.dart';
import 'package:aiclass_pad/features/capture/presentation/capture_flow_controller.dart';
import 'package:aiclass_pad/shared/ink/ink_models.dart';
import 'package:aiclass_pad/shared/ink/ink_surface.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/app_harness.dart';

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
    await tester.tap(find.text('识别'));
    await until(h, () => pipeline.prepared != null);
    addTearDown(() {
      if (!pipeline.release.isCompleted) pipeline.release.complete();
      pipeline.prepared?.source.dispose();
    });
    return h;
  }

  testWidgets('工具托盘在画布下面、识别栏上面，在画布下居中；选铅笔后写出来的一笔是铅笔', (tester) async {
    final h = AppHarness(tester);
    await h.start();
    h.go(AppRoutes.handwrite);
    await h.settle();

    final canvas = tester.getRect(find.byType(InkSurface));
    final tray = tester.getRect(find.byType(AppToolTray));
    final recognize = tester.getRect(find.text('识别'));
    expect(tray.top, greaterThanOrEqualTo(canvas.bottom), reason: '不盖在原生画布上');
    expect(tray.bottom, lessThanOrEqualTo(recognize.top));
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
