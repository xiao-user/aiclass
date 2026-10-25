import 'dart:typed_data';

import 'package:aiclass_pad/design_system/design_system.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'design_harness.dart';

void main() {
  final boundaryKey = GlobalKey();
  Future<void> render(
    WidgetTester tester, {
    HubHue? hue,
    bool selected = false,
  }) => tester.pumpWidget(
    designApp(
      Center(
        child: RepaintBoundary(
          key: boundaryKey,
          child: ColoredBox(
            color: HubPalette.backdropBottom,
            child: HubGraphOrb(
              diameter: 64,
              hue: hue,
              selected: selected,
              child: const SizedBox.shrink(),
            ),
          ),
        ),
      ),
    ),
  );
  Future<Uint8List> pixels(WidgetTester tester) async {
    final bytes = await tester.runAsync(() async {
      final boundary =
          boundaryKey.currentContext!.findRenderObject()!
              as RenderRepaintBoundary;
      final image = await boundary.toImage();
      final data = await image.toByteData();
      image.dispose();
      return data!.buffer.asUint8List();
    });
    return bytes!;
  }

  testWidgets('六种状态实际像素可区分，选中仍保留青色与绿色差异', (tester) async {
    final frames = <Uint8List>[];
    for (final hue in [
      null,
      HubHue.blue,
      HubHue.cyan,
      HubHue.emerald,
      HubHue.amber,
      HubHue.coral,
    ]) {
      await render(tester, hue: hue);
      await tester.pumpAndSettle();
      frames.add(await pixels(tester));
    }
    for (var i = 0; i < frames.length; i++) {
      for (var j = i + 1; j < frames.length; j++) {
        expect(frames[i], isNot(orderedEquals(frames[j])));
      }
    }
    await render(tester, hue: HubHue.cyan, selected: true);
    await tester.pumpAndSettle();
    final cyan = await pixels(tester);
    await render(tester, hue: HubHue.emerald, selected: true);
    await tester.pumpAndSettle();
    final green = await pixels(tester);
    expect(cyan, isNot(orderedEquals(green)));
    // 独立观察中心色：青色蓝通道高于绿，翡翠色绿通道高于蓝。
    const center = ((80 ~/ 2) * 80 + 80 ~/ 2) * 4;
    expect(cyan[center + 2], greaterThan(cyan[center + 1]));
    expect(green[center + 1], greaterThan(green[center + 2]));
  });

  testWidgets('选中与取消均经过中间画面，400ms后静止无循环', (tester) async {
    await render(tester, hue: HubHue.coral);
    await tester.pumpAndSettle();
    final start = await pixels(tester);
    await render(tester, hue: HubHue.coral, selected: true);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    final mid = await pixels(tester);
    await tester.pump(const Duration(milliseconds: 300));
    final end = await pixels(tester);
    expect(mid, isNot(orderedEquals(start)));
    expect(mid, isNot(orderedEquals(end)));
    // 最后一帧允许一个 vsync 的提交余量，之后不应继续排帧。
    await tester.pump(const Duration(milliseconds: 16));
    expect(tester.binding.hasScheduledFrame, isFalse);
    await render(tester, hue: HubHue.coral);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    final reversing = await pixels(tester);
    expect(reversing, isNot(orderedEquals(end)));
    expect(reversing, isNot(orderedEquals(start)));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 16));
    expect(await pixels(tester), orderedEquals(start));
  });

  testWidgets('减少动态效果直接切换为最终选中画面', (tester) async {
    await render(tester, hue: HubHue.amber, selected: true);
    await tester.pumpAndSettle();
    final selected = await pixels(tester);
    await render(tester, hue: HubHue.amber);
    await tester.pumpAndSettle();
    disableAnimationsFor(tester);
    await tester.pump();
    await render(tester, hue: HubHue.amber, selected: true);
    await tester.pump();
    expect(await pixels(tester), orderedEquals(selected));
    expect(tester.binding.hasScheduledFrame, isFalse);
  });
}
