import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import '../../../shared/domain/problem.dart';

class Quad {
  const Quad(this.topLeft, this.topRight, this.bottomRight, this.bottomLeft);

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

  List<Offset> get corners => [topLeft, topRight, bottomRight, bottomLeft];

  Quad withCorner(int index, Offset value) {
    final clamped = Offset(value.dx.clamp(0.0, 1.0), value.dy.clamp(0.0, 1.0));
    final c = corners..[index] = clamped;
    return Quad(c[0], c[1], c[2], c[3]);
  }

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

class LiveDocument {
  const LiveDocument(this.quad, {required this.aspectRatio});

  final Quad quad;

  final double aspectRatio;

  bool fits(double photoAspectRatio) =>
      (aspectRatio - photoAspectRatio).abs() <= 0.02 * photoAspectRatio;

  bool get complete => completeWithin(_whole);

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

  final Uint8List bytes;
  final int width;
  final int height;

  final PreparedImageSource source;
  final int sourceWidth;
  final int sourceHeight;

  final int rotation;

  final double? focalLength;

  final Quad? document;

  final int? detectMilliseconds;

  double get aspectRatio => width / height;
}

abstract interface class PreparedImageSource {
  void dispose();
}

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

class ScanPreview {
  const ScanPreview({
    required this.photo,
    required this.paper,
    required this.quad,
    this.turns = 0,
  });

  final int turns;

  final Quad quad;

  final RawPixels photo;

  final RawPixels paper;
}

class ProcessedImage {
  const ProcessedImage({
    required this.bytes,
    required this.width,
    required this.height,
    required this.quality,
    this.displayBytes,
    this.turns = 0,
  });

  final int turns;

  final Uint8List bytes;

  final Uint8List? displayBytes;
  final int width;
  final int height;
  final ImageQuality quality;
}

class ImageQuality {
  const ImageQuality({
    required this.sharpness,
    required this.brightness,
    required this.isBlurry,
    required this.isDark,
    required this.isOverexposed,
  });

  final double sharpness;

  final double brightness;
  final bool isBlurry;
  final bool isDark;
  final bool isOverexposed;

  bool get acceptable => !isBlurry && !isDark && !isOverexposed;
}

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

  final String? label;

  final String? section;

  final Rect? region;

  final double confidence;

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

class RecognizedPage {
  const RecognizedPage({
    required this.bytes,
    required this.width,
    required this.height,
    this.displayBytes,
  });

  final Uint8List bytes;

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

enum CaptureMode { single, page }
