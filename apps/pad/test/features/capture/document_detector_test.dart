import 'dart:io';
import 'dart:math' as math;

import 'package:aiclass_pad/features/capture/data/document_detector.dart';
import 'package:aiclass_pad/features/capture/data/fast_warp.dart';
import 'package:aiclass_pad/features/capture/domain/capture_models.dart';
import 'package:aiclass_pad/features/capture/domain/homography.dart';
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
          // 偏差 6% 以内：叠放的纸调暗后，下面那张纸露出来的淡边看不清，上面那张纸的边
          // 又压在纸上（两侧都是纸，不算纸边），框会落到桌沿上，偏 5% 左右
          if (quad != null) {
            expectCorners(
              quad,
              corners,
              tolerance: const [0.06, 0.06, 0.06, 0.06],
              reason: label,
            );
          }
        }
      });
    }
  });

  group('只拍到纸的一部分（用户给的照片）', () {
    test('练习册：纸的下边贴着画面底边，左边是书脊', () {
      final quad = detector.detect(loadPhoto('workbook_bottom_cut'));
      expect(quad, isNotNull);
      // 框住整页。左边可以是书脊，也可以是画面左边缘（多带一窄条左页）；
      // 以前会拿页面中间一行字当下边，只框上半页
      expectCorners(
        quad!,
        const [
          [Offset(0.08, 0.04), Offset(0, 0.02)],
          [Offset(0.85, 0.035)],
          [Offset(1, 0.985)],
          [Offset(0.03, 0.99)],
        ],
        tolerance: const [0.05, 0.05, 0.05, 0.05],
      );
    });

    test('试卷两页摊开，右半边在画面外：框出看得到的部分，或者不框', () {
      final quad = detector.detect(loadPhoto('exam_spread_right_cut'));
      if (quad == null) return;
      expectCorners(
        quad,
        const [
          [Offset(0.005, 0.243)],
          [Offset(1, 0.222)],
          [Offset(1, 0.865)],
          [Offset(0, 0.827)],
        ],
        tolerance: const [0.05, 0.05, 0.05, 0.05],
      );
    });

    test('字帖摊开放在花布上，右边这页的两个角在画面外：框住这页的字，不带左页', () {
      final quad = detector.detect(loadPhoto('copybook_top_right_cut'));
      expect(quad, isNotNull);
      for (final (label, point) in const [
        ('第一首的题目', Offset(0.60, 0.25)),
        ('右上的字', Offset(0.85, 0.40)),
        ('中间的字', Offset(0.55, 0.55)),
        ('左下的字', Offset(0.30, 0.72)),
        ('最后一首', Offset(0.50, 0.90)),
      ]) {
        expect(_inside(quad!, point), isTrue, reason: '$label $point 要在框里');
      }
      expect(
        _inside(quad!, const Offset(0.12, 0.25)),
        isFalse,
        reason: '左页的目录不在框里',
      );
    });
  });

  // 把真机照片裁掉纸的一边、一个角（拿得太近），或者挡住一个角（手指）
  group('纸没拍全、角被挡住：要么框准，要么不框', () {
    for (final MapEntry(key: name, value: corners) in _paperCorners.entries) {
      test('$name 裁掉一边 / 一个角', () {
        final photo = loadPhoto(name);
        final truth = [for (final c in corners) c.first];
        final xs = truth.map((c) => c.dx);
        final ys = truth.map((c) => c.dy);
        final (minX, maxX) = (xs.reduce(math.min), xs.reduce(math.max));
        final (minY, maxY) = (ys.reduce(math.min), ys.reduce(math.max));
        final (pw, ph) = (maxX - minX, maxY - minY);
        final cuts = {
          '下边': (0.0, 0.0, 1.0, maxY - 0.25 * ph),
          '上边': (0.0, minY + 0.25 * ph, 1.0, 1.0),
          '左边': (minX + 0.2 * pw, 0.0, 1.0, 1.0),
          '右边': (0.0, 0.0, maxX - 0.2 * pw, 1.0),
          '右上角': (0.0, minY + 0.12 * ph, maxX - 0.12 * pw, 1.0),
          '左下角': (minX + 0.12 * pw, 0.0, 1.0, maxY - 0.12 * ph),
        };
        for (final MapEntry(key: label, value: (l, t, r, b)) in cuts.entries) {
          final crop = img.copyCrop(
            photo,
            x: (l * photo.width).round(),
            y: (t * photo.height).round(),
            width: ((r - l) * photo.width).round(),
            height: ((b - t) * photo.height).round(),
          );
          final quad = detector.detect(crop);
          // 深色背景上的纸边最清楚：只裁掉一边时要能框出看得到的部分
          final mustFind =
              name == 'dark_background_sideways' && !label.endsWith('角');
          if (mustFind) expect(quad, isNotNull, reason: '裁掉$label');
          if (quad == null) continue;
          // 偏 10% 以内：叠放、斜拍的纸裁掉一边后，框会落在下面那张纸的边上
          final expected = _cutCorners(truth, l, t, r, b);
          expectCorners(
            quad,
            [
              for (final c in expected) [c],
            ],
            tolerance: const [0.1, 0.1, 0.1, 0.1],
            reason: '裁掉$label',
          );
        }
      });
    }

    test('手指挡住一个角：用两条边的延长线交出这个角', () {
      for (final name in [
        'white_desk_stack',
        'white_desk_oblique',
        'dark_background_sideways',
      ]) {
        final photo = loadPhoto(name);
        final corners = _paperCorners[name]!;
        for (var k = 0; k < 4; k++) {
          final image = img.Image.from(photo);
          final c = corners[k].first;
          img.fillCircle(
            image,
            x: (c.dx * image.width).round(),
            y: (c.dy * image.height).round(),
            radius: (0.06 * math.max(image.width, image.height)).round(),
            color: img.ColorRgb8(224, 172, 140),
          );
          final quad = detector.detect(image);
          expect(quad, isNotNull, reason: '$name 挡住第 ${k + 1} 个角');
          expectCorners(
            quad!,
            corners,
            tolerance: const [0.06, 0.06, 0.06, 0.06],
            reason: '$name 挡住第 ${k + 1} 个角',
          );
        }
      }
    });

    // 拍照后（长边 512）和预览里（长边 256）都要试：预览里的小图更难
    const live = DocumentDetector(workingSize: 256);

    test('手从纸边外伸进来，三根手指压住一段纸边：大多数找得到，找到的都准', () {
      // 以前手的颜色把"纸内侧颜色是否一致"拉到 0，16 个里预览只找到 6 个、拍照后 11 个
      for (final (label, finder, atLeast) in [
        ('拍照后', detector, 14),
        ('预览', live, 13),
      ]) {
        var found = 0;
        for (final MapEntry(key: name, value: corners)
            in _paperCorners.entries) {
          final photo = loadPhoto(name);
          for (var k = 0; k < 4; k++) {
            final quad = finder.detect(_handOnSide(photo, corners, k));
            if (quad == null) continue;
            found++;
            expectCorners(
              quad,
              corners,
              tolerance: const [0.06, 0.06, 0.06, 0.06],
              reason: '$label $name 手挡住第 ${k + 1} 条边',
            );
          }
        }
        expect(found, greaterThanOrEqualTo(atLeast), reason: label);
      }
    });

    test('深色桌面上，白色的罐子压住一个角：找得到', () {
      // 用户的照片：合同右下角压着一个罐子，几页订在一起的纸错开、卷边，以前找不到
      final photo = loadPhoto('dark_background_sideways');
      final corners = _paperCorners['dark_background_sideways']!;
      final long = math.max(photo.width, photo.height);
      for (var k = 0; k < 4; k++) {
        final image = img.Image.from(photo);
        final c = corners[k].first;
        final (x, y) = (
          (c.dx * image.width).round(),
          (c.dy * image.height).round(),
        );
        img.fillCircle(
          image,
          x: x,
          y: y,
          radius: (0.085 * long).round(),
          color: img.ColorRgb8(170, 172, 175),
        );
        img.fillCircle(
          image,
          x: x,
          y: y,
          radius: (0.075 * long).round(),
          color: img.ColorRgb8(236, 238, 240),
        );
        for (final (label, finder) in [('拍照后', detector), ('预览', live)]) {
          final quad = finder.detect(image);
          expect(quad, isNotNull, reason: '$label 罐子压住第 ${k + 1} 个角');
          expectCorners(
            quad!,
            corners,
            tolerance: const [0.06, 0.06, 0.06, 0.06],
            reason: '$label 罐子压住第 ${k + 1} 个角',
          );
        }
      }
    });

    test('预览里只拍到半张纸：标出拍到的部分', () {
      final photo = loadPhoto('dark_background_sideways');
      final truth = [
        for (final c in _paperCorners['dark_background_sideways']!) c.first,
      ];
      final bottom = truth.map((c) => c.dy).reduce(math.max);
      final top = truth.map((c) => c.dy).reduce(math.min);
      // 拿得太近：纸的上面四分之一在画面外
      final t = top + 0.25 * (bottom - top);
      final crop = img.copyCrop(
        photo,
        x: 0,
        y: (t * photo.height).round(),
        width: photo.width,
        height: photo.height - (t * photo.height).round(),
      );
      final quad = live.detect(crop);
      expect(quad, isNotNull);
      expectCorners(
        quad!,
        [
          for (final c in _cutCorners(truth, 0, t, 1, 1)) [c],
        ],
        tolerance: const [0.06, 0.06, 0.06, 0.06],
      );
      // 画面外的两个角贴着画面上边
      expect(quad.topLeft.dy, closeTo(0, 0.01));
      expect(quad.topRight.dy, closeTo(0, 0.01));
    });
  });

  // 平板拿得低、纸放得远：纸的对边在照片里明显不平行（用户 2026-10-17 的照片左右两边差 51°，
  // 以前找不到；照片是私人的，没放进 fixtures，这里用合成的纸和拉斜的真机照片）
  group('斜着拍得很厉害：纸的对边在照片里差 40° 以上也要找到', () {
    const live = DocumentDetector(workingSize: 256);

    test('白纸的左右两边差 54°（以前一组对边最多差 40°）', () {
      const corners = [
        Offset(0.42, 0.30),
        Offset(0.60, 0.30),
        Offset(0.80, 0.85),
        Offset(0.20, 0.85),
      ];
      final photo = paperOnDesk(corners, width: 800, height: 600);
      for (final finder in [detector, live]) {
        final quad = finder.detect(photo);
        expect(quad, isNotNull, reason: '长边 ${finder.workingSize}');
        expectNear(quad!, corners, 0.01);
      }
    });

    test('左右两边只差 32°，但两条线到照片左上角的距离差不多：以前被当成"挨得太近"丢掉', () {
      // 以前拿两条线到左上角的距离相减来量间距（这里只差 40 多像素，门槛 72），
      // 现在在画面中心量（260 多像素）
      const corners = [
        Offset(0.1, 0.25),
        Offset(0.3, 0.25),
        Offset(0.6, 0.9),
        Offset(0.1, 0.9),
      ];
      final photo = paperOnDesk(corners, width: 800, height: 600);
      for (final finder in [detector, live]) {
        final quad = finder.detect(photo);
        expect(quad, isNotNull, reason: '长边 ${finder.workingSize}');
        expectNear(quad!, corners, 0.01);
      }
    });

    test('真机照片按透视拉斜（模拟平板拿得更低）：拍照后、预览都找得准', () {
      const pitch18 = [
        Offset(0, 0),
        Offset(1, 0),
        Offset(0.82, 1),
        Offset(0.18, 1),
      ];
      const pitch25 = [
        Offset(0, 0),
        Offset(1, 0),
        Offset(0.75, 1),
        Offset(0.25, 1),
      ];
      const yaw25 = [
        Offset(0, 0),
        Offset(1, 0.25),
        Offset(1, 0.75),
        Offset(0, 1),
      ];
      for (final (name, source, label) in [
        ('white_desk_oblique', pitch18, '左右两边差 59°'),
        ('white_desk_edge', pitch25, '左右两边差 48°'),
        ('dark_background_sideways', yaw25, '上下两边差 50°'),
        // 两条边差 37°（没超过以前的上限）：以前是间距量错了找不到
        ('white_desk_stack', pitch25, '左右两边差 37°'),
      ]) {
        final (photo, corners) = _steeper(
          loadPhoto(name),
          source,
          _paperCorners[name]!,
        );
        for (final finder in [detector, live]) {
          final quad = finder.detect(photo);
          expect(
            quad,
            isNotNull,
            reason: '$name $label 长边 ${finder.workingSize}',
          );
          expectCorners(
            quad!,
            corners,
            reason: '$name $label 长边 ${finder.workingSize}',
          );
        }
      }
    });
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

/// 纸张四角 [q]（左上、右上、右下、左下）裁到 [l,t,r,b] 以后应该框出的四个角：
/// 画面外的角沿着从画面里那个相邻角过来的纸边，取它出画面的地方，换到裁后的坐标。
List<Offset> _cutCorners(
  List<Offset> q,
  double l,
  double t,
  double r,
  double b,
) {
  bool inside(Offset p) =>
      p.dx >= l - 1e-9 &&
      p.dx <= r + 1e-9 &&
      p.dy >= t - 1e-9 &&
      p.dy <= b + 1e-9;
  Offset? exit(Offset from, Offset to) {
    if (!inside(from)) return null;
    var lo = 0.0;
    var hi = 1.0;
    for (var k = 0; k < 50; k++) {
      final m = (lo + hi) / 2;
      if (inside(Offset.lerp(from, to, m)!)) {
        lo = m;
      } else {
        hi = m;
      }
    }
    return Offset.lerp(from, to, lo);
  }

  return [
    for (var i = 0; i < 4; i++)
      () {
        final c = q[i];
        final p = inside(c)
            ? c
            : exit(q[(i + 3) % 4], c) ??
                  exit(q[(i + 1) % 4], c) ??
                  Offset(c.dx.clamp(l, r), c.dy.clamp(t, b));
        return Offset((p.dx - l) / (r - l), (p.dy - t) / (b - t));
      }(),
  ];
}

/// 一只手从纸的第 [k] 条边（上、右、下、左）外面伸进来：掌心在纸外，三根手指跨过纸边
/// 压在纸上，盖住这条边大约四成。[corners] 是纸张四角（左上、右上、右下、左下）。
img.Image _handOnSide(img.Image photo, List<List<Offset>> corners, int k) {
  final image = img.Image.from(photo);
  Offset px(Offset p) => Offset(p.dx * image.width, p.dy * image.height);
  final q = [for (final c in corners) px(c.first)];
  final a = q[k];
  final b = q[(k + 1) % 4];
  final center = q.reduce((s, c) => s + c) / 4;
  final mid = Offset.lerp(a, b, 0.55)!;
  final side = (b - a).distance;
  final along = (b - a) / side;
  var inward = Offset(-along.dy, along.dx);
  if ((center - mid).dx * inward.dx + (center - mid).dy * inward.dy < 0) {
    inward = -inward;
  }
  final long = math.max(image.width, image.height).toDouble();
  final angle = math.atan2(along.dy, along.dx);

  // 椭圆，越靠边越暗一点
  void ellipse(Offset c, double rx, double ry, double turn) {
    final r = math.max(rx, ry).ceil() + 1;
    final (cs, sn) = (math.cos(turn), math.sin(turn));
    for (var y = (c.dy - r).floor(); y <= (c.dy + r).ceil(); y++) {
      for (var x = (c.dx - r).floor(); x <= (c.dx + r).ceil(); x++) {
        if (x < 0 || y < 0 || x >= image.width || y >= image.height) continue;
        final (dx, dy) = (x - c.dx, y - c.dy);
        final u = (dx * cs + dy * sn) / rx;
        final v = (-dx * sn + dy * cs) / ry;
        final d = u * u + v * v;
        if (d > 1) continue;
        final shade = 1 - 0.18 * d;
        image.setPixelRgb(
          x,
          y,
          (226 * shade).round(),
          (178 * shade).round(),
          (148 * shade).round(),
        );
      }
    }
  }

  ellipse(mid - inward * (0.07 * long), 0.13 * side, 0.08 * long, angle);
  for (final s in [-0.08, 0.0, 0.08]) {
    ellipse(
      mid + along * (s * side) + inward * (0.01 * long),
      0.022 * long,
      0.065 * long,
      angle + math.pi / 2,
    );
  }
  return image;
}

/// 换个更斜的角度拍：把照片里的四边形 [source]（归一化，左上、右上、右下、左下）拉成整张图
/// （透视变换，和平板拿得更低、更斜时拍到的一样），纸张四角 [truth] 跟着变换。
(img.Image, List<List<Offset>>) _steeper(
  img.Image photo,
  List<Offset> source,
  List<List<Offset>> truth,
) {
  final w = photo.width;
  final h = photo.height;
  final from = [for (final c in source) Offset(c.dx * w, c.dy * h)];
  final frame = [
    Offset.zero,
    Offset(w.toDouble(), 0),
    Offset(w.toDouble(), h.toDouble()),
    Offset(0, h.toDouble()),
  ];
  final warped = FastWarp.warp(
    photo.getBytes(order: img.ChannelOrder.rgb),
    w,
    h,
    3,
    from,
    w,
    h,
  )!;
  final moved = Homography.fromQuads(from, frame)!;
  return (
    img.Image.fromBytes(
      width: w,
      height: h,
      bytes: warped.buffer,
      numChannels: 3,
    ),
    [
      for (final options in truth)
        [
          for (final c in options)
            () {
              final p = moved.map(Offset(c.dx * w, c.dy * h));
              return Offset(p.dx / w, p.dy / h);
            }(),
        ],
    ],
  );
}

/// [point] 在四边形里面（四个角按顺时针或逆时针排列都行）。
bool _inside(Quad quad, Offset point) {
  final c = quad.corners;
  var sign = 0;
  for (var i = 0; i < 4; i++) {
    final a = c[i];
    final b = c[(i + 1) % 4];
    final cross =
        (b.dx - a.dx) * (point.dy - a.dy) - (b.dy - a.dy) * (point.dx - a.dx);
    final s = cross.sign.toInt();
    if (s == 0) continue;
    if (sign != 0 && s != sign) return false;
    sign = s;
  }
  return true;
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
