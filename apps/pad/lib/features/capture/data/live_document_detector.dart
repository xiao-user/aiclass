import 'dart:isolate';

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart' show TargetPlatform;
import 'package:flutter/services.dart' show DeviceOrientation;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image/image.dart' as img;

import '../domain/capture_models.dart';
import 'document_detector.dart';
import 'frame_sampler.dart';

class LiveDocumentDetector {
  const LiveDocumentDetector();

  static const int workingSize = 256;

  Future<LiveDetection?> detect(
    CameraFrame frame, {
    required int quarterTurns,
  }) => _detectInBackground(frame, quarterTurns);

  static Future<LiveDetection?> _detectInBackground(
    CameraFrame frame,
    int quarterTurns,
  ) => Isolate.run(() => _detect(frame, quarterTurns));

  static LiveDetection? _detect(CameraFrame frame, int quarterTurns) {
    final small = FrameSampler.sample(
      frame,
      quarterTurns: quarterTurns,
      longSide: workingSize,
    );
    if (small == null) return null;
    final image = img.Image.fromBytes(
      width: small.width,
      height: small.height,
      bytes: small.rgb.buffer,
      numChannels: 3,
    );
    final quad = const DocumentDetector(workingSize: workingSize).detect(image);
    return LiveDetection(quad, aspectRatio: small.aspectRatio);
  }

  static int? quarterTurns({
    required TargetPlatform platform,
    required CameraDescription camera,
    required DeviceOrientation orientation,
  }) {
    if (platform == TargetPlatform.iOS) return 0;
    if (platform != TargetPlatform.android ||
        camera.lensDirection != CameraLensDirection.back) {
      return null;
    }
    final sensor = camera.sensorOrientation;
    final naturalPortrait = sensor % 180 == 90;
    final displayRotation = switch (orientation) {
      DeviceOrientation.portraitUp => naturalPortrait ? 0 : 90,
      DeviceOrientation.landscapeLeft => naturalPortrait ? 90 : 0,
      DeviceOrientation.portraitDown => naturalPortrait ? 180 : 270,
      DeviceOrientation.landscapeRight => naturalPortrait ? 270 : 180,
    };
    return (sensor - displayRotation + 360) % 360 ~/ 90;
  }

  static CameraFrame? frameOf(CameraImage image) {
    final format = switch (image.format.group) {
      ImageFormatGroup.yuv420 when image.planes.length >= 3 =>
        FrameFormat.yuv420,
      ImageFormatGroup.nv21 => FrameFormat.nv21,
      ImageFormatGroup.bgra8888 => FrameFormat.bgra8888,
      _ => null,
    };
    if (format == null) return null;
    return CameraFrame(
      format: format,
      width: image.width,
      height: image.height,
      planes: [
        for (final plane in image.planes)
          FramePlane(
            plane.bytes,
            bytesPerRow: plane.bytesPerRow,
            bytesPerPixel: plane.bytesPerPixel,
          ),
      ],
    );
  }
}

class LiveDetection {
  const LiveDetection(this.quad, {required this.aspectRatio});

  final Quad? quad;

  final double aspectRatio;
}

final liveDocumentDetectorProvider = Provider<LiveDocumentDetector>(
  (ref) => const LiveDocumentDetector(),
);
