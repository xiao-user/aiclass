import 'dart:io';
import 'dart:math' as math;

import 'package:aiclass_pad/features/capture/data/live_document_detector.dart';
import 'package:camera/camera.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

import 'camera_frames.dart';

/// 相机预览里实时找边（capture.md「实时找边」）。
void main() {
  group('预览帧要转几次才和屏幕上的预览一致', () {
    int? turns(
      int sensor,
      DeviceOrientation orientation, {
      TargetPlatform platform = TargetPlatform.android,
      CameraLensDirection lens = CameraLensDirection.back,
    }) => LiveDocumentDetector.quarterTurns(
      platform: platform,
      camera: CameraDescription(
        name: '0',
        lensDirection: lens,
        sensorOrientation: sensor,
      ),
      orientation: orientation,
    );

    test('自然方向是竖的设备（手机、华为 BZT3，传感器 90°）', () {
      expect(turns(90, DeviceOrientation.portraitUp), 1);
      expect(turns(90, DeviceOrientation.landscapeLeft), 0);
      expect(turns(90, DeviceOrientation.portraitDown), 3);
      // 华为平板横着、充电口在左（ROTATION_270）
      expect(turns(90, DeviceOrientation.landscapeRight), 2);
      expect(turns(270, DeviceOrientation.portraitUp), 3);
    });

    test('自然方向是横的平板（传感器 0°）', () {
      expect(turns(0, DeviceOrientation.landscapeLeft), 0);
      expect(turns(0, DeviceOrientation.portraitUp), 3);
      expect(turns(0, DeviceOrientation.landscapeRight), 2);
      expect(turns(0, DeviceOrientation.portraitDown), 1);
    });

    test('iOS 已经转好；安卓前置摄像头（预览是镜像）和其他平台不支持', () {
      expect(
        turns(
          90,
          DeviceOrientation.landscapeRight,
          platform: TargetPlatform.iOS,
        ),
        0,
      );
      expect(
        turns(
          270,
          DeviceOrientation.portraitUp,
          lens: CameraLensDirection.front,
        ),
        isNull,
      );
      expect(
        turns(0, DeviceOrientation.portraitUp, platform: TargetPlatform.linux),
        isNull,
      );
    });
  });

  group('真机照片做成相机帧，各个方向都能找准（偏差 < 5%）', () {
    const detector = LiveDocumentDetector();
    // 纸张四角的真实位置（同 document_detector_test）；叠放时两个位置都算对
    const truth = {
      'white_desk_stack': [
        [Offset(0.382, 0.192)],
        [Offset(0.640, 0.188)],
        [Offset(0.643, 0.817), Offset(0.641, 0.854)],
        [Offset(0.346, 0.794), Offset(0.316, 0.827)],
      ],
      'white_desk_edge': [
        [Offset(0.388, 0.279)],
        [Offset(0.596, 0.257)],
        [Offset(0.640, 0.712), Offset(0.610, 0.690)],
        [Offset(0.354, 0.736), Offset(0.352, 0.713)],
      ],
      'white_desk_oblique': [
        [Offset(0.356, 0.152)],
        [Offset(0.664, 0.134)],
        [Offset(0.719, 0.835)],
        [Offset(0.198, 0.792)],
      ],
      'dark_background_sideways': [
        [Offset(0.099, 0.323)],
        [Offset(0.989, 0.300)],
        [Offset(0.955, 0.723)],
        [Offset(0.076, 0.660)],
      ],
    };

    for (final MapEntry(key: name, value: corners) in truth.entries) {
      test(name, () async {
        final upright = img.decodeJpg(
          File('test/fixtures/paper/$name.jpg').readAsBytesSync(),
        )!;
        for (final turns in [0, 1, 2, 3]) {
          final result = await detector.detect(
            yuv420Frame(sensorFrame(upright, turns)),
            quarterTurns: turns,
          );
          expect(result, isNotNull);
          expect(
            result!.aspectRatio,
            closeTo(upright.width / upright.height, 0.02),
          );
          final quad = result.quad;
          expect(quad, isNotNull, reason: '转 ${turns * 90}° 时没找到');
          for (var i = 0; i < 4; i++) {
            final actual = quad!.corners[i];
            final error = corners[i]
                .map(
                  (t) => math.max(
                    (actual.dx - t.dx).abs(),
                    (actual.dy - t.dy).abs(),
                  ),
                )
                .reduce(math.min);
            expect(
              error,
              lessThan(0.05),
              reason: '转 ${turns * 90}° 时第 ${i + 1} 个角：$actual',
            );
          }
        }
      });
    }
  });

  test('没有纸：不乱框', () async {
    final upright = img.decodeJpg(
      File('test/fixtures/paper/white_desk_stack.jpg').readAsBytesSync(),
    )!;
    // 照片右边三分之一：只有电脑键盘和触控板
    final laptop = img.copyCrop(
      upright,
      x: upright.width * 2 ~/ 3,
      y: 0,
      width: upright.width ~/ 3,
      height: upright.height,
    );
    final result = await const LiveDocumentDetector().detect(
      yuv420Frame(laptop),
      quarterTurns: 0,
    );
    expect(result, isNotNull);
    expect(result!.quad, isNull);
  });
}
