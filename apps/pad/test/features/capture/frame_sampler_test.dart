import 'dart:typed_data';

import 'package:aiclass_pad/features/capture/data/frame_sampler.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

import 'camera_frames.dart';

/// 预览帧缩成小图、转正（capture.md「实时找边」）。
void main() {
  // 四块颜色：左上红、右上绿、左下蓝、右下白。颜色不取到头，YUV 来回换算不会截断
  const colors = [(200, 60, 60), (60, 180, 80), (70, 90, 200), (240, 240, 235)];
  final upright = img.Image(width: 64, height: 48);
  for (final p in upright) {
    final index = (p.y < 24 ? 0 : 2) + (p.x < 32 ? 0 : 1);
    final (r, g, b) = colors[index];
    p
      ..r = r
      ..g = g
      ..b = b;
  }

  /// 小图上四块颜色的中心是不是对的颜色。
  void expectQuadrants(SmallFrame? small) {
    expect(small, isNotNull);
    expect(small!.width, 32);
    expect(small.height, 24);
    for (final (index, (x, y)) in [
      (8, 6),
      (24, 6),
      (8, 18),
      (24, 18),
    ].indexed) {
      final o = (y * small.width + x) * 3;
      final (r, g, b) = colors[index];
      final actual = [small.rgb[o], small.rgb[o + 1], small.rgb[o + 2]];
      for (final (c, expected) in [r, g, b].indexed) {
        expect(
          actual[c],
          closeTo(expected, 6),
          reason: '第 ${index + 1} 块：$actual',
        );
      }
    }
  }

  for (final turns in [0, 1, 2, 3]) {
    group('传感器方向要转 ${turns * 90}°', () {
      test('安卓 YUV_420_888（行尾有填充，U、V 交错存放）', () {
        expectQuadrants(
          FrameSampler.sample(
            yuv420Frame(sensorFrame(upright, turns)),
            quarterTurns: turns,
            longSide: 32,
          ),
        );
      });

      test('安卓 NV21', () {
        expectQuadrants(
          FrameSampler.sample(
            nv21Frame(sensorFrame(upright, turns)),
            quarterTurns: turns,
            longSide: 32,
          ),
        );
      });

      test('iOS BGRA', () {
        expectQuadrants(
          FrameSampler.sample(
            bgraFrame(sensorFrame(upright, turns)),
            quarterTurns: turns,
            longSide: 32,
          ),
        );
      });

      test('解码好的照片 RGBA（拍下来的照片直接取样，不再转一遍格式）', () {
        expectQuadrants(
          FrameSampler.sample(
            rgbaFrame(sensorFrame(upright, turns)),
            quarterTurns: turns,
            longSide: 32,
          ),
        );
      });

      test('解码好的照片 RGB', () {
        expectQuadrants(
          FrameSampler.sample(
            rgbFrame(sensorFrame(upright, turns)),
            quarterTurns: turns,
            longSide: 32,
          ),
        );
      });
    });
  }

  test('数据比格式要求的短（平面不全、被截断）时返回 null', () {
    final frame = yuv420Frame(upright);
    expect(
      FrameSampler.sample(
        CameraFrame(
          format: FrameFormat.yuv420,
          width: frame.width,
          height: frame.height,
          planes: frame.planes.take(2).toList(),
        ),
        quarterTurns: 0,
        longSide: 32,
      ),
      isNull,
    );
    expect(
      FrameSampler.sample(
        CameraFrame(
          format: FrameFormat.bgra8888,
          width: 64,
          height: 48,
          planes: [FramePlane(Uint8List(100), bytesPerRow: 256)],
        ),
        quarterTurns: 0,
        longSide: 32,
      ),
      isNull,
    );
    for (final format in [FrameFormat.rgba8888, FrameFormat.rgb888]) {
      expect(
        FrameSampler.sample(
          CameraFrame(
            format: format,
            width: 64,
            height: 48,
            planes: [FramePlane(Uint8List(100), bytesPerRow: 256)],
          ),
          quarterTurns: 0,
          longSide: 32,
        ),
        isNull,
        reason: '$format',
      );
    }
  });
}
