import 'dart:async';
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

  /// 找边和框题的小图上限，正式矫正不经过这张预览。
  static const int previewMaxSide = 1920;
  static const int uploadMaxSide = 3000;
  static const int uploadJpegQuality = 92;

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

  /// 解码、按 EXIF 摆正，保留源像素；另生成找边和框题用的小图。
  ///
  /// [detectDocument]：顺带找出纸张的四个角（整页模式），结果放在 [PreparedImage.document]。
  Future<PreparedImage> prepare(
    Uint8List raw, {
    bool detectDocument = false,
  }) async {
    final worker = await _ImageWorker.start();
    try {
      final preview = await worker.request<_PreparedPreview>(
        _PrepareImage(raw, detectDocument),
      );
      return PreparedImage(
        bytes: preview.bytes,
        width: preview.width,
        height: preview.height,
        source: worker,
        sourceWidth: preview.sourceWidth,
        sourceHeight: preview.sourceHeight,
        document: preview.document,
        detectMilliseconds: preview.detectMilliseconds,
        focalLength: preview.focalLength,
      );
    } catch (_) {
      worker.dispose();
      rethrow;
    }
  }

  Future<PreparedImage> rotateClockwise(PreparedImage image) async {
    final worker = image.source as _ImageWorker;
    final rotation = (image.rotation + 1) % 4;
    final preview = await worker.request<_RotatedPreview>(
      _RotateImage(rotation),
    );
    return PreparedImage(
      bytes: preview.bytes,
      width: preview.width,
      height: preview.height,
      source: worker,
      sourceWidth: image.sourceWidth,
      sourceHeight: image.sourceHeight,
      rotation: rotation,
      document: image.document?.rotatedClockwise(),
      detectMilliseconds: image.detectMilliseconds,
      // 转 90° 焦距不变（预览的长边还是那么长）。
      focalLength: image.focalLength,
    );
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
  }) => (image.source as _ImageWorker).request<ProcessedImage>(
    _ProcessImage(quad, image.rotation, enhance, filterDisplay, orient, turns),
  );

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
    final p = [for (final c in quad.corners) Offset(c.dx * w, c.dy * h)];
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

  static ({_ImageSource source, _PreparedPreview preview}) _prepare(
    Uint8List raw,
    bool detectDocument,
  ) {
    final decoded = img.decodeImage(raw);
    if (decoded == null) {
      throw const UnknownException('unsupported image format');
    }
    final oriented = img.bakeOrientation(decoded);
    final rgb = _rgb8(oriented);
    final preview = _sourcePreview(rgb, oriented.width, oriented.height);
    final focalLength = _focalLength(decoded, preview);
    Quad? document;
    int? detectMilliseconds;
    if (detectDocument) {
      final watch = Stopwatch()..start();
      document = const DocumentDetector().detect(preview);
      detectMilliseconds = watch.elapsedMilliseconds;
    }
    return (
      source: _ImageSource(
        rgb,
        oriented.width,
        oriented.height,
        preview,
        _focalLength(decoded, oriented),
      ),
      preview: _PreparedPreview(
        img.encodeJpg(preview, quality: 92),
        preview.width,
        preview.height,
        oriented.width,
        oriented.height,
        document,
        detectMilliseconds,
        focalLength,
      ),
    );
  }

  /// 存储格式统一成不带调色板的 RGB8；透明的题目图先合到白色纸面再丢掉 alpha。
  static Uint8List _rgb8(img.Image image) {
    if (!image.hasPalette &&
        image.format == img.Format.uint8 &&
        image.numChannels == 3) {
      return image.getBytes(order: img.ChannelOrder.rgb);
    }
    final normalized = image.convert(
      format: img.Format.uint8,
      numChannels: image.hasAlpha ? 4 : 3,
      noAnimation: true,
    );
    if (!normalized.hasAlpha) {
      return normalized.getBytes(order: img.ChannelOrder.rgb);
    }
    final rgba = normalized.getBytes(order: img.ChannelOrder.rgba);
    final rgb = Uint8List(image.width * image.height * 3);
    for (var i = 0, j = 0; i < rgba.length; i += 4, j += 3) {
      final alpha = rgba[i + 3];
      final white = 255 * (255 - alpha);
      rgb[j] = (rgba[i] * alpha + white + 127) ~/ 255;
      rgb[j + 1] = (rgba[i + 1] * alpha + white + 127) ~/ 255;
      rgb[j + 2] = (rgba[i + 2] * alpha + white + 127) ~/ 255;
    }
    return rgb;
  }

  /// 只给预览缩一次图；后续旋转从这份小图像素生成，不再扫描整张源图。
  static img.Image _sourcePreview(Uint8List rgb, int width, int height) {
    final small = FrameSampler.sample(
      CameraFrame(
        format: FrameFormat.rgb888,
        width: width,
        height: height,
        planes: [FramePlane(rgb, bytesPerRow: width * 3)],
      ),
      quarterTurns: 0,
      longSide: previewMaxSide,
    )!;
    return img.Image.fromBytes(
      width: small.width,
      height: small.height,
      bytes: small.rgb.buffer,
      numChannels: 3,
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

  static ProcessedImage _process(_ImageSource source, _ProcessImage request) {
    final quad = request.quad;
    final enhance = request.enhance;
    final filterDisplay = request.filterDisplay;
    final orient = request.orient;
    final turns = request.turns;
    final sourceWidth = source.width;
    final sourceHeight = source.height;
    final rotation = request.rotation % 4;
    final w = rotation.isOdd ? sourceHeight : sourceWidth;
    final h = rotation.isOdd ? sourceWidth : sourceHeight;
    final p = [for (final c in quad.corners) Offset(c.dx * w, c.dy * h)];
    final focalLength = source.focalLength;

    // 宽高比按透视算出纸张真实的比例，分辨率按较长的那组对边，尽量不丢细节
    final size = Perspective.outputSize(
      p,
      width: w.toDouble(),
      height: h.toDouble(),
      focalLength: focalLength,
    );
    final rgb = source.rgb;
    final sourceCorners = [
      for (final c in p) _sourcePoint(c, rotation, sourceWidth, sourceHeight),
    ];

    // 整页转正：先在小图上按字判断，再让矫正直接输出转好的（把四个角轮换一下、宽高互换），
    // 不用再转一遍图。手动旋转只映射坐标，不复制整张源图。
    var quarter = (turns ?? 0) % 4;
    if (turns == null && orient) {
      final preview = source.preview;
      final scale = math.max(preview.width, preview.height) / math.max(w, h);
      final flat = _flatPlane(
        source.previewLuma,
        preview.width,
        preview.height,
        [for (final c in sourceCorners) c * scale],
        Size(size.width * scale, size.height * scale),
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
    final fit = math.min(
      1.0,
      uploadMaxSide / math.max(size.width, size.height),
    );
    var outWidth = (size.width * fit).round().clamp(32, uploadMaxSide);
    var outHeight = (size.height * fit).round().clamp(32, uploadMaxSide);
    if (quarter.isOdd) (outWidth, outHeight) = (outHeight, outWidth);
    final corners = [
      for (var j = 0; j < 4; j++) sourceCorners[(j - quarter + 4) % 4],
    ];

    // 取样点超出图的边缘时贴着边缘取（整张图当四边形时角在 (w, h)，不会读到图外、出黑线）
    // 四个角塌了、算不出变换时，当整张图；回退也保留手动旋转与整页转正。
    final whole = [
      for (final c in [
        Offset.zero,
        Offset(w.toDouble(), 0),
        Offset(w.toDouble(), h.toDouble()),
        Offset(0, h.toDouble()),
      ])
        _sourcePoint(c, rotation, sourceWidth, sourceHeight),
    ];
    final rectified =
        FastWarp.warp(
          rgb,
          sourceWidth,
          sourceHeight,
          3,
          corners,
          outWidth,
          outHeight,
          antialias: true,
        ) ??
        FastWarp.warp(
          rgb,
          sourceWidth,
          sourceHeight,
          3,
          [for (var j = 0; j < 4; j++) whole[(j - quarter + 4) % 4]],
          outWidth,
          outHeight,
          antialias: true,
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

  /// 从旋转后的预览坐标回到 EXIF 摆正的源图坐标（用像素边界，不是像素中心）。
  static Offset _sourcePoint(
    Offset point,
    int rotation,
    int width,
    int height,
  ) => switch (rotation) {
    1 => Offset(point.dy, height - point.dx),
    2 => Offset(width - point.dx, height - point.dy),
    3 => Offset(width - point.dy, point.dx),
    _ => point,
  };

  /// 原始矫正图的拍摄质量提示：清晰度用拉普拉斯方差，亮度用平均灰度。
  /// 不把滤镜变白当过曝，也不把这个值当作滤镜 / JPEG 后细笔画保留的证明。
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
}

/// 每次拍题一个所有者：原始 RGB 和无损小图只在这个 isolate 内，重拍时可立即终止。
class _ImageWorker implements PreparedImageSource {
  _ImageWorker(this._isolate, this._commands, this._replies);

  final Isolate _isolate;
  final SendPort _commands;
  final ReceivePort _replies;
  final _pending = <int, Completer<Object>>{};
  var _next = 0;
  var _disposed = false;

  static Future<_ImageWorker> start() async {
    final replies = ReceivePort();
    final ready = Completer<SendPort>();
    _ImageWorker? worker;
    replies.listen((Object? message) {
      if (message is SendPort) {
        ready.complete(message);
        return;
      }
      if (message is _WorkerReply) worker?._complete(message);
    });
    try {
      final isolate = await Isolate.spawn(_runImageWorker, replies.sendPort);
      worker = _ImageWorker(isolate, await ready.future, replies);
      return worker;
    } catch (_) {
      replies.close();
      rethrow;
    }
  }

  Future<T> request<T extends Object>(Object command) {
    if (_disposed) {
      return Future<T>.error(const CancelledException('image source released'));
    }
    final id = _next++;
    final reply = Completer<Object>();
    _pending[id] = reply;
    _commands.send((id, command));
    return reply.future.then((value) => value as T);
  }

  void _complete(_WorkerReply reply) {
    final pending = _pending.remove(reply.id);
    if (pending == null) return;
    final error = reply.error;
    if (error != null) {
      pending.completeError(error, reply.stack);
    } else {
      pending.complete(reply.value!);
    }
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _isolate.kill(priority: Isolate.immediate);
    _replies.close();
    for (final pending in _pending.values) {
      pending.completeError(const CancelledException('image source released'));
    }
    _pending.clear();
  }
}

void _runImageWorker(SendPort replies) {
  final commands = ReceivePort();
  _ImageSource? source;
  replies.send(commands.sendPort);
  commands.listen((Object? message) {
    final (id, request) = message as (int, Object);
    try {
      final Object result;
      if (request is _PrepareImage) {
        final prepared = ImagePipeline._prepare(
          request.raw,
          request.detectDocument,
        );
        source = prepared.source;
        result = prepared.preview;
      } else if (request is _RotateImage) {
        final preview = img.copyRotate(
          source!.preview,
          angle: request.rotation * 90,
        );
        result = _RotatedPreview(
          img.encodeJpg(preview, quality: 92),
          preview.width,
          preview.height,
        );
      } else {
        result = ImagePipeline._process(source!, request as _ProcessImage);
      }
      replies.send(_WorkerReply(id, value: result));
    } catch (error, stack) {
      replies.send(
        _WorkerReply(id, error: AppException.from(error), stack: stack),
      );
    }
  });
}

class _ImageSource {
  _ImageSource(
    this.rgb,
    this.width,
    this.height,
    this.preview,
    this.focalLength,
  );

  final Uint8List rgb;
  final int width;
  final int height;
  final img.Image preview;
  final double? focalLength;
  late final Uint8List previewLuma = DocumentFilter.lumaPlane(
    preview.getBytes(order: img.ChannelOrder.rgb),
    preview.width,
    preview.height,
  );
}

class _PrepareImage {
  const _PrepareImage(this.raw, this.detectDocument);
  final Uint8List raw;
  final bool detectDocument;
}

class _RotateImage {
  const _RotateImage(this.rotation);
  final int rotation;
}

class _ProcessImage {
  const _ProcessImage(
    this.quad,
    this.rotation,
    this.enhance,
    this.filterDisplay,
    this.orient,
    this.turns,
  );
  final Quad quad;
  final int rotation;
  final bool enhance;
  final bool filterDisplay;
  final bool orient;
  final int? turns;
}

class _PreparedPreview {
  const _PreparedPreview(
    this.bytes,
    this.width,
    this.height,
    this.sourceWidth,
    this.sourceHeight,
    this.document,
    this.detectMilliseconds,
    this.focalLength,
  );
  final Uint8List bytes;
  final int width;
  final int height;
  final int sourceWidth;
  final int sourceHeight;
  final Quad? document;
  final int? detectMilliseconds;
  final double? focalLength;
}

class _RotatedPreview {
  const _RotatedPreview(this.bytes, this.width, this.height);
  final Uint8List bytes;
  final int width;
  final int height;
}

class _WorkerReply {
  const _WorkerReply(this.id, {this.value, this.error, this.stack});
  final int id;
  final Object? value;
  final AppException? error;
  final StackTrace? stack;
}

final imagePipelineProvider = Provider<ImagePipeline>(
  (ref) => const ImagePipeline(),
);
