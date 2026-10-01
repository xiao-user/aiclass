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

  img.Image loadPhoto(String name) =>
      img.decodeJpg(File('test/fixtures/paper/$name.jpg').readAsBytesSync())!;

  /// 每个角与真实位置的偏差按图片宽、高分别算（capture.md「自动找边」）。
  /// [truth] 的每个角可以给几个候选位置：几张纸错开叠放时，框住最上面那张、
  /// 或者框住整叠纸都对。
  void expectCorners(
    Quad quad,
    List<List<Offset>> truth, {
    List<double> tolerance = const [0.03, 0.03, 0.03, 0.03],
    String reason = '',
  }) {
    for (var i = 0; i < 4; i++) {
      final actual = quad.corners[i];
      final error = truth[i]
          .map(
            (t) => math.max((actual.dx - t.dx).abs(), (actual.dy - t.dy).abs()),
          )
          .reduce(math.min);
      expect(
        error,
        lessThan(tolerance[i]),
        reason: '$reason 第 ${i + 1} 个角：$actual',
      );
    }
  }

  group('真机照片（华为平板后置摄像头拍的试卷，缩小到长边 1024）', () {
    Quad detectFile(String name) {
      final quad = detector.detect(loadPhoto(name));
      expect(quad, isNotNull, reason: name);
      return quad!;
    }

    test('白纸放在白桌面上，旁边有电脑、鼠标、线，两张纸错开叠放', () {
      expectCorners(
        detectFile('white_desk_stack'),
        _paperCorners['white_desk_stack']!,
        // 左下角：上面那张纸的左边很淡，框的左边会贴着下面那张纸，
        // 两张纸的角左右、上下都差 3% 左右，框在两个角之间
        tolerance: const [0.03, 0.03, 0.03, 0.04],
      );
    });

    test('纸放在桌边、下半截悬空，纸的上边贴着电脑', () {
      expectCorners(
        detectFile('white_desk_edge'),
        _paperCorners['white_desk_edge']!,
      );
    });

    test('斜着拍，透视很强（纸的左右两边在照片里差 30° 以上）', () {
      expectCorners(
        detectFile('white_desk_oblique'),
        _paperCorners['white_desk_oblique']!,
      );
    });

    test('竖着拿平板拍横放的纸，深色背景，纸的一边在阴影里', () {
      expectCorners(
        detectFile('dark_background_sideways'),
        _paperCorners['dark_background_sideways']!,
      );
    });
  });

  // 同样几张照片调暗、加噪点、弄糊（模拟晚上台灯下、手抖）。以前找边失败时改找"最亮的
  // 一块"，白纸白桌时会把整张桌面框进去
  group('拍得不理想（光线暗、有噪点、有点糊）：要么框准，要么不框', () {
    for (final MapEntry(key: name, value: corners) in _paperCorners.entries) {
      test(name, () {
        final photo = loadPhoto(name);
        final rng = math.Random(7);
        double gauss() {
          final u = 1 - rng.nextDouble();
          return math.sqrt(-2 * math.log(u)) *
              math.cos(2 * math.pi * rng.nextDouble());
        }

        img.Image tone(double gain, double noise) {
          final out = img.Image.from(photo);
          for (final p in out) {
            p
              ..r = (p.r * gain + gauss() * noise).clamp(0, 255)
              ..g = (p.g * gain + gauss() * noise).clamp(0, 255)
              ..b = (p.b * gain + gauss() * noise).clamp(0, 255);
          }
          return out;
        }

        // 后面的 bool：这种程度必须找到；噪点很多时找不到可以接受，但不能框错
        final cases = {
          '亮度只有一半': (tone(0.5, 0), true),
          '亮度只有三成': (tone(0.3, 0), true),
          '轻微噪点': (tone(1, 3), true),
          '有点糊': (img.gaussianBlur(img.Image.from(photo), radius: 3), true),
          '噪点多': (tone(1, 6), false),
          '又暗又有噪点': (tone(0.5, 3), false),
        };
        for (final MapEntry(key: label, value: (image, mustFind))
            in cases.entries) {
          final quad = detector.detect(image);
          if (mustFind) expect(quad, isNotNull, reason: label);
          if (quad != null) {
            expectCorners(
              quad,
              corners,
              tolerance: const [0.05, 0.05, 0.05, 0.05],
              reason: label,
            );
          }
        }
      });
    }
  });

  test('照片里没有纸：不框', () {
    img.Image crop(String name, double l, double t, double r, double b) {
      final p = loadPhoto(name);
      return img.copyCrop(
        p,
        x: (l * p.width).round(),
        y: (t * p.height).round(),
        width: ((r - l) * p.width).round(),
        height: ((b - t) * p.height).round(),
      );
    }

    for (final (label, image) in [
      ('电脑键盘和触控板', crop('white_desk_stack', 0.67, 0, 1, 1)),
      ('白桌面、桌缝、玻璃杯', crop('white_desk_stack', 0, 0, 0.31, 1)),
      ('桌沿和地面', crop('white_desk_stack', 0, 0.6, 1, 1)),
      ('电脑和纸巾盒', crop('white_desk_oblique', 0.72, 0, 1, 1)),
      ('箱子', crop('dark_background_sideways', 0, 0, 1, 0.3)),
      ('纸面的一部分占满画面', crop('dark_background_sideways', 0.2, 0.4, 0.8, 0.6)),
      // 电脑掌托是个 4:1 的长条；电脑和风扇之间的白桌面四边都有直线，很像一张纸
      ('电脑掌托、电脑和风扇之间的白桌面', crop('white_desk_edge', 0.2, 0, 1, 0.35)),
      ('鼠标、杯子、桌缝', crop('white_desk_stack', 0, 0, 0.5, 0.5)),
    ]) {
      expect(detector.detect(image), isNull, reason: label);
    }
  });

  test('细长条（不像一张纸）不框', () {
    final strip = paperOnDesk(const [
      Offset(0.1, 0.45),
      Offset(0.9, 0.45),
      Offset(0.9, 0.5),
      Offset(0.1, 0.5),
    ]);
    expect(detector.detect(strip), isNull);
  });
}

/// 真机照片里纸张四角的真实位置（按宽高归一化）。叠放时给两个位置：
/// 上面那张纸，或者下面那张露出来的纸。
const _paperCorners = {
  'white_desk_stack': [
    [Offset(0.382, 0.192)],
    [Offset(0.640, 0.188)],
    [Offset(0.643, 0.817), Offset(0.641, 0.854)],
    [Offset(0.346, 0.794), Offset(0.316, 0.827)],
  ],
  'white_desk_edge': [
    [Offset(0.388, 0.279)],
    [Offset(0.596, 0.257)],
    [Offset(0.640, 0.712), Offset(0.610, 0.690)],
    [Offset(0.354, 0.736), Offset(0.352, 0.713)],
  ],
  'white_desk_oblique': [
    [Offset(0.356, 0.152)],
    [Offset(0.664, 0.134)],
    [Offset(0.719, 0.835)],
    [Offset(0.198, 0.792)],
  ],
  'dark_background_sideways': [
    [Offset(0.099, 0.323)],
    [Offset(0.989, 0.300)],
    [Offset(0.955, 0.723)],
    [Offset(0.076, 0.660)],
  ],
};
