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

class ImagePipeline {
  const ImagePipeline();

  static const int previewMaxSide = 1920;
  static const int uploadMaxSide = 3000;
  static const int uploadJpegQuality = 92;

  static const int scanPhotoMaxSide = 1920;
  static const int scanPaperMaxSide = 1100;

  static const int orientationSide = 1100;

  static const double blurThreshold = 60;
  static const double darkThreshold = 70;
  static const double overexposedThreshold = 235;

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
      focalLength: image.focalLength,
    );
  }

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

  Future<ScanPreview?> scanPreview(
    Uint8List raw,
    LiveDocument? document, {
    bool detectFallback = false,
  }) => Isolate.run(() => _scanPreview(raw, document, detectFallback));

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
    final quad = fits
        ? document!.quad
        : const DocumentDetector().detect(oriented) ??
              Quad.inset(horizontal: 0, vertical: 0);

    final small = FrameSampler.sample(
      _frameOf(oriented),
      quarterTurns: 0,
      longSide: scanPhotoMaxSide,
    )!;
    final focal = _focalLength(decoded, oriented);
    return _preview(
      small,
      quad,
      focalLength: focal == null ? null : focal * small.width / oriented.width,
    );
  }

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

  static const int _exifFocal35mm = 0xA405;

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

  Future<Uint8List> cropRegion(Uint8List page, Rect region) =>
      Isolate.run(() => _cropRegion(page, region));

  static Uint8List _cropRegion(Uint8List bytes, Rect region) {
    final page = img.decodeImage(bytes);
    if (page == null) {
      throw const UnknownException('unsupported image format');
    }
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
