import 'dart:math' as math;
import 'dart:ui';

import 'package:aiclass_pad/design_system/tokens/palette.dart';
import 'package:aiclass_pad/shared/circle/circle_capture.dart';
import 'package:aiclass_pad/shared/circle/circle_selection.dart';
import 'package:flutter_test/flutter_test.dart';

List<Offset> oval({
  Offset center = const Offset(100, 100),
  double radius = 50,
}) => [
  for (var i = 0; i <= 40; i++)
    center +
        Offset(math.cos(i * math.pi / 20), math.sin(i * math.pi / 20)) * radius,
];

void main() {
  test('only a closed, meaningful region is submitted', () {
    expect(CircleSelection.from(oval(), const Size(400, 300)), isNotNull);
    expect(CircleSelection.from(oval(radius: 3), const Size(400, 300)), isNull);
    expect(
      CircleSelection.from(oval().take(25).toList(), const Size(400, 300)),
      isNull,
    );
    expect(
      CircleSelection.from([const Offset(double.nan, 1)], const Size(400, 300)),
      isNull,
    );
  });
  test('logical selection maps to image resolution rather than device DPR', () {
    final selected = CircleSelection.from(oval(), const Size(400, 300))!;
    final rect = selected.imageRect(
      const Size(400, 300),
      const Size(1200, 600),
    );
    expect(rect, const Rect.fromLTRB(150, 100, 450, 300));
  });
  testWidgets('actual crop maps both image axes and masks lasso corners', (
    tester,
  ) async {
    await tester.runAsync(() async {
      final recorder = PictureRecorder();
      final canvas = Canvas(recorder);
      canvas.drawColor(const Color(0xff20c020), BlendMode.src);
      // Logical rectangle [180,120,220,180], independently mapped at 2x / 3x.
      canvas.drawRect(
        const Rect.fromLTRB(360, 360, 440, 540),
        Paint()..color = const Color(0xffc02020),
      );
      final picture = recorder.endRecording();
      final original = await picture.toImage(800, 900);
      final selected = CircleSelection.from(
        oval(center: const Offset(200, 150), radius: 80),
        const Size(400, 300),
      )!;
      final png = await CircleCapture.crop(
        original,
        selected,
        const Size(400, 300),
      );
      final codec = await instantiateImageCodec(png);
      final crop = (await codec.getNextFrame()).image;
      expect(crop.width, 320);
      expect(crop.height, 320);
      final rgba = (await crop.toByteData())!.buffer.asUint8List();
      List<int> pixel(int x, int y) =>
          rgba.sublist((y * crop.width + x) * 4, (y * crop.width + x) * 4 + 4);
      expect(pixel(160, 160), [
        192,
        32,
        32,
        255,
      ], reason: 'source centre is the independently placed red marker');
      final white = AppPalette.paperWhite.toARGB32();
      expect(
        pixel(2, 2),
        [(white >> 16) & 255, (white >> 8) & 255, white & 255, 255],
        reason: 'bounding-box corner is outside the lasso, not green source content',
      );
      original.dispose();
      picture.dispose();
      crop.dispose();
      codec.dispose();
    });
  });
}
