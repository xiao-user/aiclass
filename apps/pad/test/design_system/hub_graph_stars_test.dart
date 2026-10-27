import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:aiclass_pad/design_system/design_system.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'design_harness.dart';

void main() {
  final key = GlobalKey();
  Future<void> render(
    WidgetTester tester, {
    bool visible = true,
    double width = 400,
  }) => tester.pumpWidget(
    designApp(
      Center(
        child: SizedBox(
          width: width,
          height: 240,
          child: TickerMode(
            enabled: visible,
            child: RepaintBoundary(key: key, child: const HubGraphStars()),
          ),
        ),
      ),
    ),
  );
  Future<Uint8List> pixels(WidgetTester tester) async =>
      (await tester.runAsync(() async {
        final boundary =
            key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
        final image = await boundary.toImage();
        final data = await image.toByteData();
        image.dispose();
        return data!.buffer.asUint8List();
      }))!;

  testWidgets('星点稀疏，位置与明暗缓慢变化，循环接缝连续且只重绘装饰', (tester) async {
    await render(tester);
    await tester.pump();
    final initial = await pixels(tester);
    final painter = tester
        .widget<CustomPaint>(
          find.descendant(
            of: find.byType(HubGraphStars),
            matching: find.byType(CustomPaint),
          ),
        )
        .painter;
    final painted = [
      for (var i = 3; i < initial.length; i += 4)
        if (initial[i] != 0) i,
    ];
    expect(
      painted.length,
      inExclusiveRange(50, 400 * 240 ~/ 20),
      reason: '星点占比小，留下充足空白',
    );
    await tester.pump(const Duration(seconds: 3));
    final moving = await pixels(tester);
    expect(moving, isNot(orderedEquals(initial)));
    final initialDots = {
      for (var i = 3; i < initial.length; i += 4)
        if (initial[i] > 12) i,
    };
    final movedDots = {
      for (var i = 3; i < moving.length; i += 4)
        if (moving[i] > 12) i,
    };
    expect(
      movedDots.difference(initialDots).length,
      greaterThan(40),
      reason: '星点有实际位移，而不只是原地改变透明度',
    );
    expect(
      tester
          .widget<CustomPaint>(
            find.descendant(
              of: find.byType(HubGraphStars),
              matching: find.byType(CustomPaint),
            ),
          )
          .painter,
      same(painter),
      reason: '时钟不重建组件或重新随机生成星点',
    );
    await tester.pump(AppMotion.graphStars - const Duration(seconds: 3));
    expect(
      await pixels(tester),
      orderedEquals(initial),
      reason: '周期回到相同画面，不出现重排或全暗帧',
    );
    expect(tester.binding.hasScheduledFrame, isTrue);
  });

  testWidgets('隐藏暂停并保留画面，显示恢复，减少动态效果静止', (tester) async {
    await render(tester);
    await tester.pump(const Duration(seconds: 2));
    await render(tester, visible: false);
    await tester.pump();
    final hidden = await pixels(tester);
    await tester.pump(const Duration(seconds: 3));
    expect(await pixels(tester), orderedEquals(hidden));
    expect(tester.binding.hasScheduledFrame, isFalse);
    await render(tester);
    await tester.pump();
    await tester.pump(const Duration(seconds: 3));
    expect(await pixels(tester), isNot(orderedEquals(hidden)));
    disableAnimationsFor(tester);
    await tester.pump();
    final still = await pixels(tester);
    await tester.pump(const Duration(seconds: 3));
    expect(await pixels(tester), orderedEquals(still));
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('星点层不拦截点击与拖动', (tester) async {
    var taps = 0;
    var pans = 0;
    await tester.pumpWidget(
      designApp(
        Stack(
          children: [
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => taps++,
                onPanUpdate: (_) => pans++,
              ),
            ),
            const Positioned.fill(child: HubGraphStars()),
          ],
        ),
      ),
    );
    await tester.tapAt(const Offset(100, 100));
    expect(taps, 1);
    await tester.dragFrom(const Offset(100, 100), const Offset(80, 20));
    expect(pans, greaterThan(0));
    expect(taps, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('图集只创建一次，逐帧和旋转尺寸复用，组件销毁释放纹理', (tester) async {
    final onCreate = ui.Image.onCreate;
    final onDispose = ui.Image.onDispose;
    ui.Image? atlas;
    var created = 0;
    var disposed = 0;
    addTearDown(() {
      ui.Image.onCreate = onCreate;
      ui.Image.onDispose = onDispose;
    });
    ui.Image.onCreate = (image) {
      onCreate?.call(image);
      if (image.width == 64 && image.height == 32) {
        atlas = image;
        created++;
      }
    };
    ui.Image.onDispose = (image) {
      onDispose?.call(image);
      if (identical(image, atlas)) disposed++;
    };
    await render(tester);
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    await render(tester, width: 600);
    await tester.pump(const Duration(seconds: 1));
    expect(created, 1);
    expect(disposed, 0);
    await tester.pumpWidget(const SizedBox());
    expect(disposed, 1);
    expect(tester.takeException(), isNull);
  });
}
