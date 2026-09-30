import 'dart:io';
import 'dart:math' as math;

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

  group('真机照片（华为平板后置摄像头拍的试卷，缩小到长边 1024）', () {
    Quad detectFile(String name) {
      final photo = img.decodeJpg(
        File('test/fixtures/paper/$name.jpg').readAsBytesSync(),
      )!;
      final quad = detector.detect(photo);
      expect(quad, isNotNull, reason: name);
      return quad!;
    }

    /// 每个角与真实位置的偏差按图片宽、高分别算（capture.md「自动找边」）。
    /// [truth] 的每个角可以给几个候选位置：几张纸错开叠放时，框住最上面那张、
    /// 或者框住整叠纸都对。
    void expectCorners(
      Quad quad,
      List<List<Offset>> truth, {
      List<double> tolerance = const [0.03, 0.03, 0.03, 0.03],
    }) {
      for (var i = 0; i < 4; i++) {
        final actual = quad.corners[i];
        final error = truth[i]
            .map(
              (t) =>
                  math.max((actual.dx - t.dx).abs(), (actual.dy - t.dy).abs()),
            )
            .reduce(math.min);
        expect(error, lessThan(tolerance[i]), reason: '第 ${i + 1} 个角：$actual');
      }
    }

    test('白纸放在白桌面上，旁边有电脑、鼠标、线，两张纸错开叠放', () {
      expectCorners(
        detectFile('white_desk_stack'),
        const [
          [Offset(0.382, 0.192)],
          [Offset(0.640, 0.188)],
          // 右下、左下：上面那张纸，或者下面那张露出来的纸
          [Offset(0.643, 0.817), Offset(0.641, 0.854)],
          [Offset(0.346, 0.794), Offset(0.316, 0.827)],
        ],
        // 左下角：上面那张纸的左边很淡，框的左边会贴着下面那张纸，
        // 两张纸的角左右、上下都差 3% 左右，框在两个角之间
        tolerance: const [0.03, 0.03, 0.03, 0.04],
      );
    });

    test('纸放在桌边、下半截悬空，纸的上边贴着电脑', () {
      expectCorners(detectFile('white_desk_edge'), const [
        [Offset(0.388, 0.279)],
        [Offset(0.596, 0.257)],
        [Offset(0.640, 0.712), Offset(0.610, 0.690)],
        [Offset(0.354, 0.736), Offset(0.352, 0.713)],
      ]);
    });

    test('斜着拍，透视很强（纸的左右两边在照片里差 30° 以上）', () {
      expectCorners(detectFile('white_desk_oblique'), const [
        [Offset(0.356, 0.152)],
        [Offset(0.664, 0.134)],
        [Offset(0.719, 0.835)],
        [Offset(0.198, 0.792)],
      ]);
    });

    test('竖着拿平板拍横放的纸，深色背景，纸的一边在阴影里', () {
      expectCorners(detectFile('dark_background_sideways'), const [
        [Offset(0.099, 0.323)],
        [Offset(0.989, 0.300)],
        [Offset(0.955, 0.723)],
        [Offset(0.076, 0.660)],
      ]);
    });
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
