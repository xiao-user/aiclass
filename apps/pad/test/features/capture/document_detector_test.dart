import 'dart:io';

import 'package:aiclass_pad/features/capture/data/document_detector.dart';
import 'package:aiclass_pad/features/capture/domain/capture_models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

void main() {
  const detector = DocumentDetector();

  void expectNear(Quad actual, List<Offset> expected, double tolerance) {
    for (var i = 0; i < 4; i++) {
      final error = (actual.corners[i] - expected[i]).distance;
      expect(
        error,
        lessThan(tolerance),
        reason: '第 ${i + 1} 个角：${actual.corners[i]}',
      );
    }
  }

  img.Image paperOnDesk(
    List<Offset> corners, {
    int width = 600,
    int height = 800,
  }) {
    final image = img.Image(width: width, height: height)
      ..clear(img.ColorRgb8(58, 66, 80));
    img.fillPolygon(
      image,
      vertices: [
        for (final c in corners) img.Point(c.dx * width, c.dy * height),
      ],
      color: img.ColorRgb8(238, 236, 230),
    );
    return image;
  }

  test('深色桌面上倾斜的白纸：四个角误差 < 1%', () {
    const corners = [
      Offset(0.18, 0.10),
      Offset(0.83, 0.06),
      Offset(0.88, 0.90),
      Offset(0.12, 0.94),
    ];
    final quad = detector.detect(paperOnDesk(corners));
    expect(quad, isNotNull);
    expectNear(quad!, corners, 0.01);
  });

  test('模拟手机俯拍的试卷（透视、阴影、噪点）：误差 < 3%（capture.md 验收标准）', () {
    final photo = img.decodeJpg(
      File('test/fixtures/photo_page_small.jpg').readAsBytesSync(),
    )!;
    final quad = detector.detect(photo);
    expect(quad, isNotNull);
    // 生成样张时纸张四角的真实位置（按宽高归一化）
    expectNear(quad!, const [
      Offset(0.16, 0.08),
      Offset(0.86, 0.12),
      Offset(0.90, 0.93),
      Offset(0.09, 0.88),
    ], 0.03);
  });

  test('找不到纸：整张图一个颜色，或者纸占满了整张照片', () {
    final flat = img.Image(width: 300, height: 400)
      ..clear(img.ColorRgb8(128, 128, 128));
    expect(detector.detect(flat), isNull);

    final full = paperOnDesk(const [
      Offset(0, 0),
      Offset(1, 0),
      Offset(1, 1),
      Offset(0, 1),
    ]);
    expect(detector.detect(full), isNull);
  });

  test('亮色区域不像一张纸（细长条）时不采用', () {
    final strip = paperOnDesk(const [
      Offset(0.1, 0.45),
      Offset(0.9, 0.45),
      Offset(0.9, 0.5),
      Offset(0.1, 0.5),
    ]);
    expect(detector.detect(strip), isNull);
  });
}
