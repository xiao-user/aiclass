import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' show Offset, Rect;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image/image.dart' as img;

import '../../../core/error/app_exception.dart';
import '../domain/capture_models.dart';
import '../domain/perspective.dart';
import 'document_detector.dart';
import 'document_filter.dart';

/// 设备端图片处理（docs/product/features/capture.md「设备端处理」）。
///
/// 纯 Dart 实现，所有平台（含鸿蒙）行为一致；每一步都放进后台 isolate，界面不卡顿。
/// M2 可以把边缘检测、去阴影换成原生实现，接口不变。
class ImagePipeline {
  const ImagePipeline();

  /// 框题前的预缩放上限：再大只会让处理变慢，对识别没有帮助。
  static const int prepareMaxSide = 2400;
  static const int uploadMaxSide = 2048;
  static const int uploadJpegQuality = 85;

  /// 扫描动画的素材大小上限：照片够清楚（和相机预览差不多）、纸够清楚（动画里纸只占半屏），
  /// 再大只是让后台多算一会儿。
  static const int scanPhotoMaxSide = 1920;
  static const int scanPaperMaxSide = 1100;

  /// 质量阈值，在长边 800 px 的灰度图上计算。需要用真机照片持续校准。
  static const double blurThreshold = 60;
  static const double darkThreshold = 70;
  static const double overexposedThreshold = 235;

  /// 解码、按拍摄方向摆正、预缩放。
  ///
  /// [detectDocument]：顺带找出纸张的四个角（整页模式），结果放在 [PreparedImage.document]。
  Future<PreparedImage> prepare(Uint8List raw, {bool detectDocument = false}) =>
      Isolate.run(() => _prepare(raw, detectDocument));

  Future<PreparedImage> rotateClockwise(PreparedImage image) {
    final bytes = image.bytes;
    final focalLength = image.focalLength;
    return Isolate.run(() => _rotate(bytes, focalLength));
  }

  /// 透视矫正 + 质量检查 + 增强 + 压缩。
  /// [filterDisplay]：上传不增强时，另出一张同尺寸文稿滤镜图供显示。
  Future<ProcessedImage> process(
    PreparedImage image,
    Quad quad, {
    bool enhance = true,
    bool filterDisplay = false,
  }) {
    final bytes = image.bytes;
    final focalLength = image.focalLength;
    return Isolate.run(
      () => _process(bytes, quad, enhance, filterDisplay, focalLength),
    );
  }

  /// 网关矫正图的显示版本：仅套滤镜，不缩放、不旋转、不再次矫正，题框坐标不变。
  Future<Uint8List> filterDocument(Uint8List bytes) => Isolate.run(() {
    final image = img.decodeImage(bytes);
    if (image == null) {
      throw const UnknownException('unsupported image format');
    }
    return img.encodeJpg(
      const DocumentFilter().apply(image),
      quality: uploadJpegQuality,
    );
  });

  /// 自动扫描动画要的两张图（capture.md「自动扫描」）：摆正方向的照片，和按 [document]
  /// 矫正、加文稿滤镜之后的纸。
  ///
  /// [document] 是预览里找到的四边形，坐标按预览帧归一化；照片和预览的宽高比对不上
  /// （两边取景范围不同，[LiveDocument.fits]）时不能沿用预览坐标。
  /// [detectFallback] 开启时在实际照片重新找边；找不到则扫描整张照片。
  Future<ScanPreview?> scanPreview(
    Uint8List raw,
    LiveDocument? document, {
    bool detectFallback = false,
  }) => Isolate.run(() => _scanPreview(raw, document, detectFallback));

  static ScanPreview? _scanPreview(
    Uint8List raw,
    LiveDocument? document,
    bool detectFallback,
  ) {
    final decoded = img.decodeImage(raw);
    if (decoded == null) {
      throw const UnknownException('unsupported image format');
    }
    final oriented = img.bakeOrientation(decoded);
    final fits = document?.fits(oriented.width / oriented.height) ?? false;
    if (!fits && !detectFallback) return null;
    final quad = fits
        ? document!.quad
        : const DocumentDetector(allowPartial: false).detect(oriented) ??
              Quad.inset(horizontal: 0, vertical: 0);

    final w = oriented.width.toDouble();
    final h = oriented.height.toDouble();
    final p = [for (final c in quad.corners) Offset(c.dx * w, c.dy * h)];
    final size = Perspective.outputSize(
      p,
      width: w,
      height: h,
      focalLength: _focalLength(decoded, oriented),
    );
    // 直接矫正成动画用的大小，不先矫正到全分辨率再缩小
    final shrink = math.min(
      1.0,
      scanPaperMaxSide / math.max(size.width, size.height),
    );
    final paperWidth = (size.width * shrink).round().clamp(
      32,
      scanPaperMaxSide,
    );
    final paperHeight = (size.height * shrink).round().clamp(
      32,
      scanPaperMaxSide,
    );
    final flat = img.copyRectify(
      oriented,
      topLeft: img.Point(p[0].dx, p[0].dy),
      topRight: img.Point(p[1].dx, p[1].dy),
      bottomRight: img.Point(p[2].dx, p[2].dy),
      bottomLeft: img.Point(p[3].dx, p[3].dy),
      interpolation: img.Interpolation.linear,
      toImage: img.Image(
        width: paperWidth,
        height: paperHeight,
        numChannels: oriented.numChannels,
      ),
    );
    final gray = const DocumentFilter().grayPlane(
      flat.getBytes(order: img.ChannelOrder.rgb),
      paperWidth,
      paperHeight,
    );
    final paper = Uint8List(gray.length * 4);
    for (var i = 0, j = 0; i < gray.length; i++, j += 4) {
      paper[j] = gray[i];
      paper[j + 1] = gray[i];
      paper[j + 2] = gray[i];
      paper[j + 3] = 255;
    }

    final photo = _limit(oriented, scanPhotoMaxSide);
    return ScanPreview(
      quad: quad,
      photo: RawPixels(
        rgba: photo.getBytes(order: img.ChannelOrder.rgba, alpha: 255),
        width: photo.width,
        height: photo.height,
      ),
      paper: RawPixels(rgba: paper, width: paperWidth, height: paperHeight),
    );
  }

  static PreparedImage _prepare(Uint8List raw, bool detectDocument) {
    final decoded = img.decodeImage(raw);
    if (decoded == null) {
      throw const UnknownException('unsupported image format');
    }
    final oriented = img.bakeOrientation(decoded);
    final image = _limit(oriented, prepareMaxSide);
    final focalLength = _focalLength(decoded, image);
    Quad? document;
    int? detectMilliseconds;
    if (detectDocument) {
      final watch = Stopwatch()..start();
      document = const DocumentDetector().detect(image);
      detectMilliseconds = watch.elapsedMilliseconds;
    }
    return PreparedImage(
      bytes: img.encodeJpg(image, quality: 92),
      width: image.width,
      height: image.height,
      document: document,
      detectMilliseconds: detectMilliseconds,
      focalLength: focalLength,
    );
  }

  /// EXIF 里的 35 mm 等效焦距（FocalLengthIn35mmFilm）。
  static const int _exifFocal35mm = 0xA405;

  /// 相机的等效焦距（EXIF）换成 [image] 这张图的像素，矫正时用来算纸张真实的宽高比；
  /// 截图等没有 EXIF 时为 null。[decoded] 是刚解码出来的图（摆正方向之前，EXIF 还在）。
  static double? _focalLength(img.Image decoded, img.Image image) {
    final equivalent = decoded.exif.exifIfd[_exifFocal35mm]?.toInt() ?? 0;
    return equivalent > 0
        ? Perspective.focalLengthFromExif(
            equivalent.toDouble(),
            math.max(image.width, image.height),
          )
        : null;
  }

  static PreparedImage _rotate(Uint8List bytes, double? focalLength) {
    final image = img.copyRotate(img.decodeJpg(bytes)!, angle: 90);
    return PreparedImage(
      bytes: img.encodeJpg(image, quality: 92),
      width: image.width,
      height: image.height,
      // 转 90° 焦距不变（长边还是那么长）
      focalLength: focalLength,
    );
  }

  static ProcessedImage _process(
    Uint8List bytes,
    Quad quad,
    bool enhance,
    bool filterDisplay,
    double? focalLength,
  ) {
    final source = img.decodeJpg(bytes)!;
    final w = source.width.toDouble();
    final h = source.height.toDouble();
    final p = [for (final c in quad.corners) Offset(c.dx * w, c.dy * h)];

    // 宽高比按透视算出纸张真实的比例，分辨率按较长的那组对边，尽量不丢细节
    final size = Perspective.outputSize(
      p,
      width: w,
      height: h,
      focalLength: focalLength,
    );
    final outWidth = size.width.round();
    final outHeight = size.height.round();

    // 整张图当四边形时角在 (w, h)，比最后一个像素还多一格：矫正会读到图外，右、下边缘出一条黑线，
    // 还会让一片糊的图在清晰度检查里多出一圈"边缘"。取样的点收进图内
    final q = [
      for (final o in p)
        Offset(
          o.dx.clamp(0, w - 1).toDouble(),
          o.dy.clamp(0, h - 1).toDouble(),
        ),
    ];

    var image = img.copyRectify(
      source,
      topLeft: img.Point(q[0].dx, q[0].dy),
      topRight: img.Point(q[1].dx, q[1].dy),
      bottomRight: img.Point(q[2].dx, q[2].dy),
      bottomLeft: img.Point(q[3].dx, q[3].dy),
      interpolation: img.Interpolation.linear,
      toImage: img.Image(
        width: outWidth.clamp(32, 4096),
        height: outHeight.clamp(32, 4096),
        numChannels: source.numChannels,
      ),
    );

    final quality = measureQuality(image);
    image = _limit(image, uploadMaxSide);
    // 彩色上传图先编码，再生成显示图；已增强的单题直接复用上传图，不重复加滤镜。
    final original = enhance
        ? null
        : img.encodeJpg(image, quality: uploadJpegQuality);
    final filtered = enhance || filterDisplay
        ? img.encodeJpg(
            const DocumentFilter().apply(image),
            quality: uploadJpegQuality,
          )
        : null;
    return ProcessedImage(
      bytes: original ?? filtered!,
      displayBytes: enhance ? null : filtered,
      width: image.width,
      height: image.height,
      quality: quality,
    );
  }

  /// 清晰度用拉普拉斯方差衡量（边缘越锐利方差越大），亮度用平均灰度。
  static ImageQuality measureQuality(img.Image image) {
    final small = _limit(image, 800);
    final w = small.width;
    final h = small.height;
    final luminance = Float64List(w * h);
    var sum = 0.0;
    for (final pixel in small) {
      final v = pixel.luminance.toDouble();
      luminance[pixel.y * w + pixel.x] = v;
      sum += v;
    }
    final mean = sum / (w * h);

    var lapSum = 0.0;
    var lapSquares = 0.0;
    var count = 0;
    for (var y = 1; y < h - 1; y++) {
      for (var x = 1; x < w - 1; x++) {
        final i = y * w + x;
        final v =
            luminance[i - w] +
            luminance[i + w] +
            luminance[i - 1] +
            luminance[i + 1] -
            4 * luminance[i];
        lapSum += v;
        lapSquares += v * v;
        count++;
      }
    }
    final lapMean = count == 0 ? 0.0 : lapSum / count;
    final variance = count == 0 ? 0.0 : lapSquares / count - lapMean * lapMean;

    return ImageQuality(
      sharpness: variance,
      brightness: mean,
      isBlurry: variance < blurThreshold,
      isDark: mean < darkThreshold,
      isOverexposed: mean > overexposedThreshold,
    );
  }

  /// 按相对位置（0～1）从整页里裁出一道题，存进错题本用（整页模式）。
  Future<Uint8List> cropRegion(Uint8List page, Rect region) =>
      Isolate.run(() => _cropRegion(page, region));

  static Uint8List _cropRegion(Uint8List bytes, Rect region) {
    final page = img.decodeImage(bytes);
    if (page == null) {
      throw const UnknownException('unsupported image format');
    }
    // 四周留一点边，题号、括号不会被切掉
    const margin = 0.01;
    final left = ((region.left - margin) * page.width)
        .clamp(0, page.width - 1)
        .round();
    final top = ((region.top - margin) * page.height)
        .clamp(0, page.height - 1)
        .round();
    final right = ((region.right + margin) * page.width)
        .clamp(left + 1, page.width)
        .round();
    final bottom = ((region.bottom + margin) * page.height)
        .clamp(top + 1, page.height)
        .round();
    final cropped = img.copyCrop(
      page,
      x: left,
      y: top,
      width: right - left,
      height: bottom - top,
    );
    return img.encodeJpg(cropped, quality: uploadJpegQuality);
  }

  static img.Image _limit(img.Image image, int maxSide) {
    if (math.max(image.width, image.height) <= maxSide) return image;
    return image.width >= image.height
        ? img.copyResize(
            image,
            width: maxSide,
            interpolation: img.Interpolation.average,
          )
        : img.copyResize(
            image,
            height: maxSide,
            interpolation: img.Interpolation.average,
          );
  }
}

final imagePipelineProvider = Provider<ImagePipeline>(
  (ref) => const ImagePipeline(),
);
