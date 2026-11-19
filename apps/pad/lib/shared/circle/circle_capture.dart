import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:native_ink/native_ink.dart';

import '../../design_system/tokens/palette.dart';

import 'circle_selection.dart';

final circleSnapshotProvider =
    Provider<Future<ui.Image> Function(RenderRepaintBoundary)>(
      (ref) => CircleCapture.snapshot,
    );

const _androidCaptureVerified = bool.fromEnvironment('CIRCLE_ANDROID_CAPTURE');

final circleAndroidCaptureProvider = Provider<bool>(
  (ref) => _androidCaptureVerified,
);

final circleCaptureAvailableProvider = FutureProvider<bool>((ref) async {
  final android = defaultTargetPlatform == TargetPlatform.android;
  final allowed = ref.watch(circleAndroidCaptureProvider);
  if (android && !allowed && await NativeInkView.isAvailable()) return false;
  return NativeInkView.canCaptureWindow();
});

class CircleCapture {
  static Future<ui.Image> snapshot(RenderRepaintBoundary boundary) async {
    final native = await NativeInkView.captureWindow();
    if (native != null) {
      final codec = await ui.instantiateImageCodec(native);
      try {
        return (await codec.getNextFrame()).image;
      } finally {
        codec.dispose();
      }
    }
    return boundary.toImage(pixelRatio: 2);
  }

  static Future<Uint8List> crop(
    ui.Image image,
    CircleSelection selection,
    ui.Size viewport,
  ) async {
    final rect = selection.bounds;
    final scale = (1400 / rect.longestSide).clamp(0.0, 2.0);
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    canvas.drawColor(AppPalette.paperWhite, ui.BlendMode.src);
    canvas.scale(scale);
    canvas.translate(-rect.left, -rect.top);
    canvas.clipPath(selection.path);
    canvas.drawImageRect(
      image,
      ui.Offset.zero & ui.Size(image.width.toDouble(), image.height.toDouble()),
      ui.Offset.zero & viewport,
      ui.Paint()..filterQuality = ui.FilterQuality.high,
    );
    final picture = recorder.endRecording();
    final cropped = await picture.toImage(
      (rect.width * scale).ceil(),
      (rect.height * scale).ceil(),
    );
    picture.dispose();
    try {
      final bytes = (await cropped.toByteData(format: ui.ImageByteFormat.png))!
          .buffer
          .asUint8List();
      if (bytes.length > 2_000_000) {
        throw StateError('selection image too large');
      }
      return bytes;
    } finally {
      cropped.dispose();
    }
  }
}
