import 'dart:typed_data';

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:zxing2/qrcode.dart';

final class LumaFrame {
  const LumaFrame(this.bytes, this.width, this.height);

  final Uint8List bytes;
  final int width;
  final int height;

  static const maxWidth = 800;

  static LumaFrame? fromCamera(CameraImage image) {
    final step = image.width > maxWidth ? 2 : 1;
    final width = image.width ~/ step;
    final height = image.height ~/ step;
    final out = Uint8List(width * height);
    final plane = image.planes.first;
    final rowStride = plane.bytesPerRow;
    final data = plane.bytes;
    switch (image.format.group) {
      case ImageFormatGroup.yuv420 || ImageFormatGroup.nv21:
        for (var y = 0; y < height; y++) {
          final row = y * step * rowStride;
          for (var x = 0; x < width; x++) {
            out[y * width + x] = data[row + x * step];
          }
        }
      case ImageFormatGroup.bgra8888:
        for (var y = 0; y < height; y++) {
          final row = y * step * rowStride;
          for (var x = 0; x < width; x++) {
            final i = row + x * step * 4;
            out[y * width + x] =
                (data[i + 2] * 77 + data[i + 1] * 150 + data[i] * 29) >> 8;
          }
        }
      default:
        return null;
    }
    return LumaFrame(out, width, height);
  }
}

String? decodeQr(LumaFrame frame) {
  try {
    return QRCodeReader()
        .decode(BinaryBitmap(HybridBinarizer(_LumaSource(frame))))
        .text;
  } on ReaderException {
    return null;
  }
}

final class _LumaSource extends LuminanceSource {
  _LumaSource(LumaFrame frame)
    : _luma = Int8List.view(
        frame.bytes.buffer,
        frame.bytes.offsetInBytes,
        frame.bytes.length,
      ),
      super(frame.width, frame.height);

  final Int8List _luma;

  @override
  Int8List getRow(int y, Int8List? row) {
    final out = row != null && row.length >= width ? row : Int8List(width);
    out.setRange(0, width, _luma, y * width);
    return out;
  }

  @override
  Int8List getMatrix() => _luma;
}

Future<String?> decodeQrInBackground(LumaFrame frame) =>
    compute(decodeQr, frame);
