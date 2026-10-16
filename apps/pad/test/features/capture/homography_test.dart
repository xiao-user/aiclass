import 'package:aiclass_pad/features/capture/domain/homography.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// 自动扫描的"摆正"动画用的射影变换（capture.md「自动扫描」）。
void main() {
  // 一张从左上方斜着看过去的纸：右边比左边短（透视）。
  const tilted = [
    Offset(120, 80),
    Offset(520, 140),
    Offset(500, 380),
    Offset(100, 400),
  ];
  const flat = [Offset(0, 0), Offset(400, 0), Offset(400, 300), Offset(0, 300)];

  void expectNear(Offset a, Offset b, {double tolerance = 1e-6}) {
    expect(a.dx, closeTo(b.dx, tolerance));
    expect(a.dy, closeTo(b.dy, tolerance));
  }

  test('四个角正好映射到目标的四个角', () {
    final h = Homography.fromQuads(tilted, flat)!;
    for (var i = 0; i < 4; i++) {
      expectNear(h.map(tilted[i]), flat[i]);
    }
  });

  test('反过来映射回去', () {
    final h = Homography.fromQuads(tilted, flat)!;
    final back = h.inverse()!;
    for (var i = 0; i < 4; i++) {
      expectNear(back.map(flat[i]), tilted[i]);
    }
    for (final p in const [
      Offset(10, 20),
      Offset(200, 150),
      Offset(390, 290),
    ]) {
      expectNear(back.map(h.map(p)), p);
    }
  });

  test('透视：矩形中心映射到歪四边形两条对角线的交点，不是四个角的平均', () {
    final h = Homography.fromQuads(flat, tilted)!;
    final center = h.map(const Offset(200, 150));
    // 对角线（120,80）-（500,380）和（520,140）-（100,400）的交点
    final diagonal = _intersect(tilted[0], tilted[2], tilted[1], tilted[3]);
    expectNear(center, diagonal);
    final average = (tilted[0] + tilted[1] + tilted[2] + tilted[3]) / 4;
    expect((center - average).distance, greaterThan(1));
  });

  test('平行四边形走仿射分支，矩形放大时中心还是中心', () {
    final h = Homography.fromQuads(flat, const [
      Offset(0, 0),
      Offset(800, 0),
      Offset(800, 600),
      Offset(0, 600),
    ])!;
    expectNear(h.map(const Offset(200, 150)), const Offset(400, 300));
  });

  test('两个四边形一样，就是恒等变换', () {
    final h = Homography.fromQuads(tilted, tilted)!;
    for (final p in const [Offset(0, 0), Offset(300, 200), Offset(999, 1)]) {
      expectNear(h.map(p), p);
    }
  });

  test('四边形塌了（三个角在一条线上）算不出来', () {
    const collapsed = [
      Offset(0, 0),
      Offset(100, 0),
      Offset(200, 0),
      Offset(0, 0),
    ];
    expect(Homography.fromQuads(collapsed, flat), isNull);
    expect(Homography.fromQuads(flat, collapsed), isNull);
  });

  test('coefficients 是九个数（按行，右下角是 1）：照着算和 map 一样（大量像素逐个映射时用）', () {
    final h = Homography.fromQuads(tilted, flat)!;
    final k = h.coefficients;
    expect(k, hasLength(9));
    expect(k[8], closeTo(1, 1e-12));
    for (final p in const [
      Offset(130, 90),
      Offset(300, 250),
      Offset(510, 370),
    ]) {
      final w = k[6] * p.dx + k[7] * p.dy + k[8];
      expectNear(
        Offset(
          (k[0] * p.dx + k[1] * p.dy + k[2]) / w,
          (k[3] * p.dx + k[4] * p.dy + k[5]) / w,
        ),
        h.map(p),
      );
    }
  });

  test('toMatrix4 交给 Canvas 用：按这个矩阵变换（含透视除法）得到同样的点', () {
    final h = Homography.fromQuads(tilted, flat)!;
    final matrix = Matrix4.fromFloat64List(h.toMatrix4());
    for (final p in const [
      Offset(120, 80),
      Offset(300, 250),
      Offset(500, 380),
    ]) {
      expectNear(MatrixUtils.transformPoint(matrix, p), h.map(p));
    }
  });
}

Offset _intersect(Offset a, Offset b, Offset c, Offset d) {
  final r = b - a;
  final s = d - c;
  final denominator = r.dx * s.dy - r.dy * s.dx;
  final t = ((c.dx - a.dx) * s.dy - (c.dy - a.dy) * s.dx) / denominator;
  return a + r * t;
}
