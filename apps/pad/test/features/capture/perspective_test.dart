import 'dart:math' as math;

import 'package:aiclass_pad/features/capture/domain/perspective.dart';
import 'package:flutter_test/flutter_test.dart';

const _width = 1920.0;
const _height = 1080.0;

/// 把 [w]×[h] 的纸放到相机前：先绕 x 轴（前倾）、再绕 y 轴、z 轴转（度），离相机
/// [distance]，按焦距 [f]（像素）拍到 1920×1080 的照片上，返回左上、右上、右下、左下。
List<Offset> _photograph(
  double w,
  double h, {
  double rx = 0,
  double ry = 0,
  double rz = 0,
  double f = 1300,
  double distance = 700,
}) {
  final (ax, ay, az) = (
    rx * math.pi / 180,
    ry * math.pi / 180,
    rz * math.pi / 180,
  );
  return [
    for (final (x, y) in [
      (-w / 2, -h / 2),
      (w / 2, -h / 2),
      (w / 2, h / 2),
      (-w / 2, h / 2),
    ])
      () {
        // 绕 x 轴
        var px = x, py = y * math.cos(ax), pz = y * math.sin(ax);
        // 绕 y 轴
        final qx = px * math.cos(ay) + pz * math.sin(ay);
        final qz = -px * math.sin(ay) + pz * math.cos(ay);
        px = qx;
        pz = qz;
        // 绕 z 轴
        final rx2 = px * math.cos(az) - py * math.sin(az);
        final ry2 = px * math.sin(az) + py * math.cos(az);
        final z = pz + distance;
        return Offset(f * rx2 / z + _width / 2, f * ry2 / z + _height / 2);
      }(),
  ];
}

double _ratio(List<Offset> corners, {double? focalLength}) =>
    Perspective.aspectRatio(
      corners,
      width: _width,
      height: _height,
      focalLength: focalLength,
    );

/// 照片里量出来的宽高比（以前的算法）。
double _measured(List<Offset> c) =>
    math.max((c[1] - c[0]).distance, (c[2] - c[3]).distance) /
    math.max((c[3] - c[0]).distance, (c[2] - c[1]).distance);

void main() {
  // A4 竖版、8 开试卷横放、两页摊开的练习册
  const papers = {
    'A4': (210.0, 297.0),
    '8 开试卷': (390.0, 270.0),
    '两页摊开': (420.0, 297.0),
  };

  test('正对着拍：就是量出来的宽高比', () {
    for (final (w, h) in papers.values) {
      expect(_ratio(_photograph(w, h)), closeTo(w / h, 1e-6));
    }
  });

  test('两个方向都斜着拍：不知道焦距也能算准（误差 1% 以内）', () {
    for (final MapEntry(key: name, value: (w, h)) in papers.entries) {
      for (final (rx, ry, rz) in [
        (45.0, 10.0, -10.0),
        (20.0, 35.0, 15.0),
        (35.0, -20.0, 5.0),
      ]) {
        final corners = _photograph(w, h, rx: rx, ry: ry, rz: rz);
        expect(
          _ratio(corners),
          closeTo(w / h, 0.01 * w / h),
          reason: '$name ($rx, $ry, $rz)',
        );
      }
    }
  });

  test('只朝一个方向斜（平板前倾）：用照片里的焦距算准；焦距差 15% 时，前倾 30° 以内差 5% 以内', () {
    for (final tilt in [20.0, 30.0, 45.0]) {
      final corners = _photograph(210, 297, rx: tilt);
      const truth = 210 / 297;
      // 以前直接量：前倾 45° 时量出 1.1，竖版成了横版
      expect(_measured(corners), greaterThan(truth * 1.1));
      expect(_ratio(corners, focalLength: 1300), closeTo(truth, 0.005));
      final allowed = tilt <= 30 ? 0.05 : 0.1;
      for (final f in [1300 * 0.85, 1300 * 1.15]) {
        expect(
          _ratio(corners, focalLength: f),
          closeTo(truth, allowed * truth),
          reason: '前倾 $tilt°，焦距 $f',
        );
      }
      // 没有焦距时用常见值，比直接量准得多
      expect(
        (_ratio(corners) - truth).abs(),
        lessThan((_measured(corners) - truth).abs()),
      );
    }
  });

  test('四个角差几个像素（纸不平、找边误差）时反算的焦距不可信：不用它，比例不会被带偏', () {
    // 常见焦距的相机斜着拍 A4，右上角偏 6 像素（1920 宽的图上 0.3%）：反算出的焦距是常见值的
    // 0.7 倍或 1.8 倍。以前常见值的一半到两倍都用，算出 0.48（又窄又长）或 0.82（又宽又扁）
    final typical = Perspective.focalLengthFromExif(
      Perspective.typicalEquivalentFocal,
      1920,
    );
    final corners = _photograph(210, 297, rx: 50, ry: 4, rz: 5, f: typical);
    for (final shift in [const Offset(-6, 6), const Offset(6, -6)]) {
      final moved = [...corners]..[1] = corners[1] + shift;
      expect(
        _ratio(moved),
        closeTo(210 / 297, 0.03 * 210 / 297),
        reason: '右上角偏 $shift',
      );
    }
  });

  test('输出尺寸：按真实宽高比，较长的那组对边不缩短', () {
    final corners = _photograph(210, 297, rx: 45, ry: 10, rz: -10);
    final size = Perspective.outputSize(
      corners,
      width: _width,
      height: _height,
    );
    expect(size.width / size.height, closeTo(210 / 297, 0.01));
    final across = math.max(
      (corners[1] - corners[0]).distance,
      (corners[2] - corners[3]).distance,
    );
    final down = math.max(
      (corners[3] - corners[0]).distance,
      (corners[2] - corners[1]).distance,
    );
    expect(size.width, greaterThanOrEqualTo(across - 1e-6));
    expect(size.height, greaterThanOrEqualTo(down - 1e-6));
  });

  test('四个角不像一个矩形拍出来的（退化、只框了一部分）：退回按边长量', () {
    const flat = [
      Offset(100, 100),
      Offset(500, 100),
      Offset(900, 100),
      Offset(100, 100.0001),
    ];
    expect(_ratio(flat).isFinite, isTrue);
    // 整张照片（手写提问、没找到纸时）：就是照片的宽高比
    const full = [
      Offset(0, 0),
      Offset(_width, 0),
      Offset(_width, _height),
      Offset(0, _height),
    ];
    expect(_ratio(full), closeTo(_width / _height, 1e-9));
  });

  test('等效焦距换算像素焦距：按 4:3 画幅对角线', () {
    // 华为 BZT3：等效 24 mm，1920 宽的照片约 1331 像素
    expect(Perspective.focalLengthFromExif(24, 1920), closeTo(1331, 1));
  });
}
