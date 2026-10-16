import 'dart:typed_data';

import 'package:aiclass_pad/features/capture/data/frame_sampler.dart';
import 'package:image/image.dart' as img;

/// 测试用：把一张图做成相机插件给的预览帧。

/// 安卓给的帧是传感器方向：要顺时针转 [turns] 个 90° 才是 [upright]。
img.Image sensorFrame(img.Image upright, int turns) =>
    turns == 0 ? upright : img.copyRotate(upright, angle: (4 - turns) * 90);

/// 安卓 YUV_420_888：Y 平面每行末尾有填充；U、V 交错存放（像素间隔 2），
/// 和真机一样最后一行没有填充、也不带最后一个多余的字节。
CameraFrame yuv420Frame(img.Image image) {
  final w = image.width;
  final h = image.height;
  final cw = (w + 1) ~/ 2;
  final ch = (h + 1) ~/ 2;
  final yRow = w + 16;
  final cRow = cw * 2 + 16;
  final y = Uint8List(yRow * h);
  // 真机上 U、V 是同一块交错数据错开一个字节；这里分开存，间隔的位置填上干扰值，
  // 读错位置就会出错
  final cLength = cRow * (ch - 1) + (cw - 1) * 2 + 1;
  final u = Uint8List(cLength)..fillRange(0, cLength, 255);
  final v = Uint8List(cLength);
  for (final p in image) {
    final (yy, cb, cr) = _yuv(p);
    y[p.y * yRow + p.x] = yy;
    if (p.x.isEven && p.y.isEven) {
      final o = (p.y ~/ 2) * cRow + (p.x ~/ 2) * 2;
      u[o] = cb;
      v[o] = cr;
    }
  }
  return CameraFrame(
    format: FrameFormat.yuv420,
    width: w,
    height: h,
    planes: [
      FramePlane(y, bytesPerRow: yRow, bytesPerPixel: 1),
      FramePlane(u, bytesPerRow: cRow, bytesPerPixel: 2),
      FramePlane(v, bytesPerRow: cRow, bytesPerPixel: 2),
    ],
  );
}

/// 安卓 NV21：Y 之后是交错的 V、U。
CameraFrame nv21Frame(img.Image image) {
  final w = image.width;
  final h = image.height;
  final bytes = Uint8List(w * h + w * ((h + 1) ~/ 2));
  for (final p in image) {
    final (yy, cb, cr) = _yuv(p);
    bytes[p.y * w + p.x] = yy;
    if (p.x.isEven && p.y.isEven) {
      final o = w * h + (p.y ~/ 2) * w + p.x;
      bytes[o] = cr;
      bytes[o + 1] = cb;
    }
  }
  return CameraFrame(
    format: FrameFormat.nv21,
    width: w,
    height: h,
    planes: [FramePlane(bytes, bytesPerRow: w, bytesPerPixel: 1)],
  );
}

/// iOS 32BGRA，每行末尾有填充。
CameraFrame bgraFrame(img.Image image) {
  final row = image.width * 4 + 32;
  final bytes = Uint8List(row * image.height);
  for (final p in image) {
    final o = p.y * row + p.x * 4;
    bytes[o] = p.b.toInt();
    bytes[o + 1] = p.g.toInt();
    bytes[o + 2] = p.r.toInt();
    bytes[o + 3] = 255;
  }
  return CameraFrame(
    format: FrameFormat.bgra8888,
    width: image.width,
    height: image.height,
    planes: [FramePlane(bytes, bytesPerRow: row)],
  );
}

/// 解码好的照片：每像素 4 个字节（红绿蓝透明度），每行末尾有填充。
CameraFrame rgbaFrame(img.Image image) {
  final row = image.width * 4 + 16;
  final bytes = Uint8List(row * image.height);
  for (final p in image) {
    final o = p.y * row + p.x * 4;
    bytes[o] = p.r.toInt();
    bytes[o + 1] = p.g.toInt();
    bytes[o + 2] = p.b.toInt();
    bytes[o + 3] = 255;
  }
  return CameraFrame(
    format: FrameFormat.rgba8888,
    width: image.width,
    height: image.height,
    planes: [FramePlane(bytes, bytesPerRow: row)],
  );
}

/// 解码好的照片：每像素 3 个字节（红绿蓝），每行末尾有填充。
CameraFrame rgbFrame(img.Image image) {
  final row = image.width * 3 + 8;
  final bytes = Uint8List(row * image.height);
  for (final p in image) {
    final o = p.y * row + p.x * 3;
    bytes[o] = p.r.toInt();
    bytes[o + 1] = p.g.toInt();
    bytes[o + 2] = p.b.toInt();
  }
  return CameraFrame(
    format: FrameFormat.rgb888,
    width: image.width,
    height: image.height,
    planes: [FramePlane(bytes, bytesPerRow: row)],
  );
}

/// 全范围（JFIF）BT.601。
(int, int, int) _yuv(img.Pixel p) {
  final r = p.r.toDouble();
  final g = p.g.toDouble();
  final b = p.b.toDouble();
  int byte(double v) => v.round().clamp(0, 255);
  return (
    byte(0.299 * r + 0.587 * g + 0.114 * b),
    byte(-0.168736 * r - 0.331264 * g + 0.5 * b + 128),
    byte(0.5 * r - 0.418688 * g - 0.081312 * b + 128),
  );
}
