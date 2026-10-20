import 'dart:typed_data';

import 'package:aiclass_pad/features/capture/data/fast_warp.dart';
import 'package:aiclass_pad/features/capture/domain/homography.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

/// 快速的透视矫正和 90° 旋转（capture.md「设备端处理」）。
void main() {
  /// 一张渐变的灰度图：每个像素的值是 `0.7x + 0.5y`，是 x、y 的线性函数，
  /// 双线性取样在任何位置都应当还原出这个函数（只差字节取整的误差）。
  Uint8List ramp(int width, int height) {
    final bytes = Uint8List(width * height);
    for (var y = 0; y < height; y++) {
      for (var x = 0; x < width; x++) {
        bytes[y * width + x] = (0.7 * x + 0.5 * y).round();
      }
    }
    return bytes;
  }

  List<Offset> rect(double l, double t, double r, double b) => [
    Offset(l, t),
    Offset(r, t),
    Offset(r, b),
    Offset(l, b),
  ];

  group('warp', () {
    test('四边形就是整张图、输出一样大：原样输出', () {
      final source = ramp(60, 40);
      final out = FastWarp.warp(source, 60, 40, 1, rect(0, 0, 60, 40), 60, 40);
      expect(out, isNotNull);
      expect(out!.length, source.length);
      for (var i = 0; i < source.length; i++) {
        expect(out[i], closeTo(source[i], 1), reason: '第 $i 个像素');
      }
    });

    test('开启缩小抗混叠时，原尺寸和放大仍与中心双线性取样一致', () {
      final source = ramp(60, 40);
      for (final scale in [1, 2]) {
        final expected = FastWarp.warp(
          source,
          60,
          40,
          1,
          rect(0, 0, 60, 40),
          60 * scale,
          40 * scale,
        );
        final actual = FastWarp.warp(
          source,
          60,
          40,
          1,
          rect(0, 0, 60, 40),
          60 * scale,
          40 * scale,
          antialias: true,
        );
        expect(actual, orderedEquals(expected!));
      }
    });

    test('缩小 3 倍、4 倍和 2.5 倍：每个源像素位置的小数点、横竖细线都不会漏采', () {
      const side = 60;
      for (final outSide in [20, 15, 24]) {
        final scale = side / outSide;
        for (var position = 20; position < 40; position++) {
          for (final kind in ['point', 'horizontal', 'vertical']) {
            final source = Uint8List(side * side)
              ..fillRange(0, side * side, 255);
            if (kind == 'point') {
              source[position * side + position] = 0;
            } else {
              for (var axis = 0; axis < side; axis++) {
                source[kind == 'horizontal'
                        ? position * side + axis
                        : axis * side + position] =
                    0;
              }
            }
            final out = FastWarp.warp(
              source,
              side,
              side,
              1,
              rect(0, 0, side.toDouble(), side.toDouble()),
              outSide,
              outSide,
              antialias: true,
            )!;
            var ink = 0;
            for (final value in out) {
              ink += 255 - value;
            }
            final expected = kind == 'point'
                ? 255 / (scale * scale)
                : 255 * side / (scale * scale);
            expect(
              ink,
              closeTo(expected, expected * 0.2 + 2),
              reason: '$kind，源位置 $position，缩小 $scale 倍',
            );
          }
        }
      }
    });

    test('面积缩小同时转 90°、180°、270°：像素与已知色块平均值一致', () {
      const width = 60, height = 40;
      final source = Uint8List(width * height * 3);
      for (var y = 0; y < height; y++) {
        for (var x = 0; x < width; x++) {
          final at = (y * width + x) * 3;
          source[at] = x * 4;
          source[at + 1] = y * 6;
          source[at + 2] = (x + y).isEven ? 0 : 240;
        }
      }
      final corners = rect(0, 0, width.toDouble(), height.toDouble());
      for (var turn = 0; turn < 4; turn++) {
        final outWidth = turn.isOdd ? 20 : 30;
        final outHeight = turn.isOdd ? 30 : 20;
        final out = FastWarp.warp(
          source,
          width,
          height,
          3,
          [for (var j = 0; j < 4; j++) corners[(j - turn + 4) % 4]],
          outWidth,
          outHeight,
          antialias: true,
        )!;
        for (var y = 0; y < outHeight; y++) {
          for (var x = 0; x < outWidth; x++) {
            final (sx, sy) = switch (turn) {
              1 => (y, 19 - x),
              2 => (29 - x, 19 - y),
              3 => (29 - y, x),
              _ => (x, y),
            };
            final at = (y * outWidth + x) * 3;
            expect(out.sublist(at, at + 3), [
              sx * 8 + 2,
              sy * 12 + 3,
              120,
            ], reason: '方向 $turn，像素 ($x,$y)');
          }
        }
      }
    });

    test('面积缩小裁到图外：边缘延伸且均匀纸面不变暗', () {
      final source = Uint8List(40 * 30 * 3)..fillRange(0, 40 * 30 * 3, 210);
      for (final quad in [
        rect(-20, -15, 60, 45),
        rect(-80, -60, -40, -30),
        rect(60, 50, 100, 80),
      ]) {
        final out = FastWarp.warp(
          source,
          40,
          30,
          3,
          quad,
          10,
          8,
          antialias: true,
        )!;
        expect(out, everyElement(210));
      }
    });

    test('透视缩小：不同位置的一像素点都有亮度贡献，RGB 通道不会串色', () {
      const side = 120;
      const quad = [
        Offset(10, 10),
        Offset(110, 18),
        Offset(100, 110),
        Offset(20, 100),
      ];
      for (var y = 40; y <= 75; y += 5) {
        for (var x = 40; x <= 75; x += 5) {
          final source = Uint8List(side * side * 3)
            ..fillRange(0, side * side * 3, 255);
          final offset = (y * side + x) * 3;
          source[offset] = 0;
          source[offset + 1] = 128;
          final out = FastWarp.warp(
            source,
            side,
            side,
            3,
            quad,
            30,
            30,
            antialias: true,
          )!;
          var redInk = 0, greenInk = 0;
          for (var i = 0; i < out.length; i += 3) {
            redInk += 255 - out[i];
            greenInk += 255 - out[i + 1];
            expect(out[i + 2], 255);
          }
          expect(redInk, greaterThan(8), reason: '源位置 ($x,$y)');
          expect(greenInk / redInk, closeTo(0.5, 0.15));
        }
      }
    });

    test('取图里的一块、拉成别的大小：每个像素取到对应位置的值', () {
      const width = 200, height = 150;
      final source = ramp(width, height);
      // 取 (40,30)～(140,110) 这一块，拉成 50×40
      final out = FastWarp.warp(
        source,
        width,
        height,
        1,
        rect(40, 30, 140, 110),
        50,
        40,
      )!;
      expect(out.length, 50 * 40);
      for (final (x, y) in [(0, 0), (49, 0), (0, 39), (49, 39), (25, 20)]) {
        // 输出像素中心 (x+0.5, y+0.5) 映射到原图的位置，再减去半个像素是像素下标
        final sx = 40 + (x + 0.5) * 100 / 50 - 0.5;
        final sy = 30 + (y + 0.5) * 80 / 40 - 0.5;
        expect(
          out[y * 50 + x],
          closeTo(0.7 * sx + 0.5 * sy, 1.5),
          reason: '输出 ($x,$y)',
        );
      }
    });

    test('歪着的四边形：四个角取到四个角上的颜色，中间是它们之间的透视', () {
      // 四个 6×6 的色块；四边形的四个角在色块中心，是一个歪斜的梯形
      const width = 120, height = 90;
      final source = Uint8List(width * height * 3);
      void block(int cx, int cy, List<int> rgb) {
        for (var y = cy - 3; y < cy + 3; y++) {
          for (var x = cx - 3; x < cx + 3; x++) {
            final o = (y * width + x) * 3;
            source[o] = rgb[0];
            source[o + 1] = rgb[1];
            source[o + 2] = rgb[2];
          }
        }
      }

      const red = [220, 30, 30];
      const green = [30, 200, 40];
      const blue = [30, 40, 220];
      const yellow = [230, 220, 30];
      block(30, 20, red);
      block(95, 12, green);
      block(108, 75, blue);
      block(14, 70, yellow);
      final quad = [
        const Offset(30, 20),
        const Offset(95, 12),
        const Offset(108, 75),
        const Offset(14, 70),
      ];
      final out = FastWarp.warp(source, width, height, 3, quad, 80, 60)!;
      expect(out.length, 80 * 60 * 3);
      List<int> at(int x, int y) {
        final o = (y * 80 + x) * 3;
        return [out[o], out[o + 1], out[o + 2]];
      }

      void expectColor(List<int> actual, List<int> expected, String where) {
        for (var c = 0; c < 3; c++) {
          expect(actual[c], closeTo(expected[c], 25), reason: where);
        }
      }

      // 输出的四个角像素的中心离四边形的角半个像素：颜色基本还是色块的颜色
      expectColor(at(0, 0), red, '左上');
      expectColor(at(79, 0), green, '右上');
      expectColor(at(79, 59), blue, '右下');
      expectColor(at(0, 59), yellow, '左下');
    });

    test('四边形伸到图外：图外按最近的边缘取，不崩', () {
      final source = ramp(40, 30);
      final out = FastWarp.warp(
        source,
        40,
        30,
        1,
        rect(-20, -15, 60, 45),
        32,
        24,
      );
      expect(out, isNotNull);
      expect(out!.length, 32 * 24);
      expect(out.first, source.first, reason: '左上贴着原图左上角');
      expect(out.last, source.last, reason: '右下贴着原图右下角');
    });

    test('四边形塌了、自己交叉、凹进去：算不出变换，返回 null，不崩', () {
      final source = ramp(40, 30);
      const bad = {
        '后三个角在一条线上': [
          Offset(0, 0),
          Offset(40, 0),
          Offset(40, 20),
          Offset(40, 40),
        ],
        '前三个角在一条线上': [
          Offset(0, 0),
          Offset(20, 0),
          Offset(40, 0),
          Offset(10, 10),
        ],
        '自己和自己交叉（蝴蝶结）': [
          Offset(0, 0),
          Offset(40, 30),
          Offset(40, 0),
          Offset(0, 30),
        ],
        '凹的': [Offset(0, 0), Offset(40, 0), Offset(10, 10), Offset(0, 30)],
      };
      for (final MapEntry(:key, :value) in bad.entries) {
        expect(
          FastWarp.warp(source, 40, 30, 1, value, 32, 24),
          isNull,
          reason: key,
        );
      }
    });

    test('歪得厉害的透视：还原出平放时的样子（比对已知的平面图案，不是比对另一个实现）', () {
      // 平放时的图案：值随位置线性变化 255·(0.6u + 0.4v)，(u,v) 是纸上的位置（0～1）。
      // 拍下来的照片就是把这个图案按下面这个梯形（上窄下宽，近大远小）投影出来
      const width = 240, height = 180;
      const quad = [
        Offset(70, 20),
        Offset(170, 26),
        Offset(228, 160),
        Offset(14, 150),
      ];
      final toPaper = Homography.fromQuads(quad, [
        Offset.zero,
        const Offset(1, 0),
        const Offset(1, 1),
        const Offset(0, 1),
      ])!;
      final photo = Uint8List(width * height);
      for (var y = 0; y < height; y++) {
        for (var x = 0; x < width; x++) {
          final paper = toPaper.map(Offset(x + 0.5, y + 0.5));
          final value = 255 * (0.6 * paper.dx + 0.4 * paper.dy);
          photo[y * width + x] = value.clamp(0, 255).round();
        }
      }
      const outWidth = 100, outHeight = 80;
      final out = FastWarp.warp(
        photo,
        width,
        height,
        1,
        quad,
        outWidth,
        outHeight,
      )!;
      var worst = 0.0;
      for (var y = 0; y < outHeight; y++) {
        for (var x = 0; x < outWidth; x++) {
          final expected =
              255 * (0.6 * (x + 0.5) / outWidth + 0.4 * (y + 0.5) / outHeight);
          worst = worst > (out[y * outWidth + x] - expected).abs()
              ? worst
              : (out[y * outWidth + x] - expected).abs();
        }
      }
      expect(worst, lessThan(3));
    });
  });

  group('rotate', () {
    // 3 宽 2 高，每个像素两个通道（值：行号×10 + 列号，通道 1 是通道 0 + 100）：
    //   00 01 02
    //   10 11 12
    final source = Uint8List.fromList([
      for (var y = 0; y < 2; y++)
        for (var x = 0; x < 3; x++) ...[y * 10 + x, y * 10 + x + 100],
    ]);

    List<int> firstChannel(Uint8List bytes) => [
      for (var i = 0; i < bytes.length; i += 2) bytes[i],
    ];

    test('0 次：原样', () {
      expect(FastWarp.rotate(source, 3, 2, 2, 0), source);
      expect(FastWarp.rotate(source, 3, 2, 2, 4), source);
    });

    test('顺时针 90°：宽高互换，左边一列变成上边一行（从下往上读）', () {
      final out = FastWarp.rotate(source, 3, 2, 2, 1);
      // 2 宽 3 高：
      //   10 00
      //   11 01
      //   12 02
      expect(firstChannel(out), [10, 0, 11, 1, 12, 2]);
      for (var i = 0; i < out.length; i += 2) {
        expect(out[i + 1], out[i] + 100, reason: '两个通道没拆开');
      }
    });

    test('180°', () {
      final out = FastWarp.rotate(source, 3, 2, 2, 2);
      expect(firstChannel(out), [12, 11, 10, 2, 1, 0]);
    });

    test('顺时针 270°（逆时针 90°）', () {
      final out = FastWarp.rotate(source, 3, 2, 2, 3);
      // 2 宽 3 高：
      //   02 12
      //   01 11
      //   00 10
      expect(firstChannel(out), [2, 12, 1, 11, 0, 10]);
    });

    test('和 package:image 顺时针旋转的结果一样', () {
      final image = img.Image(width: 7, height: 5);
      for (final p in image) {
        p
          ..r = p.x * 30
          ..g = p.y * 40
          ..b = (p.x + p.y) * 10;
      }
      final bytes = Uint8List(7 * 5 * 3);
      for (final p in image) {
        final o = (p.y * 7 + p.x) * 3;
        bytes[o] = p.r.toInt();
        bytes[o + 1] = p.g.toInt();
        bytes[o + 2] = p.b.toInt();
      }
      for (final turns in [1, 2, 3]) {
        final reference = img.copyRotate(image, angle: turns * 90);
        final out = FastWarp.rotate(bytes, 7, 5, 3, turns);
        expect(out.length, bytes.length);
        for (final p in reference) {
          final o = (p.y * reference.width + p.x) * 3;
          expect(
            [out[o], out[o + 1], out[o + 2]],
            [p.r.toInt(), p.g.toInt(), p.b.toInt()],
            reason: '转 $turns 次，($p.x,$p.y)',
          );
        }
      }
    });
  });
}
