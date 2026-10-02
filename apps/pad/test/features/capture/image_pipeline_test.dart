import 'dart:io';
import 'dart:math' as math;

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
