import 'dart:isolate';

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart' show TargetPlatform;
import 'package:flutter/services.dart' show DeviceOrientation;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image/image.dart' as img;

import '../domain/capture_models.dart';
import 'document_detector.dart';
import 'frame_sampler.dart';

/// 相机预览里实时找纸张（capture.md「实时找边」）：在后台 isolate 里把预览帧缩成
/// 长边 256 的小图、找边。和拍照后找边是同一个算法，只是图小、快；找不到就是找不到，
/// 不退回"找亮区"（那个方法没有打分，没把握时也会给结果，预览里会乱框）。
class LiveDocumentDetector {
  const LiveDocumentDetector();

  static const int workingSize = 256;

  /// [quarterTurns]：帧要顺时针转几个 90° 才和屏幕上的预览方向一致。
  /// 这一帧的数据和格式对不上时返回 null；没找到纸时 [LiveDetection.quad] 为 null。
  Future<LiveDetection?> detect(
    CameraFrame frame, {
    required int quarterTurns,
  }) => _detectInBackground(frame, quarterTurns);

  // 单独一个函数：送进 isolate 的闭包只带着这一帧，不会带上别的东西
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
    final quad = const DocumentDetector(
      workingSize: workingSize,
      brightRegionFallback: false,
    ).detect(image);
    return LiveDetection(quad, aspectRatio: small.aspectRatio);
  }

  /// 预览帧要顺时针转几个 90° 才和屏幕上的预览方向一致；不支持时返回 null。
  ///
  /// - iOS：相机插件已经按界面方向转好（预览和取帧是同一路画面），不用转
  /// - 安卓：帧是传感器方向。后置摄像头要转 (传感器方向 − 界面相对自然方向转过的角度)，
  ///   这是安卓文档里摆正预览的公式。前置摄像头的预览是镜像的，对不上，不支持
  ///
  /// 界面转过的角度要从界面方向（[orientation]，相机插件报告的，和预览用的同一个）
  /// 推出来，推法取决于设备的自然方向：手机、这台华为平板竖着是自然方向，很多安卓平板
  /// 横着是。后置摄像头的传感器沿设备长边装，所以传感器方向是 90° / 270° 的设备，
  /// 自然方向是竖的。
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

  /// 相机插件的帧转成 [CameraFrame]；不认识的格式返回 null。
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

/// 一帧的检测结果。
class LiveDetection {
  const LiveDetection(this.quad, {required this.aspectRatio});

  /// 纸张四角（按转正后的帧归一化）；没找到时为 null。
  final Quad? quad;

  /// 转正后的帧的宽高比。
  final double aspectRatio;
}

final liveDocumentDetectorProvider = Provider<LiveDocumentDetector>(
  (ref) => const LiveDocumentDetector(),
);
