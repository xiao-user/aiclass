import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:aiclass_pad/core/error/app_exception.dart';
import 'package:aiclass_pad/features/capture/data/image_pipeline.dart';
import 'package:aiclass_pad/features/capture/domain/capture_models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

/// 设备端处理（capture.md「设备端处理」）：矫正后的宽高比按纸张真实比例。
void main() {
  const pipeline = ImagePipeline();

  test('斜着拍的 A4 竖版：矫正出来还是竖版，宽高比接近 0.707（以前量边长会变成横版）', () async {
    const width = 1600, height = 900;
    // A4 竖版前倾 40°、左右也斜 15°，焦距 1100 像素
    final corners = _photograph(
      210,
      297,
      rx: 40,
      ry: 15,
      rz: 5,
      f: 1100,
      width: width,
      height: height,
    );
    final photo = img.Image(width: width, height: height)
      ..clear(img.ColorRgb8(50, 55, 60));
    img.fillPolygon(
      photo,
      vertices: [for (final c in corners) img.Point(c.dx, c.dy)],
      color: img.ColorRgb8(240, 238, 232),
    );
    final prepared = await pipeline.prepare(img.encodeJpg(photo));
    final n = [for (final c in corners) Offset(c.dx / width, c.dy / height)];
    final quad = Quad(n[0], n[1], n[2], n[3]);
    final processed = await pipeline.process(prepared, quad, enhance: false);
    expect(processed.width / processed.height, closeTo(210 / 297, 0.03));

    final across = math.max(
      (corners[1] - corners[0]).distance,
      (corners[2] - corners[3]).distance,
    );
    final down = math.max(
      (corners[3] - corners[0]).distance,
      (corners[2] - corners[1]).distance,
    );
    // 直接量四条边（以前的算法）差了 30% 以上
    expect(across / down, greaterThan(1.3 * 210 / 297));
  });

  test('读出照片 EXIF 里的等效焦距，换成这张图的像素；转 90° 后不变', () async {
    // 64×48 的灰图，EXIF 里写着等效焦距 24 mm（华为 BZT3 的照片就是这样）
    final photo = File('test/fixtures/exif_focal_24mm.jpg').readAsBytesSync();
    final prepared = await pipeline.prepare(photo);
    expect(prepared.focalLength, closeTo(24 / 43.27 * 1.25 * 64, 0.1));
    final rotated = await pipeline.rotateClockwise(prepared);
    expect(rotated.focalLength, prepared.focalLength);

    final noExif = await pipeline.prepare(
      img.encodeJpg(img.Image(width: 64, height: 48)),
    );
    expect(noExif.focalLength, isNull);
  });

  test('整张图当四边形：矫正后右、下边缘没有黑线，一片糊的图仍判为不清晰', () async {
    // 找不到纸又没有预览里的位置时就是这样：四个角正好在图的边上
    final flat = img.encodeJpg(
      img.Image(width: 400, height: 300)..clear(img.ColorRgb8(120, 120, 120)),
    );
    final prepared = await pipeline.prepare(flat);
    final processed = await pipeline.process(
      prepared,
      Quad.inset(horizontal: 0, vertical: 0),
      enhance: false,
    );
    expect(processed.width, 400);
    expect(processed.height, 300);

    final out = img.decodeJpg(processed.bytes)!;
    expect(
      out.getPixel(out.width - 1, out.height - 1).luminance,
      closeTo(120, 8),
    );
    expect(processed.quality.isBlurry, isTrue);
  });

  group('扫描动画的素材（scanPreview）', () {
    const width = 1600, height = 900;

    /// 斜着拍的 A4 竖版：纸上有几行字。返回照片的 JPEG 和预览里找到的四边形。
    ({Uint8List jpeg, LiveDocument live}) photographed() {
      final corners = _photograph(
        210,
        297,
        rx: 30,
        ry: 10,
        rz: 3,
        f: 1100,
        width: width,
        height: height,
      );
      final photo = img.Image(width: width, height: height)
        ..clear(img.ColorRgb8(50, 55, 60));
      img.fillPolygon(
        photo,
        vertices: [for (final c in corners) img.Point(c.dx, c.dy)],
        color: img.ColorRgb8(215, 212, 205),
      );
      Offset lerp(Offset a, Offset b, double t) => a + (b - a) * t;
      for (var row = 1; row <= 9; row++) {
        final v = 0.08 + 0.09 * row;
        final left = lerp(corners[0], corners[3], v);
        final right = lerp(corners[1], corners[2], v);
        final from = lerp(left, right, 0.15);
        final to = lerp(left, right, 0.85);
        img.drawLine(
          photo,
          x1: from.dx.round(),
          y1: from.dy.round(),
          x2: to.dx.round(),
          y2: to.dy.round(),
          color: img.ColorRgb8(35, 35, 40),
          thickness: 3,
        );
      }
      final n = [for (final c in corners) Offset(c.dx / width, c.dy / height)];
      return (
        jpeg: img.encodeJpg(photo),
        live: LiveDocument(
          Quad(n[0], n[1], n[2], n[3]),
          aspectRatio: width / height,
        ),
      );
    }

    test('纸矫正成端正的竖版、白底黑字；照片是整张照片', () async {
      final shot = photographed();
      final preview = await pipeline.scanPreview(shot.jpeg, shot.live);
      expect(preview, isNotNull);

      final photo = preview!.photo;
      expect(photo.width, width);
      expect(photo.height, height);
      expect(photo.rgba.length, width * height * 4);

      final paper = preview.paper;
      expect(paper.aspectRatio, closeTo(210 / 297, 0.04));
      expect(
        math.max(paper.width, paper.height),
        lessThanOrEqualTo(ImagePipeline.scanPaperMaxSide),
      );
      expect(paper.rgba.length, paper.width * paper.height * 4);

      var white = 0;
      var black = 0;
      for (var i = 0; i < paper.rgba.length; i += 4) {
        // 灰度图：红绿蓝相同，不透明
        expect(paper.rgba[i], paper.rgba[i + 1]);
        expect(paper.rgba[i], paper.rgba[i + 2]);
        expect(paper.rgba[i + 3], 255);
        if (paper.rgba[i] >= 250) white++;
        if (paper.rgba[i] <= 60) black++;
      }
      final pixels = paper.width * paper.height;
      expect(white / pixels, greaterThan(0.85), reason: '纸是白的');
      expect(black / pixels, inInclusiveRange(0.005, 0.15), reason: '字是黑的');
    });

    test('照片和预览的宽高比对不上（取景范围不同）：不出素材', () async {
      final shot = photographed();
      final other = LiveDocument(shot.live.quad, aspectRatio: 9 / 16);
      expect(await pipeline.scanPreview(shot.jpeg, other), isNull);
    });

    test('不是图片：报错', () async {
      final shot = photographed();
      await expectLater(
        pipeline.scanPreview(Uint8List(64), shot.live),
        throwsA(isA<UnknownException>()),
      );
    });
  });

  test('单题上传加文稿滤镜：白底黑字的灰度图', () async {
    final photo = img.Image(width: 600, height: 400)
      ..clear(img.ColorRgb8(232, 230, 222));
    img.drawLine(
      photo,
      x1: 100,
      y1: 200,
      x2: 500,
      y2: 200,
      color: img.ColorRgb8(30, 30, 35),
      thickness: 5,
    );
    final prepared = await pipeline.prepare(img.encodeJpg(photo));
    final processed = await pipeline.process(
      prepared,
      Quad.inset(horizontal: 0.02, vertical: 0.02),
    );
    final result = img.decodeJpg(processed.bytes)!;
    final paper = result.getPixel(30, 30);
    final line = result.getPixel(result.width ~/ 2, result.height ~/ 2);
    expect(paper.r, greaterThanOrEqualTo(245));
    expect(line.r, lessThanOrEqualTo(60));
    // 灰度：三个通道（JPEG 压缩后）几乎一样
    expect((paper.r - paper.b).abs(), lessThanOrEqualTo(3));
    expect((line.r - line.g).abs(), lessThanOrEqualTo(3));
  });
}

/// 把 [w]×[h] 的纸放到相机前转一下（度），按焦距 [f] 拍到 [width]×[height] 的照片上，
/// 返回左上、右上、右下、左下。
List<Offset> _photograph(
  double w,
  double h, {
  required double rx,
  required double ry,
  required double rz,
  required double f,
  required int width,
  required int height,
  double distance = 600,
}) {
  final ax = rx * math.pi / 180;
  final ay = ry * math.pi / 180;
  final az = rz * math.pi / 180;
  Offset project(double x, double y) {
    var px = x;
    final py = y * math.cos(ax);
    var pz = y * math.sin(ax);
    final qx = px * math.cos(ay) + pz * math.sin(ay);
    pz = -px * math.sin(ay) + pz * math.cos(ay);
    px = qx;
    final sx = px * math.cos(az) - py * math.sin(az);
    final sy = px * math.sin(az) + py * math.cos(az);
    final z = pz + distance;
    return Offset(f * sx / z + width / 2, f * sy / z + height / 2);
  }

  return [
    project(-w / 2, -h / 2),
    project(w / 2, -h / 2),
    project(w / 2, h / 2),
    project(-w / 2, h / 2),
  ];
}
