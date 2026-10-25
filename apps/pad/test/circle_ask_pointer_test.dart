// 圈选的指针规则（docs/product/features/circle-ask.md）：笔优先于触摸，手指也能圈，
// 系统取消不提交；手掌先落下并一直按着，或者笔圈到一半才取消手掌，都不能让笔圈不出来。
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:aiclass_pad/features/ask/data/ask_providers.dart';
import 'package:aiclass_pad/features/ask/data/mock/mock_ask_repository.dart';
import 'package:aiclass_pad/features/ask/data/selection_reader.dart';
import 'package:aiclass_pad/shared/circle/circle_capture.dart';
import 'package:dio/dio.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/app_harness.dart';

class _Reader extends SelectionReader {
  _Reader() : super(Dio(), mock: true);
  int calls = 0;
  @override
  Future<String?> read(Uint8List image, String source, CancelToken cancel) {
    calls++;
    return Future.value('x + 3');
  }
}

Future<ui.Image> _snapshot() async {
  final recorder = ui.PictureRecorder();
  ui.Canvas(recorder).drawColor(const Color(0xfffafafa), ui.BlendMode.src);
  final picture = recorder.endRecording();
  final image = await picture.toImage(1180, 820);
  picture.dispose();
  return image;
}

/// 画一个整圈但不抬笔，返回这支笔 / 这根手指。
Future<TestGesture> _circle(
  WidgetTester tester,
  PointerDeviceKind kind,
  int pointer, {
  Offset center = const Offset(300, 300),
  double radius = 100,
  int steps = 60,
}) async {
  final stroke = await tester.startGesture(
    center + Offset(radius, 0),
    kind: kind,
    pointer: pointer,
  );
  for (var i = 1; i <= steps; i++) {
    await stroke.moveTo(
      center +
          Offset(math.cos(i * math.pi / 30), math.sin(i * math.pi / 30)) *
              radius,
    );
  }
  return stroke;
}

/// 打开圈选，执行 [body]，返回识别请求的次数。
Future<int> _reads(
  WidgetTester tester,
  Future<void> Function(AppHarness h) body,
) async {
  final reader = _Reader();
  final h = AppHarness(tester);
  await h.start(
    overrides: [
      circleSnapshotProvider.overrideWithValue((_) => _snapshot()),
      selectionReaderProvider.overrideWithValue(reader),
      askRepositoryProvider.overrideWithValue(MockAskRepository()),
    ],
  );
  try {
    await tester.tap(find.byKey(const ValueKey('circle-ask-entry')));
    await h.settle();
    await body(h);
    await h.settle(30);
    return reader.calls;
  } finally {
    await h.finish();
  }
}

void main() {
  const palmAt = Offset(900, 600);

  testWidgets('a stylus circle is read once', (tester) async {
    final reads = await _reads(tester, (h) async {
      final pen = await _circle(tester, PointerDeviceKind.stylus, 2);
      await pen.up();
    });
    expect(reads, 1);
  });

  testWidgets('a finger can circle too', (tester) async {
    final reads = await _reads(tester, (h) async {
      final finger = await _circle(tester, PointerDeviceKind.touch, 1);
      await finger.up();
    });
    expect(reads, 1);
  });

  testWidgets('a palm that stays down does not stop the pen', (tester) async {
    final reads = await _reads(tester, (h) async {
      final palm = await tester.startGesture(palmAt, pointer: 1);
      final pen = await _circle(tester, PointerDeviceKind.stylus, 2);
      await pen.up();
      await palm.up();
    });
    expect(reads, 1);
  });

  testWidgets(
    'the system cancelling the palm halfway does not lose the pen stroke',
    (tester) async {
      final reads = await _reads(tester, (h) async {
        final palm = await tester.startGesture(palmAt, pointer: 1);
        await palm.moveBy(const Offset(10, 10));
        final pen = await _circle(tester, PointerDeviceKind.stylus, 2);
        await palm.cancel();
        await pen.up();
      });
      expect(reads, 1);
    },
  );

  testWidgets('a palm cancelled before the pen lands is harmless', (
    tester,
  ) async {
    final reads = await _reads(tester, (h) async {
      final palm = await tester.startGesture(palmAt, pointer: 1);
      await palm.cancel();
      final pen = await _circle(tester, PointerDeviceKind.stylus, 2);
      await pen.up();
    });
    expect(reads, 1);
  });

  testWidgets('a palm landing mid-stroke is ignored', (tester) async {
    final reads = await _reads(tester, (h) async {
      final pen = await _circle(tester, PointerDeviceKind.stylus, 2);
      final palm = await tester.startGesture(palmAt, pointer: 1);
      await pen.up();
      await palm.up();
    });
    expect(reads, 1);
  });

  testWidgets('a cancelled stroke is not submitted and the next one works', (
    tester,
  ) async {
    final reads = await _reads(tester, (h) async {
      final cancelled = await _circle(tester, PointerDeviceKind.stylus, 2);
      await cancelled.cancel();
      await h.settle();
      expect(h.tester.takeException(), isNull);
      final next = await _circle(tester, PointerDeviceKind.stylus, 3);
      await next.up();
    });
    expect(reads, 1, reason: '取消的那一笔不提交，之后重新圈仍然可以');
  });
}
