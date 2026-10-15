import 'dart:typed_data';

import 'package:aiclass_pad/design_system/design_system.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'design_harness.dart';

void main() {
  final variants = <String, Widget Function(bool)>{
    'FlippingBook': (playing) => FlippingBook(size: 160, playing: playing),
    'RotatingPages': (playing) => RotatingPages(size: 160, playing: playing),
  };

  Future<void> mount(WidgetTester tester, Widget child) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 320);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(designApp(child));
  }

  Future<void> advance(WidgetTester tester, int milliseconds) async {
    for (var elapsed = 0; elapsed < milliseconds; elapsed += 20) {
      await tester.pump(const Duration(milliseconds: 20));
    }
  }

  Future<Uint8List> pixels(WidgetTester tester, GlobalKey key) async {
    return (await tester.runAsync(() async {
      final boundary =
          key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await boundary.toImage();
      final data = await image.toByteData();
      final bytes = Uint8List.fromList(data!.buffer.asUint8List());
      image.dispose();
      return bytes;
    }))!;
  }

  for (final variant in variants.entries) {
    testWidgets('${variant.key} 透明底、暂停初始可见，更换父背景不改变动画', (tester) async {
      final key = GlobalKey();
      var background = const Color(0xFFFFFFFF);
      late StateSetter update;
      await mount(
        tester,
        StatefulBuilder(
          builder: (_, setState) {
            update = setState;
            return ColoredBox(
              color: background,
              child: Center(
                child: RepaintBoundary(key: key, child: variant.value(false)),
              ),
            );
          },
        ),
      );
      final first = await pixels(tester, key);
      var transparent = 0;
      var painted = 0;
      for (var i = 3; i < first.length; i += 4) {
        if (first[i] == 0) transparent++;
        if (first[i] > 0) painted++;
      }
      expect(first[3], 0, reason: '组件角落不能覆盖父级背景');
      expect(transparent, greaterThan(first.length / 4 * 0.1));
      expect(painted, greaterThan(1000), reason: '暂停初次构建不能是空白');
      update(() => background = const Color(0xFF182430));
      await tester.pump();
      await advance(tester, 800);
      expect(await pixels(tester, key), first);
    });

    testWidgets('${variant.key} playing 暂停并保持相位，恢复后继续播放', (tester) async {
      final key = GlobalKey();
      var playing = true;
      late StateSetter update;
      await mount(
        tester,
        StatefulBuilder(
          builder: (_, setState) {
            update = setState;
            return Center(
              child: RepaintBoundary(key: key, child: variant.value(playing)),
            );
          },
        ),
      );
      await advance(tester, 800);
      update(() => playing = false);
      await tester.pump();
      final paused = await pixels(tester, key);
      await advance(tester, 1000);
      expect(await pixels(tester, key), paused);
      update(() => playing = true);
      await tester.pump();
      expect(await pixels(tester, key), paused, reason: '恢复时不重播入场或跳帧');
      await advance(tester, 600);
      expect(await pixels(tester, key), isNot(paused));
    });

    testWidgets('${variant.key} TickerMode 隐藏时暂停，恢复不追赶错过时间', (tester) async {
      final key = GlobalKey();
      var enabled = true;
      late StateSetter update;
      await mount(
        tester,
        StatefulBuilder(
          builder: (_, setState) {
            update = setState;
            return TickerMode(
              enabled: enabled,
              child: Center(
                child: RepaintBoundary(key: key, child: variant.value(true)),
              ),
            );
          },
        ),
      );
      await advance(tester, 800);
      update(() => enabled = false);
      await tester.pump();
      final hidden = await pixels(tester, key);
      await tester.pump(const Duration(seconds: 10));
      expect(await pixels(tester, key), hidden);
      update(() => enabled = true);
      await tester.pump();
      expect(await pixels(tester, key), hidden);
      await advance(tester, 600);
      expect(await pixels(tester, key), isNot(hidden));
    });
  }

  testWidgets('暂停的翻页书可以切换展开形态，仍然是同一个组件', (tester) async {
    final key = GlobalKey();
    var expanded = false;
    late StateSetter update;
    await mount(
      tester,
      StatefulBuilder(
        builder: (_, setState) {
          update = setState;
          return Center(
            child: RepaintBoundary(
              key: key,
              child: FlippingBook(playing: false, expanded: expanded),
            ),
          );
        },
      ),
    );
    final state = tester.state(find.byType(FlippingBook));
    final book = await pixels(tester, key);
    update(() => expanded = true);
    await tester.pump();
    final fan = await pixels(tester, key);
    expect(fan, isNot(book));
    await advance(tester, 1000);
    expect(await pixels(tester, key), fan);
    expect(tester.state(find.byType(FlippingBook)), same(state));
  });
}
