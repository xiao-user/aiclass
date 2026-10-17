import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' show Offset, Rect, Size;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image/image.dart' as img;

import '../../../core/error/app_exception.dart';
import '../domain/capture_models.dart';
import '../domain/perspective.dart';
import 'document_detector.dart';
import 'document_filter.dart';
import 'fast_warp.dart';
import 'frame_sampler.dart';
import 'page_orientation.dart';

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

  /// 判断整页方向时，矫正出的灰度图的长边：字够清楚、判断只要几毫秒。
  static const int orientationSide = 1100;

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
  ///
  /// 整页（[orient] 为 true）矫正的同时把纸转正（capture.md「整页方向」）：[turns] 是已经判断好的
  /// （相机页的扫描动画判断过，要和动画的最后一帧一致），null 就在这里按纸上的字判断。
  /// 单题、手写不转。
  Future<ProcessedImage> process(
    PreparedImage image,
    Quad quad, {
    bool enhance = true,
    bool filterDisplay = false,
    bool orient = false,
    int? turns,
  }) {
    final bytes = image.bytes;
    final focalLength = image.focalLength;
    return Isolate.run(
      () => _process(
        bytes,
        quad,
        enhance,
        filterDisplay,
        focalLength,
        orient,
        turns,
      ),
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
  /// 矫正、加文稿滤镜、转正之后的纸。
  ///
  /// [document] 是预览里找到的四边形（四个角都拍到或只拍到一部分），坐标按预览帧归一化；
  /// 照片和预览的宽高比对不上（两边取景范围不同，[LiveDocument.fits]）时不能沿用预览坐标。
  /// [detectFallback] 开启时在实际照片重新找边，规则和 [prepare] 一样（只拍到一部分的纸
  /// 也框出拍到的部分），动画矫正的纸和进拍题讲题页的是同一张；找不到则扫描整张照片。
  Future<ScanPreview?> scanPreview(
    Uint8List raw,
    LiveDocument? document, {
    bool detectFallback = false,
  }) => Isolate.run(() => _scanPreview(raw, document, detectFallback));

  /// 同上，素材直接从取景帧算（不等拍照、不解码 JPEG），拍下的一瞬间动画就能开始。
  /// [frame] 是预览里最近一帧，[quarterTurns] 是它要转几个 90° 才和屏幕上的预览一致，
  /// [quad] 是预览里标出的纸（按转正后的帧归一化）。帧的数据对不上时返回 null。
  /// [focalRatio] 是相机焦距 ÷ 画面长边（取景帧没有 EXIF，用这台设备上一张照片的，见
  /// [PreparedImage.focalLength]），算纸张真实的宽高比；不知道时为 null。
  Future<ScanPreview?> scanPreviewFromFrame(
    CameraFrame frame,
    Quad quad, {
    required int quarterTurns,
    double? focalRatio,
  }) =>
      Isolate.run(() => _scanFromFrame(frame, quad, quarterTurns, focalRatio));

  static ScanPreview? _scanFromFrame(
    CameraFrame frame,
    Quad quad,
    int quarterTurns,
    double? focalRatio,
  ) {
    final small = FrameSampler.sample(
      frame,
      quarterTurns: quarterTurns,
      longSide: scanPhotoMaxSide,
    );
    if (small == null) return null;
    return _preview(
      small,
      quad,
      focalLength: focalRatio == null
          ? null
          : focalRatio * math.max(small.width, small.height),
    );
  }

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
    // 照片上找边和真正矫正时（[_prepare]）同一个规则：以前这里只找四个角都拍到的纸，
    // 只拍到半张纸时动画把整张照片矫正、加滤镜，进拍题讲题页却只有那张纸
    final quad = fits
        ? document!.quad
        : const DocumentDetector().detect(oriented) ??
              Quad.inset(horizontal: 0, vertical: 0);

    final small = FrameSampler.sample(
      _frameOf(oriented),
      quarterTurns: 0,
      longSide: scanPhotoMaxSide,
    )!;
    // 焦距是按 oriented 的像素算的，缩小以后按比例跟着缩
    final focal = _focalLength(decoded, oriented);
    return _preview(
      small,
      quad,
      focalLength: focal == null ? null : focal * small.width / oriented.width,
    );
  }

  /// 动画的两张图：[small] 是摆正方向、缩小后的照片，纸按 [quad]（归一化）矫正成灰度、
  /// 加滤镜、判断方向、转正。
  static ScanPreview? _preview(
    SmallFrame small,
    Quad quad, {
    required double? focalLength,
  }) {
    final w = small.width;
    final h = small.height;
    final p = [
      for (final c in quad.corners) Offset(c.dx * w, c.dy * h),
    ];
    final size = Perspective.outputSize(
      p,
      width: w.toDouble(),
      height: h.toDouble(),
      focalLength: focalLength,
    );
    // 直接矫正成动画用的大小，不先矫正到全分辨率再缩小
    final flat = _flatPlane(
      DocumentFilter.lumaPlane(small.rgb, w, h),
      w,
      h,
      p,
      size,
      scanPaperMaxSide,
    );
    if (flat == null) return null;
    final turn = PageOrientation.analyze(flat.plane, flat.width, flat.height);
    final upright = FastWarp.rotate(
      flat.plane,
      flat.width,
      flat.height,
      1,
      turn.turns,
    );
    final paperWidth = turn.turns.isOdd ? flat.height : flat.width;
    final paperHeight = turn.turns.isOdd ? flat.width : flat.height;
    final paper = Uint8List(upright.length * 4);
    for (var i = 0, j = 0; i < upright.length; i++, j += 4) {
      paper[j] = upright[i];
      paper[j + 1] = upright[i];
      paper[j + 2] = upright[i];
      paper[j + 3] = 255;
    }
    final photo = Uint8List(w * h * 4);
    for (var i = 0, j = 0, k = 0; i < w * h; i++, j += 3, k += 4) {
      photo[k] = small.rgb[j];
      photo[k + 1] = small.rgb[j + 1];
      photo[k + 2] = small.rgb[j + 2];
      photo[k + 3] = 255;
    }
    return ScanPreview(
      quad: quad,
      turns: turn.turns,
      photo: RawPixels(rgba: photo, width: w, height: h),
      paper: RawPixels(rgba: paper, width: paperWidth, height: paperHeight),
    );
  }

  /// 把亮度图 [luma]（[width]×[height]）里 [corners]（像素）围成的纸矫正成长边不超过
  /// [longSide] 的灰度图，并加上文稿滤镜（纸白字黑）。纸的宽高比是 [size] 的。
  /// 四个角塌了、算不出变换时返回 null。
  static ({Uint8List plane, int width, int height})? _flatPlane(
    Uint8List luma,
    int width,
    int height,
    List<Offset> corners,
    Size size,
    int longSide,
  ) {
    final shrink = math.min(1.0, longSide / math.max(size.width, size.height));
    final outWidth = (size.width * shrink).round().clamp(32, longSide);
    final outHeight = (size.height * shrink).round().clamp(32, longSide);
    final flat = FastWarp.warp(
      luma,
      width,
      height,
      1,
      corners,
      outWidth,
      outHeight,
    );
    if (flat == null) return null;
    return (
      plane: const DocumentFilter().grayPlaneOfLuma(flat, outWidth, outHeight),
      width: outWidth,
      height: outHeight,
    );
  }

  /// 解码好的照片当一帧用：交给取样器缩小。
  static CameraFrame _frameOf(img.Image image) => CameraFrame(
    format: FrameFormat.rgb888,
    width: image.width,
    height: image.height,
    planes: [
      FramePlane(
        image.getBytes(order: img.ChannelOrder.rgb),
        bytesPerRow: image.width * 3,
      ),
    ],
  );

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
    bool orient,
    int? turns,
  ) {
    final source = img.decodeJpg(bytes)!;
    final w = source.width;
    final h = source.height;
    final p = [
      for (final c in quad.corners) Offset(c.dx * w, c.dy * h),
    ];

    // 宽高比按透视算出纸张真实的比例，分辨率按较长的那组对边，尽量不丢细节
    final size = Perspective.outputSize(
      p,
      width: w.toDouble(),
      height: h.toDouble(),
      focalLength: focalLength,
    );
    final rgb = source.getBytes(order: img.ChannelOrder.rgb);

    // 整页转正：先在小图上按字判断，再让矫正直接输出转好的（把四个角轮换一下、宽高互换），
    // 不用再转一遍图
    var quarter = (turns ?? 0) % 4;
    if (turns == null && orient) {
      final flat = _flatPlane(
        DocumentFilter.lumaPlane(rgb, w, h),
        w,
        h,
        p,
        size,
        orientationSide,
      );
      if (flat != null) {
        quarter = PageOrientation.analyze(
          flat.plane,
          flat.width,
          flat.height,
        ).turns;
      }
    }
    final fit = math.min(1.0, uploadMaxSide / math.max(size.width, size.height));
    var outWidth = (size.width * fit).round().clamp(32, uploadMaxSide);
    var outHeight = (size.height * fit).round().clamp(32, uploadMaxSide);
    if (quarter.isOdd) (outWidth, outHeight) = (outHeight, outWidth);
    final corners = [for (var j = 0; j < 4; j++) p[(j - quarter + 4) % 4]];

    // 取样点超出图的边缘时贴着边缘取（整张图当四边形时角在 (w, h)，不会读到图外、出黑线）
    // 四个角塌了、算不出变换时，当整张图
    final rectified =
        FastWarp.warp(rgb, w, h, 3, corners, outWidth, outHeight) ??
        FastWarp.warp(
          rgb,
          w,
          h,
          3,
          [
            Offset.zero,
            Offset(w.toDouble(), 0),
            Offset(w.toDouble(), h.toDouble()),
            Offset(0, h.toDouble()),
          ],
          outWidth,
          outHeight,
        )!;
    final image = img.Image.fromBytes(
      width: outWidth,
      height: outHeight,
      bytes: rectified.buffer,
      numChannels: 3,
    );

    final quality = measureQuality(image);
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
      turns: quarter,
    );
  }

  /// 清晰度用拉普拉斯方差衡量（边缘越锐利方差越大），亮度用平均灰度。
  static ImageQuality measureQuality(img.Image image) {
    final small = FrameSampler.sample(
      _frameOf(image),
      quarterTurns: 0,
      longSide: 800,
    )!;
    final w = small.width;
    final h = small.height;
    final luminance = DocumentFilter.lumaPlane(small.rgb, w, h);
    var sum = 0;
    for (var i = 0; i < luminance.length; i++) {
      sum += luminance[i];
    }
    final mean = sum / (w * h);

    var lapSum = 0;
    var lapSquares = 0;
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

  /// 长边缩到 [maxSide] 以内（不放大）。面积平均，和 `copyResize(average)` 的效果一样，
  /// 但直接在字节上做，12 MP 的照片从 600 毫秒降到几十毫秒。
  static img.Image _limit(img.Image image, int maxSide) {
    if (math.max(image.width, image.height) <= maxSide) return image;
    final small = FrameSampler.sample(
      _frameOf(image),
      quarterTurns: 0,
      longSide: maxSide,
    )!;
    return img.Image.fromBytes(
      width: small.width,
      height: small.height,
      bytes: small.rgb.buffer,
      numChannels: 3,
    );
  }
}

final imagePipelineProvider = Provider<ImagePipeline>(
  (ref) => const ImagePipeline(),
);
