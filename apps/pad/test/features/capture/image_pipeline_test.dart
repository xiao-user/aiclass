import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:aiclass_pad/core/error/app_exception.dart';
import 'package:aiclass_pad/features/capture/data/fast_warp.dart';
import 'package:aiclass_pad/features/capture/data/frame_sampler.dart';
import 'package:aiclass_pad/features/capture/data/image_pipeline.dart';
import 'package:aiclass_pad/features/capture/domain/capture_models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

import 'camera_frames.dart';
import 'text_page.dart';

/// 设备端处理（capture.md「设备端处理」）：矫正后的宽高比按纸张真实比例。
void main() {
  const pipeline = ImagePipeline();

  Future<PreparedImage> prepare(
    Uint8List bytes, {
    bool detectDocument = false,
  }) async {
    final prepared = await pipeline.prepare(
      bytes,
      detectDocument: detectDocument,
    );
    addTearDown(prepared.source.dispose);
    return prepared;
  }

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
    final prepared = await prepare(img.encodeJpg(photo));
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
    final prepared = await prepare(photo);
    expect(prepared.focalLength, closeTo(24 / 43.27 * 1.25 * 64, 0.1));
    final rotated = await pipeline.rotateClockwise(prepared);
    expect(rotated.focalLength, prepared.focalLength);

    final noExif = await prepare(
      img.encodeJpg(img.Image(width: 64, height: 48)),
    );
    expect(noExif.focalLength, isNull);
  });

  test('整张图当四边形：矫正后右、下边缘没有黑线，一片糊的图仍判为不清晰', () async {
    // 找不到纸又没有预览里的位置时就是这样：四个角正好在图的边上
    final flat = img.encodeJpg(
      img.Image(width: 400, height: 300)..clear(img.ColorRgb8(120, 120, 120)),
    );
    final prepared = await prepare(flat);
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

    /// 斜着拍的 A4 竖版（前倾 [rx]°、左右 [ry]°、转 [rz]°，焦距 [f] 像素）：纸上有几行字。
    /// 返回照片（JPEG 和解码后的图）和预览里找到的四边形。
    ({Uint8List jpeg, img.Image photo, LiveDocument live}) photographed({
      double rx = 30,
      double ry = 10,
      double rz = 3,
      double f = 1100,
    }) {
      final corners = _photograph(
        210,
        297,
        rx: rx,
        ry: ry,
        rz: rz,
        f: f,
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
        photo: photo,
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

    test('启用照片找边回退：没有预览纸角和预览比例不同都能生成扫描素材', () async {
      final shot = photographed();
      for (final live in [
        null,
        LiveDocument(Quad.inset(), aspectRatio: 9 / 16),
      ]) {
        final preview = await pipeline.scanPreview(
          shot.jpeg,
          live,
          detectFallback: true,
        );
        expect(preview, isNotNull);
        expect(
          preview!.quad.farthestFrom(shot.live.quad),
          lessThan(0.04),
          reason: '必须使用实际照片重新找到的纸角，不套用不匹配的预览坐标',
        );
        expect(preview.paper.aspectRatio, closeTo(210 / 297, 0.05));
      }
    });

    test('预览没标出纸、照片上只拍到半张纸（下边在画面外）：动画矫正这半张纸，和进拍题讲题页的一样', () async {
      const corners = [
        Offset(0.30, 0.25),
        Offset(0.72, 0.27),
        Offset(0.78, 1),
        Offset(0.24, 1),
      ];
      final photo = img.Image(width: 800, height: 600)
        ..clear(img.ColorRgb8(50, 55, 60));
      img.fillPolygon(
        photo,
        vertices: [for (final c in corners) img.Point(c.dx * 800, c.dy * 600)],
        color: img.ColorRgb8(215, 212, 205),
      );
      final jpeg = img.encodeJpg(photo);
      final preview = await pipeline.scanPreview(
        jpeg,
        null,
        detectFallback: true,
      );
      // 以前这里只找四个角都拍到的纸，找不到就把整张照片矫正、加滤镜
      expect(preview!.quad, isNot(Quad.inset(horizontal: 0, vertical: 0)));
      expect(
        preview.quad.farthestFrom(
          Quad(corners[0], corners[1], corners[2], corners[3]),
        ),
        lessThan(0.03),
      );
      final prepared = await prepare(jpeg, detectDocument: true);
      expect(
        preview.quad.farthestFrom(prepared.document!),
        lessThan(0.01),
        reason: '和真正矫正时在照片上找到的是同一张纸',
      );
    });

    test('从取景帧算：用设备的焦距，只朝一个方向斜着拍（四个角反算不出焦距）时比例也对', () async {
      // 焦距 1000 像素的相机前倾 50° 拍 A4；1600 宽的画面按常见焦距算是 1202 像素
      final shot = photographed(rx: 50, ry: 0, rz: 0, f: 1000);
      final frame = bgraFrame(shot.photo);
      final known = await pipeline.scanPreviewFromFrame(
        frame,
        shot.live.quad,
        quarterTurns: 0,
        focalRatio: 1000 / width,
      );
      expect(known!.paper.aspectRatio, closeTo(210 / 297, 0.02 * 210 / 297));
      // 不知道焦距只能按常见值算：差 20% 左右，纸被拉长
      final unknown = await pipeline.scanPreviewFromFrame(
        frame,
        shot.live.quad,
        quarterTurns: 0,
      );
      expect(unknown!.paper.aspectRatio, lessThan(0.9 * 210 / 297));
    });

    test('照片也找不到完整纸张：扫描整张照片，不伪造纸角', () async {
      final photo = img.Image(width: 600, height: 400)
        ..clear(img.ColorRgb8(180, 180, 180));
      final preview = await pipeline.scanPreview(
        img.encodeJpg(photo),
        null,
        detectFallback: true,
      );
      expect(preview!.quad, Quad.inset(horizontal: 0, vertical: 0));
      expect(preview.paper.aspectRatio, closeTo(600 / 400, 0.02));
    });

    test('不是图片：报错', () async {
      final shot = photographed();
      await expectLater(
        pipeline.scanPreview(Uint8List(64), shot.live),
        throwsA(isA<UnknownException>()),
      );
    });
  });

  group('整页转正（capture.md「整页方向」）', () {
    const photoWidth = 1000, photoHeight = 800;
    final upright = textPage(PageStyle.ragged);

    /// 一页文字放在桌面上拍下来，页面顺时针转了 [turned] 个 90° 放着（字横着、倒着）。
    /// 返回照片（JPEG 和解码后的图）和纸在照片里的四个角（归一化）。
    ({Uint8List jpeg, img.Image photo, Quad quad}) desk(int turned) {
      final rotated = FastWarp.rotate(
        upright,
        textPageWidth,
        textPageHeight,
        1,
        turned,
      );
      final w = turned.isOdd ? textPageHeight : textPageWidth;
      final h = turned.isOdd ? textPageWidth : textPageHeight;
      final left = (photoWidth - w) ~/ 2;
      final top = (photoHeight - h) ~/ 2;
      final photo = img.Image(width: photoWidth, height: photoHeight)
        ..clear(img.ColorRgb8(50, 55, 60));
      for (var y = 0; y < h; y++) {
        for (var x = 0; x < w; x++) {
          final v = rotated[y * w + x];
          photo.setPixelRgb(left + x, top + y, v, v, v);
        }
      }
      return (
        jpeg: img.encodeJpg(photo, quality: 95),
        photo: photo,
        quad: Quad(
          Offset(left / photoWidth, top / photoHeight),
          Offset((left + w) / photoWidth, top / photoHeight),
          Offset((left + w) / photoWidth, (top + h) / photoHeight),
          Offset(left / photoWidth, (top + h) / photoHeight),
        ),
      );
    }

    /// 纸（灰度，每像素一个字节）和端正的那一页差多少（平均每个像素）。
    double difference(Uint8List plane, int width, int height) {
      expect(width, textPageWidth);
      expect(height, textPageHeight);
      var total = 0;
      for (var i = 0; i < plane.length; i++) {
        total += (plane[i] - upright[i]).abs();
      }
      return total / plane.length;
    }

    for (final turned in [0, 1, 2, 3]) {
      final needed = (4 - turned) % 4;

      test('整页矫正（orient）：页面被转了 ${turned * 90}°，输出已经是端正的一页', () async {
        final shot = desk(turned);
        final prepared = await prepare(shot.jpeg);
        final processed = await pipeline.process(
          prepared,
          shot.quad,
          enhance: false,
          orient: true,
        );
        expect(processed.turns, needed);
        final out = img.decodeJpg(processed.bytes)!;
        final plane = Uint8List(out.width * out.height);
        var i = 0;
        for (final p in out) {
          plane[i++] = p.r.toInt();
        }
        expect(difference(plane, out.width, out.height), lessThan(12));
      });

      test('动画素材从取景帧算：页面被转了 ${turned * 90}°，纸已经转正、方向和矫正一致', () async {
        final shot = desk(turned);
        final preview = await pipeline.scanPreviewFromFrame(
          bgraFrame(shot.photo),
          shot.quad,
          quarterTurns: 0,
        );
        expect(preview, isNotNull);
        expect(preview!.turns, needed);
        expect(preview.photo.width, photoWidth);
        expect(preview.photo.height, photoHeight);
        final paper = preview.paper;
        final plane = Uint8List.fromList([
          for (var i = 0; i < paper.rgba.length; i += 4) paper.rgba[i],
        ]);
        expect(difference(plane, paper.width, paper.height), lessThan(25));
      });
    }

    test('不要转正（单题、手写）：横着的页面照原样出', () async {
      final shot = desk(1);
      final prepared = await prepare(shot.jpeg);
      final processed = await pipeline.process(
        prepared,
        shot.quad,
        enhance: false,
      );
      expect(processed.turns, 0);
      expect(processed.width, textPageHeight);
      expect(processed.height, textPageWidth);
    });

    test('已经判断好了转几次（相机页的动画判断过）：按给的转，不再自己判断', () async {
      final shot = desk(1);
      final prepared = await prepare(shot.jpeg);
      final forced = await pipeline.process(
        prepared,
        shot.quad,
        enhance: false,
        orient: true,
        turns: 3,
      );
      final judged = await pipeline.process(
        prepared,
        shot.quad,
        enhance: false,
        orient: true,
      );
      expect(forced.turns, 3);
      expect(forced.bytes, orderedEquals(judged.bytes));

      final unturned = await pipeline.process(
        prepared,
        shot.quad,
        enhance: false,
        orient: true,
        turns: 0,
      );
      expect(unturned.turns, 0, reason: '给了 0 就是 0，哪怕纸是横着的');
      expect(unturned.width, textPageHeight);
    });

    test('取景帧是安卓的传感器方向（没转正）：转正以后结果和 iOS 的一样', () async {
      final shot = desk(1);
      final reference = await pipeline.scanPreviewFromFrame(
        bgraFrame(shot.photo),
        shot.quad,
        quarterTurns: 0,
      );
      for (final sensor in [1, 3]) {
        final preview = await pipeline.scanPreviewFromFrame(
          yuv420Frame(sensorFrame(shot.photo, sensor)),
          shot.quad,
          quarterTurns: sensor,
        );
        expect(preview, isNotNull, reason: '传感器要转 $sensor 次');
        expect(preview!.turns, reference!.turns);
        expect(preview.paper.width, reference.paper.width);
        expect(preview.paper.height, reference.paper.height);
        expect(preview.photo.width, reference.photo.width);
      }
    });

    test('取景帧的数据不全、纸的四个角塌了：不出素材，不崩', () async {
      final shot = desk(0);
      final frame = bgraFrame(shot.photo);
      expect(
        await pipeline.scanPreviewFromFrame(
          CameraFrame(
            format: frame.format,
            width: frame.width,
            height: frame.height,
            planes: [FramePlane(Uint8List(100), bytesPerRow: 4096)],
          ),
          shot.quad,
          quarterTurns: 0,
        ),
        isNull,
      );
      expect(
        await pipeline.scanPreviewFromFrame(
          frame,
          const Quad(
            Offset(0.1, 0.1),
            Offset(0.5, 0.1),
            Offset(0.9, 0.1),
            Offset(0.3, 0.5),
          ),
          quarterTurns: 0,
        ),
        isNull,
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
    final prepared = await prepare(img.encodeJpg(photo));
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
    expect(processed.displayBytes, isNull, reason: '已增强的单题复用上传图');
  });

  test('整页显示加滤镜：上传仍保留颜色，显示图白底黑字且几何与质量检查不变', () async {
    final photo = img.Image(width: 600, height: 400)
      ..clear(img.ColorRgb8(232, 230, 210));
    img.drawLine(
      photo,
      x1: 100,
      y1: 200,
      x2: 500,
      y2: 200,
      color: img.ColorRgb8(30, 30, 35),
      thickness: 5,
    );
    final prepared = await prepare(img.encodeJpg(photo));
    final quad = Quad.inset(horizontal: 0.02, vertical: 0.02);
    final original = await pipeline.process(prepared, quad, enhance: false);
    final processed = await pipeline.process(
      prepared,
      quad,
      enhance: false,
      filterDisplay: true,
    );
    expect(processed.bytes, orderedEquals(original.bytes));
    expect(processed.quality.brightness, original.quality.brightness);
    expect(processed.quality.sharpness, original.quality.sharpness);
    final upload = img.decodeJpg(processed.bytes)!;
    expect(
      (upload.getPixel(30, 30).r - upload.getPixel(30, 30).b).abs(),
      greaterThan(15),
    );
    final display = img.decodeJpg(processed.displayBytes!)!;
    expect(display.width, processed.width);
    expect(display.height, processed.height);
    expect(display.getPixel(30, 30).r, greaterThanOrEqualTo(245));
    expect(
      display.getPixel(display.width ~/ 2, display.height ~/ 2).r,
      lessThanOrEqualTo(60),
    );
  });

  test('网关图加滤镜只改色阶：超过上传上限也不缩放，非居中字的位置不变', () async {
    final page = img.Image(width: 3100, height: 240)
      ..clear(img.ColorRgb8(225, 220, 200));
    img.fillRect(
      page,
      x1: 100,
      y1: 50,
      x2: 180,
      y2: 70,
      color: img.ColorRgb8(20, 20, 20),
    );
    final display = img.decodeJpg(
      await pipeline.filterDocument(img.encodeJpg(page)),
    )!;
    expect(display.width, 3100);
    expect(display.height, 240);
    expect(display.getPixel(140, 60).r, lessThanOrEqualTo(60));
    expect(display.getPixel(1000, 100).r, greaterThanOrEqualTo(245));
    await expectLater(
      pipeline.filterDocument(Uint8List(64)),
      throwsA(isA<UnknownException>()),
    );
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
