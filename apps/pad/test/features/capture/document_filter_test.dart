import 'dart:math' as math;
import 'dart:typed_data';

import 'package:aiclass_pad/features/capture/data/document_filter.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

/// 文稿滤镜（capture.md「设备端处理」）：白底黑字，去阴影，笔画不丢。
void main() {
  const filter = DocumentFilter();
  const width = 480;
  const height = 320;

  /// 一页"文稿"：灰色的纸，上面横着几行字（深色的条），可以叠阴影、噪点。
  /// 返回红绿蓝字节，和哪些位置是纸、哪些是字。
  ({Uint8List rgb, List<bool> ink}) page({
    int paper = 200,
    int ink = 30,
    double Function(int x, int y) shade = _none,
    int noise = 6,
    int strokeHeight = 4,
    void Function(Uint8List rgb, List<bool> ink)? extra,
  }) {
    final rgb = Uint8List(width * height * 3);
    final isInk = List<bool>.filled(width * height, false);
    final random = math.Random(7);
    for (var y = 0; y < height; y++) {
      for (var x = 0; x < width; x++) {
        // 每 40 像素一行字，字条 [60, 360) 宽
        final row = (y - 30) % 40;
        final onInk =
            y >= 30 &&
            row < strokeHeight &&
            x >= 60 &&
            x < 360 &&
            (x ~/ 6).isEven;
        isInk[y * width + x] = onInk;
        final base = onInk ? ink : paper;
        final value =
            (base * shade(x, y) + random.nextInt(noise * 2 + 1) - noise)
                .round()
                .clamp(0, 255);
        final i = (y * width + x) * 3;
        rgb[i] = value;
        rgb[i + 1] = value;
        rgb[i + 2] = value;
      }
    }
    extra?.call(rgb, isInk);
    return (rgb: rgb, ink: isInk);
  }

  Uint8List run(Uint8List rgb) => filter.grayPlane(rgb, width, height);

  /// 纸（不是字、离字条也有一小段距离）的像素里，有多少比例接近白色。
  /// 保留浅笔画后允许浅灰纸纹：不能把“每个噪点都洗成 250 以上”当作清晰度。
  double whiteShare(
    Uint8List gray,
    List<bool> ink, {
    bool Function(int x, int y)? where,
    int minimum = 232,
  }) {
    var paper = 0;
    var white = 0;
    for (var y = 0; y < height; y++) {
      for (var x = 0; x < width; x++) {
        if (ink[y * width + x] || (where != null && !where(x, y))) continue;
        paper++;
        if (gray[y * width + x] >= minimum) white++;
      }
    }
    return white / paper;
  }

  /// 字的像素里，有多少比例已经是黑的。
  double blackShare(
    Uint8List gray,
    List<bool> ink, {
    bool Function(int x, int y)? where,
  }) {
    var total = 0;
    var black = 0;
    for (var y = 0; y < height; y++) {
      for (var x = 0; x < width; x++) {
        if (!ink[y * width + x] || (where != null && !where(x, y))) continue;
        total++;
        if (gray[y * width + x] <= 40) black++;
      }
    }
    return black / total;
  }

  test('白底黑字：纸接近白色、字黑，浅灰纸纹不影响阅读', () {
    final p = page();
    final gray = run(p.rgb);
    expect(whiteShare(gray, p.ink), greaterThan(0.99));
    expect(blackShare(gray, p.ink), greaterThan(0.95));
  });

  test('亮度从左到右渐变（暗角、灯光不均）：照样白底黑字', () {
    final p = page(shade: (x, y) => 1 - 0.45 * x / width);
    final gray = run(p.rgb);
    expect(whiteShare(gray, p.ink), greaterThan(0.98));
    expect(blackShare(gray, p.ink), greaterThan(0.9));
  });

  test('一半被阴影盖住（手、台灯）：两边都白底黑字，只有阴影边上窄窄一条不全白', () {
    bool away(int x, int y) => (x - 240).abs() > 36; // 离阴影边 3 个格子以外
    final p = page(shade: (x, y) => x < 240 ? 1 : 0.6);
    final gray = run(p.rgb);
    expect(whiteShare(gray, p.ink, where: away), greaterThan(0.98));
    expect(blackShare(gray, p.ink, where: away), greaterThan(0.9));
    // 阴影边上只有一两列像素是灰的，也没有变成黑块：最暗的纸像素还是中灰
    var darkestPaper = 255;
    for (var i = 0; i < gray.length; i++) {
      if (!p.ink[i] && gray[i] < darkestPaper) darkestPaper = gray[i];
    }
    expect(darkestPaper, greaterThan(100));
  });

  test('整页光线很暗：拉成白底黑字', () {
    final p = page(paper: 85, ink: 14, noise: 4);
    final gray = run(p.rgb);
    expect(whiteShare(gray, p.ink), greaterThan(0.98));
    expect(blackShare(gray, p.ink), greaterThan(0.9));
  });

  test('有底色的纸（偏黄）：底色变成白', () {
    final rgb = Uint8List(width * height * 3);
    for (var i = 0; i < width * height; i++) {
      final onInk = (i ~/ width) % 40 < 4 && i % width > 60 && i % width < 360;
      rgb[i * 3] = onInk ? 20 : 235;
      rgb[i * 3 + 1] = onInk ? 25 : 215;
      rgb[i * 3 + 2] = onInk ? 70 : 150;
    }
    final gray = run(rgb);
    var white = 0;
    var paper = 0;
    for (var i = 0; i < width * height; i++) {
      if ((i ~/ width) % 40 < 4 && i % width > 60 && i % width < 360) continue;
      paper++;
      if (gray[i] >= 250) white++;
    }
    expect(white / paper, greaterThan(0.99));
  });

  test('1 像素宽的细笔画（比纸暗约四成）看得出来，没有被洗掉', () {
    final p = page(
      paper: 220,
      noise: 3,
      extra: (rgb, ink) {
        for (var x = 100; x < 400; x++) {
          const y = 250;
          final i = (y * width + x) * 3;
          rgb[i] = rgb[i + 1] = rgb[i + 2] = 135;
        }
      },
    );
    final gray = run(p.rgb);
    var sum = 0;
    for (var x = 120; x < 380; x++) {
      sum += gray[250 * width + x];
    }
    // 笔画一行的平均灰度明显比纸（255）暗，不是白的
    expect(sum / 260, lessThan(170));
    expect(gray[245 * width + 240], greaterThanOrEqualTo(250));
  });

  test('铅笔字（比纸暗约三成、3 像素宽）不丢：是深灰色，不是白的', () {
    final p = page(paper: 215, ink: 150, noise: 4, strokeHeight: 3);
    final gray = run(p.rgb);
    var sum = 0;
    var count = 0;
    for (var i = 0; i < gray.length; i++) {
      if (!p.ink[i]) continue;
      sum += gray[i];
      count++;
    }
    expect(sum / count, lessThan(170));
  });

  test('大块的深色（黑色实心块）仍然是黑的，不会被当成纸的底色洗白', () {
    final p = page(
      extra: (rgb, ink) {
        for (var y = 200; y < 290; y++) {
          for (var x = 100; x < 200; x++) {
            final i = (y * width + x) * 3;
            rgb[i] = rgb[i + 1] = rgb[i + 2] = 22;
            ink[y * width + x] = true;
          }
        }
      },
    );
    final gray = run(p.rgb);
    var maxInside = 0;
    for (var y = 215; y < 275; y++) {
      for (var x = 115; x < 185; x++) {
        maxInside = math.max(maxInside, gray[y * width + x]);
      }
    }
    expect(maxInside, lessThan(60));
    // 块旁边的纸还是白的
    expect(gray[245 * width + 300], greaterThanOrEqualTo(250));
  });

  test('空白的纸：全白', () {
    final p = page(extra: (rgb, ink) => rgb.fillRange(0, rgb.length, 205));
    final gray = run(p.rgb);
    expect(gray.every((v) => v >= 250), isTrue);
  });

  test('空白但有噪点的纸：仍接近白色，允许浅灰纸纹', () {
    final p = page(paper: 205, noise: 8, strokeHeight: 0);
    final gray = run(p.rgb);
    expect(gray.every((v) => v >= 238), isTrue);
    expect(gray.reduce((a, b) => a + b) / gray.length, greaterThan(246));
  });

  group('字很淡的页面（拍糊、分辨率低、铅笔字）', () {
    // 不做淡字处理的算法（黑点保持默认值），用来对照
    const plain = DocumentFilter(clearInk: 5, faintInk: 6);

    Uint8List runPlain(Uint8List rgb) => plain.grayPlane(rgb, width, height);

    /// 字的像素的平均灰度（0 黑～255 白）。
    double inkMean(Uint8List gray, List<bool> ink) {
      var sum = 0;
      var count = 0;
      for (var i = 0; i < gray.length; i++) {
        if (!ink[i]) continue;
        sum += gray[i];
        count++;
      }
      return sum / count;
    }

    test('最暗的字只比纸暗三成：增强为可读的中灰，保留铅笔深浅，纸仍然白', () {
      final p = page(paper: 215, ink: 150, noise: 4);
      final gray = run(p.rgb);
      expect(inkMean(gray, p.ink), lessThan(inkMean(runPlain(p.rgb), p.ink)));
      expect(inkMean(gray, p.ink), inInclusiveRange(80, 160));
      expect(whiteShare(gray, p.ink), greaterThan(0.97));
    });

    test('字更淡（只比纸暗两成）：仍然比黑点固定的算法黑', () {
      final p = page(paper: 215, ink: 172, noise: 3);
      final gray = run(p.rgb);
      expect(inkMean(gray, p.ink), lessThan(inkMean(runPlain(p.rgb), p.ink)));
      expect(inkMean(gray, p.ink), inInclusiveRange(130, 200));
      expect(whiteShare(gray, p.ink), greaterThan(0.97));
    });

    test('字够黑的清晰页面：和黑点固定的算法逐像素一致', () {
      final pages = [
        page(),
        page(paper: 85, ink: 14, noise: 4),
        page(shade: (x, y) => 1 - 0.45 * x / width),
        page(paper: 220, ink: 60, noise: 3, strokeHeight: 3),
      ];
      for (final p in pages) {
        expect(run(p.rgb), orderedEquals(runPlain(p.rgb)));
      }
    });

    test('淡字页的孤立点也可能是小数点：保留对比，不抹淡，不扩散到邻居', () {
      // 页面下方的空白处，每隔 11 像素一个孤立的淡点（比纸暗两成）。
      final specks = [
        for (final y in [292, 304])
          for (var i = 0; i < 40; i++) y * width + 24 + 11 * i,
      ];
      final p = page(
        paper: 215,
        ink: 150,
        noise: 4,
        extra: (rgb, ink) {
          for (final at in specks) {
            rgb[at * 3] = rgb[at * 3 + 1] = rgb[at * 3 + 2] = 172;
          }
        },
      );
      final gray = run(p.rgb);
      for (final at in specks) {
        expect(gray[at], inInclusiveRange(155, 200));
        expect(gray[at] - inkMean(gray, p.ink), greaterThan(35));
        expect(gray[at - 1], greaterThanOrEqualTo(240));
        expect(gray[at + 1], greaterThanOrEqualTo(240));
      }
      expect(inkMean(gray, p.ink), inInclusiveRange(80, 160));
    });

    test('淡的程度连续变化：字越淡，比黑点固定的算法多拉黑得越多', () {
      // 最暗的字比纸暗到 0.45（清晰）、0.6、0.7（很淡）
      final darkening = <double>[];
      for (final ink in [118, 140, 161]) {
        final p = page(paper: 230, ink: ink, noise: 2);
        darkening.add(
          inkMean(runPlain(p.rgb), p.ink) - inkMean(run(p.rgb), p.ink),
        );
      }
      expect(darkening[0], closeTo(0, 3));
      expect(darkening[1], greaterThan(darkening[0]));
      expect(darkening[2], greaterThan(darkening[1]));
    });
  });

  test('中灰笔画保留连续层次，深灰边缘不再被一律压黑', () {
    const values = [80, 110, 140, 170];
    final p = page(
      extra: (rgb, ink) {
        for (var row = 0; row < values.length; row++) {
          final y = 200 + row * 10;
          for (var x = 100; x < 400; x++) {
            final i = (y * width + x) * 3;
            rgb[i] = rgb[i + 1] = rgb[i + 2] = values[row];
          }
        }
      },
    );
    final gray = run(p.rgb);
    final levels = [
      for (var row = 0; row < values.length; row++)
        gray[(200 + row * 10) * width + 240],
    ];
    expect(levels.first, greaterThan(0), reason: '纸面亮度四成的笔画保留灰色边缘');
    for (var i = 1; i < levels.length; i++) {
      expect(levels[i] - levels[i - 1], greaterThan(25));
    }
    expect(levels.last, lessThan(245), reason: '淡灰线没有被洗白');
  });

  test('整页都是淡铅笔字时，1 像素细线不被去噪抹淡，周围纸面仍干净', () {
    final p = page(
      paper: 215,
      ink: 150,
      noise: 3,
      extra: (rgb, ink) {
        for (var x = 100; x < 400; x++) {
          final i = (250 * width + x) * 3;
          rgb[i] = rgb[i + 1] = rgb[i + 2] = 150;
        }
      },
    );
    final gray = run(p.rgb);
    final line = [for (var x = 120; x < 380; x++) gray[250 * width + x]];
    expect(
      line.reduce((a, b) => a + b) / line.length,
      inInclusiveRange(80, 175),
    );
    expect(gray[245 * width + 240], greaterThanOrEqualTo(250));
  });

  test('不到 1% 的稀疏字：横竖斜细线、小数点、负号、分数线与上标保留相同深浅', () {
    final luma = Uint8List(width * height)..fillRange(0, width * height, 220);
    final points = <int>{
      for (var x = 60; x < 100; x++) 60 * width + x, // 负号
      for (var y = 80; y < 120; y++) y * width + 140,
      for (var i = 0; i < 40; i++) (90 + i) * width + 200 + i,
      160 * width + 80, // 小数点
      for (var x = 170; x < 210; x++) 180 * width + x, // 分数线
      for (var x = 282; x < 286; x++) 100 * width + x, // 上标的顶边
      for (var y = 100; y < 105; y++) y * width + 285,
    };
    for (final at in points) {
      luma[at] = 150;
    }
    expect(points.length / luma.length, lessThan(0.01));
    final gray = filter.grayPlaneOfLuma(luma, width, height);
    final level = gray[points.first];
    expect(level, inInclusiveRange(60, 140));
    for (final at in points) {
      expect(gray[at], level, reason: '相同灰度不因是孤立点、斜线或直线而变淡');
    }
    expect(gray[160 * width + 79], 255, reason: '不把小数点模糊扩散到邻居');
    expect(gray[160 * width + 81], 255);
  });

  test('深色正文旁的近白笔画：保留底色归一后至少八成对比，灰阶连续', () {
    final p = page(
      noise: 0,
      extra: (rgb, ink) {
        for (var n = 0; n < 4; n++) {
          final value = 170 + n * 5; // 比纸暗 15%、12.5%、10%、7.5%。
          for (var x = 100; x < 400; x++) {
            final i = ((240 + n * 8) * width + x) * 3;
            rgb[i] = rgb[i + 1] = rgb[i + 2] = value;
          }
        }
      },
    );
    final gray = run(p.rgb);
    final levels = <int>[];
    for (var n = 0; n < 4; n++) {
      final level = gray[(240 + n * 8) * width + 240];
      final normalizedContrast = 255 * (1 - (170 + n * 5) / 200);
      expect(255 - level, greaterThanOrEqualTo(normalizedContrast * 0.8 - 1));
      levels.add(level);
    }
    for (var n = 1; n < levels.length; n++) {
      expect(levels[n] - levels[n - 1], greaterThanOrEqualTo(4));
    }
    expect(gray[290 * width + 240], 255);
  });

  test('很小的图（1 像素宽 / 高、几个像素）也能处理，大小不变', () {
    for (final (w, h) in [(1, 1), (1, 5), (5, 1), (3, 3), (2, 7)]) {
      final rgb = Uint8List(w * h * 3)..fillRange(0, w * h * 3, 128);
      final gray = filter.grayPlane(rgb, w, h);
      expect(gray.length, w * h);
      expect(gray.every((v) => v == 255), isTrue);
    }
  });

  test('lumaPlane + grayPlaneOfLuma 和 grayPlane 逐像素一样（已经有亮度图时不用再算一遍）', () {
    final rgb = page(shade: (x, y) => 0.7 + 0.3 * x / width).rgb;
    final luma = DocumentFilter.lumaPlane(rgb, width, height);
    expect(luma, hasLength(width * height));
    // 亮度是红绿蓝按 BT.601 的加权：灰色的点就是它自己
    final gray = Uint8List.fromList([for (var i = 0; i < 27; i++) 100]);
    expect(DocumentFilter.lumaPlane(gray, 3, 3), everyElement(100));
    expect(
      filter.grayPlaneOfLuma(luma, width, height),
      orderedEquals(run(rgb)),
    );
  });

  test('apply：红绿蓝相同的灰度图，大小不变，能编码成 JPEG', () {
    final p = page();
    final source = img.Image.fromBytes(
      width: width,
      height: height,
      bytes: p.rgb.buffer,
      numChannels: 3,
    );
    final result = filter.apply(source);
    expect(result.width, width);
    expect(result.height, height);
    expect(result.numChannels, 3);
    final pixel = result.getPixel(10, 10);
    expect(pixel.r, pixel.g);
    expect(pixel.g, pixel.b);
    expect(pixel.r, greaterThanOrEqualTo(250));

    final jpeg = img.encodeJpg(result, quality: 85);
    final decoded = img.decodeJpg(jpeg)!;
    expect(decoded.getPixel(10, 10).r, greaterThanOrEqualTo(245));
    // 灰度图压缩后不大（纸全白，字是黑条）
    expect(jpeg.length, lessThan(40 * 1024));
  });

  test('四通道的图（带透明度）也能处理', () {
    final p = page();
    final rgba = Uint8List(width * height * 4);
    for (var i = 0; i < width * height; i++) {
      rgba[i * 4] = p.rgb[i * 3];
      rgba[i * 4 + 1] = p.rgb[i * 3 + 1];
      rgba[i * 4 + 2] = p.rgb[i * 3 + 2];
      rgba[i * 4 + 3] = 255;
    }
    final source = img.Image.fromBytes(
      width: width,
      height: height,
      bytes: rgba.buffer,
      numChannels: 4,
    );
    final result = filter.apply(source);
    expect(result.getPixel(10, 10).r, greaterThanOrEqualTo(250));
  });
}

double _none(int x, int y) => 1;
