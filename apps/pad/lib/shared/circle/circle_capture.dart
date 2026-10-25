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

/// Android 的窗口快照（PixelCopy）还没有在真机上验证：没有原生笔画布的页面，Flutter 默认画在
/// SurfaceView 里，窗口快照可能拿不到 Flutter 画面，却仍报告成功（docs/product/features/circle-ask.md
/// 「Android 窗口快照尚未在真机验证」）。验证通过前 Android 默认不提供圈选入口；
/// 真机验证时用 `--dart-define=CIRCLE_ANDROID_CAPTURE=true` 构建打开。iOS、桌面和测试不受影响。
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

  /// 保持多边形焦点，圈外白底；输出尺寸受限，释放临时图像。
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
