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
    this.document,
    this.detectMilliseconds,
  });

  final Uint8List bytes;
  final int width;
  final int height;

  /// 自动找到的纸张四角（整页模式）；没找到时为 null。
  final Quad? document;

  /// 找纸张四角用了多少毫秒（整页模式才有），上报统计，核对 capture.md 的耗时要求。
  final int? detectMilliseconds;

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

/// 识题结果中的一道题：题目本身，加上识别过程的信息（ai-protocol.md §3 `recognition`）。
class RecognizedProblem {
  const RecognizedProblem(
    this.problem, {
    this.label,
    this.section,
    this.region,
    this.confidence = 1,
  });

  final Problem problem;

  /// 印刷的题号，例如 "5"。
  final String? label;

  /// 所在的大题标题，例如"二、填空题"。
  final String? section;

  /// 这道题在整页图片中的位置，取值 0～1。
  final Rect? region;

  final double confidence;

  /// 识别置信度低于 0.8：确认页提醒学生核对题目（capture.md「异常与边界」）。
  bool get needsReview => confidence < 0.8;

  RecognizedProblem withProblem(Problem value) => RecognizedProblem(
    value,
    label: label,
    section: section,
    region: region,
    confidence: confidence,
  );
}

/// 网关矫正后的整页图片（整页模式）。有它时，各题的 [RecognizedProblem.region] 相对于它。
class RecognizedPage {
  const RecognizedPage({
    required this.bytes,
    required this.width,
    required this.height,
  });

  final Uint8List bytes;
  final int width;
  final int height;
}

class RecognitionResult {
  const RecognitionResult({required this.problems, this.page});

  final List<RecognizedProblem> problems;
  final RecognizedPage? page;
}

enum CaptureSource { camera, gallery, handwriting, sample }

/// 单题：只上传框选的这道题；整页：上传整页，由网关切题（capture.md「整页拍题流程」）。
enum CaptureMode { single, page }
