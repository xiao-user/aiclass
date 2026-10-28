import 'dart:ui';

import 'package:aiclass_pad/shared/ink/ink_fit.dart';
import 'package:aiclass_pad/shared/ink/ink_models.dart';
import 'package:flutter_test/flutter_test.dart';

/// 草稿纸的笔迹带进「手写提问」画布（docs/product/features/tutor.md「当新题问」）：
/// 放得下原样返回；放不下平移到左上角，太大就等比缩小；只缩小不放大。
void main() {
  const canvas = Size(400, 300);

  InkStroke stroke(
    String id,
    List<(double, double)> points, {
    InkColor color = InkColor.primary,
    double width = 3,
    InkBrush brush = InkBrush.pen,
    List<double>? pressures,
  }) => InkStroke(
    id: id,
    points: [
      for (final (i, (x, y)) in points.indexed)
        InkPoint(x, y, pressures?[i] ?? 0.5),
    ],
    color: color,
    width: width,
    brush: brush,
  );

  /// 所有笔点的外框。
  Rect bounds(List<InkStroke> strokes) {
    final points = [for (final s in strokes) ...s.points];
    return Rect.fromLTRB(
      points.map((p) => p.x).reduce((a, b) => a < b ? a : b),
      points.map((p) => p.y).reduce((a, b) => a < b ? a : b),
      points.map((p) => p.x).reduce((a, b) => a > b ? a : b),
      points.map((p) => p.y).reduce((a, b) => a > b ? a : b),
    );
  }

  test('没有笔迹：原样返回', () {
    final strokes = <InkStroke>[];
    expect(identical(fitStrokesInto(strokes, canvas), strokes), isTrue);
  });

  test('放得下（四周留 16）：原样返回，一个点都不动', () {
    final strokes = [
      stroke('a', [(20, 20), (380, 280)]),
    ];
    expect(identical(fitStrokesInto(strokes, canvas), strokes), isTrue);
  });

  test('正好贴着留白的边也算放得下', () {
    final strokes = [
      stroke('a', [(16, 16), (384, 284)]),
    ];
    expect(identical(fitStrokesInto(strokes, canvas), strokes), isTrue);
  });

  test('出了留白一点点就要挪：整体平移到左上角的留白处', () {
    final strokes = [
      stroke('a', [(10, 100), (100, 150)]),
    ];
    final fitted = fitStrokesInto(strokes, canvas);
    expect(identical(fitted, strokes), isFalse);
    expect(bounds(fitted), const Rect.fromLTRB(16, 16, 106, 66));
  });

  test('在画布外面但不大：只平移，不缩放（宽高不变）', () {
    final strokes = [
      stroke('a', [(500, 600), (560, 640)]),
      stroke('b', [(520, 610), (540, 650)]),
    ];
    final box = bounds(fitStrokesInto(strokes, canvas));
    expect(box.left, 16);
    expect(box.top, 16);
    expect(box.width, 60);
    expect(box.height, 50);
  });

  test('坐标是负的也一样平移进来', () {
    final strokes = [
      stroke('a', [(-50, -20), (30, 40)]),
    ];
    expect(
      bounds(fitStrokesInto(strokes, canvas)),
      const Rect.fromLTRB(16, 16, 96, 76),
    );
  });

  test('太宽：等比缩小到正好占满宽度，宽高比不变', () {
    final strokes = [
      stroke('a', [(0, 0), (1000, 200)]),
    ];
    final box = bounds(fitStrokesInto(strokes, canvas));
    expect(box.left, 16);
    expect(box.top, 16);
    expect(box.width, closeTo(368, 0.001), reason: '400 − 2 × 16');
    expect(box.height / box.width, closeTo(0.2, 0.0001));
  });

  test('太高：等比缩小到正好占满高度', () {
    final strokes = [
      stroke('a', [(0, 0), (100, 1000)]),
    ];
    final box = bounds(fitStrokesInto(strokes, canvas));
    expect(box.height, closeTo(268, 0.001), reason: '300 − 2 × 16');
    expect(box.width / box.height, closeTo(0.1, 0.0001));
    expect(box.right, lessThanOrEqualTo(canvas.width - 16));
  });

  test('又宽又高：谁更挤听谁的，哪边都不出界', () {
    final strokes = [
      stroke('a', [(0, 0), (4000, 1000)]),
      stroke('b', [(2000, 500), (3000, 900)]),
    ];
    final box = bounds(fitStrokesInto(strokes, canvas));
    expect(box.left, 16);
    expect(box.top, 16);
    expect(box.right, closeTo(384, 0.001));
    expect(box.bottom, lessThanOrEqualTo(284));
  });

  test('只缩小不放大：很小的一块离得再远也不会被拉大', () {
    final strokes = [
      stroke('a', [(900, 900), (910, 905)]),
    ];
    final box = bounds(fitStrokesInto(strokes, canvas));
    expect(box.width, 10);
    expect(box.height, 5);
  });

  test('笔和笔之间的相对位置不变：每一笔都按同一个比例、同一个偏移', () {
    final strokes = [
      stroke('a', [(1000, 1000), (3000, 1000)]),
      stroke('b', [(2000, 1000), (2000, 1500)]),
    ];
    final fitted = fitStrokesInto(strokes, canvas);
    // 缩小 368 / 2000 = 0.184：b 的竖线仍在 a 的横线正中间
    final a = fitted[0].points;
    final b = fitted[1].points;
    expect((a[0].x + a[1].x) / 2, closeTo(b[0].x, 0.001));
    expect(b[0].y, closeTo(a[0].y, 0.001), reason: '竖线从横线上起笔');
    expect(b[1].y - b[0].y, closeTo(500 * 0.184, 0.001));
  });

  test('每一笔的身份、颜色、粗细、笔触和压力都带过去', () {
    final strokes = [
      stroke(
        'p1',
        [(700, 700), (800, 750)],
        color: InkColor.red,
        width: 2,
        brush: InkBrush.pencil,
        pressures: [0.9, 0.2],
      ),
    ];
    final fitted = fitStrokesInto(strokes, canvas).single;
    expect(fitted.id, 'p1');
    expect(fitted.color, InkColor.red);
    expect(fitted.width, 2);
    expect(fitted.brush, InkBrush.pencil);
    expect(fitted.points.map((p) => p.pressure), [0.9, 0.2]);
  });

  test('只有一个点也行（宽高都是 0）：挪到留白处', () {
    final strokes = [
      stroke('dot', [(700, 800)]),
    ];
    expect(
      bounds(fitStrokesInto(strokes, canvas)),
      const Rect.fromLTRB(16, 16, 16, 16),
    );
  });

  test('没有点的笔：当作没有笔迹', () {
    final strokes = [stroke('empty', const [])];
    expect(identical(fitStrokesInto(strokes, canvas), strokes), isTrue);
  });

  test('画布比两边的留白还小：不处理，原样返回', () {
    final strokes = [
      stroke('a', [(500, 500), (600, 600)]),
    ];
    expect(
      identical(fitStrokesInto(strokes, const Size(30, 30)), strokes),
      isTrue,
    );
  });

  test('不改传进来的笔迹（草稿纸上的原件不动）', () {
    final original = stroke('a', [(500, 600), (560, 640)]);
    final strokes = [original];
    fitStrokesInto(strokes, canvas);
    expect(strokes.single, same(original));
    expect(original.points.first.x, 500);
    expect(original.points.last.y, 640);
  });

  test('留白可以换：margin 为 0 时贴着画布边', () {
    final strokes = [
      stroke('a', [(500, 600), (560, 640)]),
    ];
    expect(
      bounds(fitStrokesInto(strokes, canvas, margin: 0)),
      const Rect.fromLTRB(0, 0, 60, 40),
    );
  });
}
