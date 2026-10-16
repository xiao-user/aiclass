import 'dart:math' as math;
import 'dart:typed_data';

import 'package:aiclass_pad/features/capture/data/fast_warp.dart';
import 'package:aiclass_pad/features/capture/data/page_orientation.dart';
import 'package:flutter_test/flutter_test.dart';

import 'text_page.dart';

/// 矫正后的整页摆正了没有（capture.md「整页方向」）：用画出来的"整页文字"测。
/// 字用黑色的小方块代替，行的排法（行首对齐、行尾参差、段末短行、段首缩进）和真的一样。
void main() {
  const width = textPageWidth;
  const height = textPageHeight;

  /// 把整页顺时针转 [turns] 次 90°（页面歪着放时拍出来、矫正完的样子）。
  (Uint8List, int, int) turned(Uint8List plane, int turns) {
    final out = FastWarp.rotate(plane, width, height, 1, turns);
    return turns.isOdd ? (out, height, width) : (out, width, height);
  }

  PageTurn analyze(Uint8List plane, int turns) {
    final (bytes, w, h) = turned(plane, turns);
    return PageOrientation.analyze(bytes, w, h);
  }

  group('左对齐、右边参差的横排文字', () {
    final page = textPage(PageStyle.ragged);
    for (final rotated in [0, 1, 2, 3]) {
      test('整页被顺时针转了 ${rotated * 90}°：要转 ${(4 - rotated) % 4} 次才是正的', () {
        final turn = analyze(page, rotated);
        expect(turn.turns, (4 - rotated) % 4, reason: '$turn');
        expect(turn.axisSure, isTrue, reason: '$turn');
        expect(turn.directionSure, isTrue, reason: '$turn');
      });
    }
  });

  group('两端对齐的文字：只有段末行和段首缩进可以当线索', () {
    final page = textPage(PageStyle.justified);

    test('正的不会被翻过来', () {
      final turn = analyze(page, 0);
      expect(turn.turns, 0, reason: '$turn');
      expect(turn.axisSure, isTrue);
    });

    test('横着放的认得出是横着，转回来', () {
      expect(analyze(page, 1).turns, 3);
      expect(analyze(page, 3).turns, 1);
    });
  });

  group('居中排的诗：两头对称，认得出行是横的还是竖的，认不出哪头是行首', () {
    final page = textPage(PageStyle.centered);

    test('正的、倒的：不确定方向，不翻', () {
      for (final rotated in [0, 2]) {
        final turn = analyze(page, rotated);
        expect(turn.turns, 0, reason: '转 $rotated 次：$turn');
        expect(turn.axisSure, isTrue);
        expect(turn.directionSure, isFalse, reason: '$turn');
      }
    });

    test('横着放的：知道要转 90° 的某一边，但不确定是哪一边', () {
      for (final rotated in [1, 3]) {
        final turn = analyze(page, rotated);
        expect(turn.turns.isOdd, isTrue, reason: '$turn');
        expect(turn.axisSure, isTrue);
        expect(turn.directionSure, isFalse, reason: '$turn');
      }
    });
  });

  group('判断不了的页面：不动', () {
    test('空白页', () {
      final blank = Uint8List(width * height)
        ..fillRange(0, width * height, 255);
      final turn = PageOrientation.analyze(blank, width, height);
      expect(turn.turns, 0);
      expect(turn.axisSure, isFalse);
      expect(turn.directionSure, isFalse);
    });

    test('只有一两行字', () {
      final plane = Uint8List(width * height)
        ..fillRange(0, width * height, 255);
      final random = math.Random(3);
      drawWords(plane, width, 60, 480, 300, random);
      drawWords(plane, width, 60, 400, 330, random);
      final turn = PageOrientation.analyze(plane, width, height);
      expect(turn.turns, 0);
      expect(turn.axisSure, isFalse);
    });

    test('整页是一幅图（一大块黑）：没有一行行的文字', () {
      final plane = Uint8List(width * height)
        ..fillRange(0, width * height, 255);
      for (var y = 150; y < 600; y++) {
        for (var x = 80; x < 460; x++) {
          plane[y * width + x] = 40;
        }
      }
      final turn = PageOrientation.analyze(plane, width, height);
      expect(turn.turns, 0);
      expect(turn.axisSure, isFalse);
    });

    test('图太小：不判断', () {
      final small = Uint8List(40 * 40)..fillRange(0, 40 * 40, 0);
      final turn = PageOrientation.analyze(small, 40, 40);
      expect(turn.turns, 0);
      expect(turn.axisSure, isFalse);
    });

    test('数据比宽×高短：不判断，不崩', () {
      final turn = PageOrientation.analyze(Uint8List(100), width, height);
      expect(turn.turns, 0);
      expect(turn.axisSure, isFalse);
    });
  });

  test('图更大（长边 1400）和长边 700 的结果一样：阈值按图的大小放大', () {
    // 把 540×760 的页每个像素放大成 2×2
    final page = textPage(PageStyle.ragged);
    final big = Uint8List(width * 2 * height * 2);
    for (var y = 0; y < height * 2; y++) {
      for (var x = 0; x < width * 2; x++) {
        big[y * width * 2 + x] = page[(y ~/ 2) * width + (x ~/ 2)];
      }
    }
    expect(PageOrientation.analyze(big, width * 2, height * 2).turns, 0);
    final upsideDown = FastWarp.rotate(big, width * 2, height * 2, 1, 2);
    expect(PageOrientation.analyze(upsideDown, width * 2, height * 2).turns, 2);
    final sideways = FastWarp.rotate(big, width * 2, height * 2, 1, 1);
    expect(PageOrientation.analyze(sideways, height * 2, width * 2).turns, 3);
  });
}
