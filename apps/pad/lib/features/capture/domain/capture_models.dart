import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import '../../../shared/domain/problem.dart';

/// 框题用的任意四边形，坐标归一化到 0～1（与图片分辨率无关，旋转屏幕也不会错位）。
class Quad {
  const Quad(this.topLeft, this.topRight, this.bottomRight, this.bottomLeft);

  /// 默认框：居中的一块区域（按单题重新框、示例题目）。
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

  /// 四个角挪到 [other] 的位置，挪得最远的那个角挪了多少（横、竖取大的；按宽、高归一化）。
  double farthestFrom(Quad other) {
    final a = corners;
    final b = other.corners;
    var farthest = 0.0;
    for (var i = 0; i < 4; i++) {
      final d = a[i] - b[i];
      farthest = math.max(farthest, math.max(d.dx.abs(), d.dy.abs()));
    }
    return farthest;
  }

  /// 四边形占整个画面的比例（鞋带公式；坐标已经按宽、高归一化，所以直接是面积占比）。
  double get area {
    final c = corners;
    var twice = 0.0;
    for (var i = 0; i < 4; i++) {
      final p = c[i];
      final q = c[(i + 1) % 4];
      twice += p.dx * q.dy - q.dx * p.dy;
    }
    return twice.abs() / 2;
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

/// 相机预览里实时找到的纸张（capture.md「实时找边」）：拍下的照片上找不到纸时用它。
class LiveDocument {
  const LiveDocument(this.quad, {required this.aspectRatio});

  final Quad quad;

  /// 找到它的那一帧（转正后）的宽高比。
  final double aspectRatio;

  /// 能不能用在这张照片上：照片和预览的宽高比不同时，两边的取景范围不一样，
  /// 同一个归一化坐标对不上。
  bool fits(double photoAspectRatio) =>
      (aspectRatio - photoAspectRatio).abs() <= 0.02 * photoAspectRatio;

  /// 纸拍全了：四个角都在画面里，没有贴着画面边缘。只拍到一部分时，画面外的角
  /// 贴着画面边缘（capture.md「实时找边」）。
  bool get complete => completeWithin(_whole);

  /// 纸在 [area]（按整帧归一化）里拍全了。满屏预览的裁切区域不可见，
  /// 落在裁切区域的纸角不能算拍全。
  bool completeWithin(Rect area) => quad.corners.every(
    (c) =>
        c.dx > area.left + _edge &&
        c.dx < area.right - _edge &&
        c.dy > area.top + _edge &&
        c.dy < area.bottom - _edge,
  );

  static const double _edge = 0.005;
  static const Rect _whole = Rect.fromLTRB(0, 0, 1, 1);
}

/// 框题预览和正式源图：小图只供显示，矫正始终取原始解码像素（仅内存）。
class PreparedImage {
  const PreparedImage({
    required this.bytes,
    required this.width,
    required this.height,
    required this.source,
    required this.sourceWidth,
    required this.sourceHeight,
    this.rotation = 0,
    this.document,
    this.detectMilliseconds,
    this.focalLength,
  });

  /// 已按 [rotation] 转好的预览 JPEG，不能作为正式矫正的输入。
  final Uint8List bytes;
  final int width;
  final int height;

  /// 本次拍题的源图所有者：像素只留在后台线程，前台只传框和方向。
  final PreparedImageSource source;
  final int sourceWidth;
  final int sourceHeight;

  /// 预览相对于源像素顺时针转了几个 90°。正式矫正时将框映回源图，一次取样。
  final int rotation;

  /// 相机焦距（预览图的像素），由照片 EXIF 里的等效焦距换算；没有时为 null。
  /// 后台另留源图像素尺度的焦距，正式矫正用它算纸张真实的宽高比（见 `Perspective`）。
  final double? focalLength;

  /// 自动找到的纸张四角（整页模式）；没找到时为 null。
  final Quad? document;

  /// 找纸张四角用了多少毫秒（整页模式才有），上报统计，核对 capture.md 的耗时要求。
  final int? detectMilliseconds;

  double get aspectRatio => width / height;
}

/// 原始像素的生命周期。由图片处理的数据实现持有，页面结束拍题时释放；旋转共用它。
abstract interface class PreparedImageSource {
  void dispose();
}

/// 一块解码好的像素（红绿蓝透明度，每个像素 4 个字节）：在 isolate 里算好，
/// 回到界面线程再变成 `ui.Image` 画出来。
class RawPixels {
  const RawPixels({
    required this.rgba,
    required this.width,
    required this.height,
  });

  final Uint8List rgba;
  final int width;
  final int height;

  double get aspectRatio => width / height;
}

/// 自动扫描动画要的两张图（capture.md「自动扫描」）。
class ScanPreview {
  const ScanPreview({
    required this.photo,
    required this.paper,
    required this.quad,
    this.turns = 0,
  });

  /// 纸摆正要顺时针转几个 90°（0～3）：设备端从纸上的字判断出来的（capture.md「整页方向」）。
  /// [paper] 已经转正，[photo] 里的纸还是拍到的样子。
  final int turns;

  /// 动画实际使用的纸角，归一化到转正后的照片（可能来自照片找边回退）。
  final Quad quad;

  /// 摆正方向的照片（缩小过）：动画从它开始，纸从照片里"站直"。
  final RawPixels photo;

  /// 矫正 + 文稿滤镜后、已经转正的纸：宽高比就是纸转正之后真实的宽高比。
  final RawPixels paper;
}

/// 矫正、压缩后准备上传的题目图片，和同尺寸的显示用滤镜图。
class ProcessedImage {
  const ProcessedImage({
    required this.bytes,
    required this.width,
    required this.height,
    required this.quality,
    this.displayBytes,
    this.turns = 0,
  });

  /// 矫正时顺时针转了几个 90°（整页转正，capture.md「整页方向」）：[width]、[height] 已经是转正之后的。
  final int turns;

  /// 上传、裁题用图。整页保留颜色，单题照片已增强，手写不增强。
  final Uint8List bytes;

  /// 仅供显示的文稿滤镜图，几何形状、尺寸与 [bytes] 相同；为空时显示 [bytes]。
  final Uint8List? displayBytes;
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
    this.itemId,
    this.label,
    this.section,
    this.region,
    this.confidence = 1,
  });

  final Problem problem;
  final String? itemId;

  /// 印刷的题号，例如 "5"。
  final String? label;

  /// 所在的大题标题，例如"二、填空题"。
  final String? section;

  /// 这道题在整页图片中的位置，取值 0～1。
  final Rect? region;

  final double confidence;

  /// 识别置信度低于 0.8：识别结果卡提醒学生核对题目（capture.md「异常与边界」）。
  bool get needsReview => confidence < 0.8;

  RecognizedProblem withProblem(Problem value) => RecognizedProblem(
    value,
    itemId: itemId,
    label: label,
    section: section,
    region: region,
    confidence: confidence,
  );

  RecognizedProblem withRegion(Rect? value, {String? itemId}) =>
      RecognizedProblem(
        problem,
        itemId: itemId ?? this.itemId,
        label: label,
        section: section,
        region: value,
        confidence: confidence,
      );
}

/// 网关矫正后的整页图片（整页模式）。有它时，各题的 [RecognizedProblem.region] 相对于它。
class RecognizedPage {
  const RecognizedPage({
    required this.bytes,
    required this.width,
    required this.height,
    this.displayBytes,
  });

  /// 网关原图，保留颜色供裁题使用。
  final Uint8List bytes;

  /// 同尺寸文稿滤镜图；为空时显示网关原图，不能使用设备端的旧图。
  final Uint8List? displayBytes;
  final int width;
  final int height;
}

class RecognitionResult {
  const RecognitionResult({required this.problems, this.page});

  final List<RecognizedProblem> problems;
  final RecognizedPage? page;
}

enum CaptureSource { camera, gallery, handwriting, sample }

/// 整页：上传整页，由网关切题，拍照和相册导入都是整页；单题：只上传框选的这道题，
/// 用于「按单题重新框」、手写提问和示例题目（capture.md「入口与模式」）。
enum CaptureMode { single, page }
