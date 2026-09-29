import 'dart:typed_data';
import 'dart:ui';

import '../../../shared/domain/problem.dart';

/// 框题用的任意四边形，坐标归一化到 0～1（与图片分辨率无关，旋转屏幕也不会错位）。
class Quad {
  const Quad(this.topLeft, this.topRight, this.bottomRight, this.bottomLeft);

  /// 默认框：与相机取景框对应的居中区域。
  factory Quad.inset({double horizontal = 0.08, double vertical = 0.12}) =>
      Quad(
        Offset(horizontal, vertical),
        Offset(1 - horizontal, vertical),
        Offset(1 - horizontal, 1 - vertical),
        Offset(horizontal, 1 - vertical),
      );

  final Offset topLeft;
  final Offset topRight;
  final Offset bottomRight;
  final Offset bottomLeft;

  /// 顺时针：左上、右上、右下、左下。
  List<Offset> get corners => [topLeft, topRight, bottomRight, bottomLeft];

  Quad withCorner(int index, Offset value) {
    final clamped = Offset(value.dx.clamp(0.0, 1.0), value.dy.clamp(0.0, 1.0));
    final c = corners..[index] = clamped;
    return Quad(c[0], c[1], c[2], c[3]);
  }

  Quad rotatedClockwise() => Quad(
    _rotate(bottomLeft),
    _rotate(topLeft),
    _rotate(topRight),
    _rotate(bottomRight),
  );

  static Offset _rotate(Offset p) => Offset(1 - p.dy, p.dx);

  @override
  bool operator ==(Object other) =>
      other is Quad &&
      other.topLeft == topLeft &&
      other.topRight == topRight &&
      other.bottomRight == bottomRight &&
      other.bottomLeft == bottomLeft;

  @override
  int get hashCode => Object.hash(topLeft, topRight, bottomRight, bottomLeft);
}

/// 摆正方向、预缩放后的照片，框题页显示的就是它。
class PreparedImage {
  const PreparedImage({
    required this.bytes,
    required this.width,
    required this.height,
  });

  final Uint8List bytes;
  final int width;
  final int height;

  double get aspectRatio => width / height;
}

/// 矫正、增强、压缩后准备上传的题目图片。
class ProcessedImage {
  const ProcessedImage({
    required this.bytes,
    required this.width,
    required this.height,
    required this.quality,
  });

  final Uint8List bytes;
  final int width;
  final int height;
  final ImageQuality quality;
}

/// 图片质量检查结果。阈值说明见 image_pipeline.dart。
class ImageQuality {
  const ImageQuality({
    required this.sharpness,
    required this.brightness,
    required this.isBlurry,
    required this.isDark,
    required this.isOverexposed,
  });

  /// 拉普拉斯方差，越大越清晰。
  final double sharpness;

  /// 平均亮度 0～255。
  final double brightness;
  final bool isBlurry;
  final bool isDark;
  final bool isOverexposed;

  bool get acceptable => !isBlurry && !isDark && !isOverexposed;
}

class RecognitionResult {
  const RecognitionResult({required this.problems});

  final List<Problem> problems;
}

enum CaptureSource { camera, gallery, handwriting, sample }
