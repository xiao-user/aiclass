import 'package:aiclass_pad/design_system/motion/book_geometry.dart';
import 'package:aiclass_pad/design_system/tokens/book.dart';
import 'package:aiclass_pad/design_system/tokens/shapes.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const size = Size(220, 220 / AppBookMetrics.aspectRatio);
  double area(List<Offset> points) {
    var sum = 0.0;
    for (var i = 0; i < points.length; i++) {
      final a = points[i], b = points[(i + 1) % points.length];
      sum += a.dx * b.dy - b.dx * a.dy;
    }
    return sum.abs() / 2;
  }

  test('中央正面无透视，不显示实体厚度', () {
    final book = AppBookGeometry(size: size, distance: 0);
    expect(book.scale, 1);
    expect(book.surfaces, isEmpty);
    expect(book.frontCorners, [
      const Offset(0, -AppBookMetrics.lift),
      const Offset(220, -AppBookMetrics.lift),
      Offset(220, size.height - AppBookMetrics.lift),
      Offset(0, size.height - AppBookMetrics.lift),
    ]);
    for (final entry in [3, 7, 11]) {
      expect(book.transform.storage[entry], 0);
    }
    expect(book.project(220, 150, book.depth), book.project(220, 150, 0));
  });

  test('右侧圆角外不响应点击，中央投影比书小且保持同心', () {
    final book = AppBookGeometry(size: size, distance: 0);
    expect(
      book.contains(Offset(size.width - 1, -AppBookMetrics.lift + 1)),
      isFalse,
    );
    expect(
      book.contains(
        Offset(size.width - 1, size.height - AppBookMetrics.lift - 1),
      ),
      isFalse,
    );
    expect(
      book.contains(Offset(size.width - 16, -AppBookMetrics.lift + 2)),
      isTrue,
    );
    final shadow = (Path()..addPolygon(book.shadowOutline, true)).getBounds();
    expect(shadow.width / size.width, closeTo(.88, .001));
    expect(shadow.height / size.height, closeTo(.92, .001));
    expect((shadow.center - size.center(Offset.zero)).distance, lessThan(.01));
  });

  test('左书露右侧及底部，右书露左侧及底部，封面与侧面同一投影', () {
    for (final distance in [-1.0, 1.0]) {
      final book = AppBookGeometry(size: size, distance: distance);
      expect(book.scale, AppBookMetrics.restingScale);
      final center = book.project(size.width / 2, size.height / 2, 0);
      expect((center.dx - size.width / 2) * distance, lessThan(0));
      expect(
        MatrixUtils.transformPoint(book.transform, const Offset(220, 0)),
        book.project(220, 0, 0),
      );
      final thickness =
          book.project(110, size.height, book.depth) -
          book.project(110, size.height, 0);
      expect(thickness.dx * -distance.sign, greaterThan(2));
      expect(thickness.dy, greaterThan(3));
      expect(
        book.surfaces
            .where((f) => f.kind == AppBookSurfaceKind.paper)
            .map((f) => area(f.points))
            .reduce((a, b) => a + b),
        greaterThan(400),
      );
      expect(
        book.surfaces
            .expand((f) => f.points)
            .every((p) => p.dx.isFinite && p.dy.isFinite),
        isTrue,
      );
    }
  });

  test('所有侧本的纵深边延长后汇聚于同一个消失点', () {
    Offset intersect(Offset a, Offset b, Offset c, Offset d) {
      final u = b - a, v = d - c;
      final cross = u.dx * v.dy - u.dy * v.dx;
      final t = ((c.dx - a.dx) * v.dy - (c.dy - a.dy) * v.dx) / cross;
      return a + u * t;
    }

    Offset? reference;
    for (final distance in [-2.0, -1.0, 1.0, 2.0]) {
      final offset = distance * 264;
      final book = AppBookGeometry(
        size: size,
        distance: distance,
        cameraOffset: offset,
      );
      final p = book.frontCorners
          .map((p) => p + Offset(offset - size.width / 2, 0))
          .toList();
      expect(p[0].dy, closeTo(p[1].dy, .001));
      expect(p[2].dy, closeTo(p[3].dy, .001));
      final point = intersect(p[0], p[3], p[1], p[2]);
      expect(point.dx, closeTo(0, .001));
      expect(point.dy, lessThan(0));
      reference ??= point;
      expect((point - reference).distance, lessThan(.001));
      // 相同镜头下，离中央越远，顶部向中央的收拢自然更明显。
      expect((p[0].dx + p[1].dx).abs(), lessThan((p[2].dx + p[3].dx).abs()));
    }
  });

  test('从左右穿过中央时视角连续归零', () {
    final center = AppBookGeometry(size: size, distance: 0);
    for (final distance in [-.001, .001]) {
      final near = AppBookGeometry(size: size, distance: distance);
      for (var i = 0; i < center.frontCorners.length; i++) {
        expect(
          (near.frontCorners[i] - center.frontCorners[i]).distance,
          lessThan(.001),
        );
      }
    }
  });

  test('封皮悬边包住内缩页块，圆弧书脊连续连接前后封皮', () {
    final book = AppBookGeometry(size: size, distance: 1);
    expect(book.pageBounds.left, greaterThan(0));
    expect(book.pageBounds.top, greaterThan(0));
    expect(book.pageBounds.right, lessThan(size.width));
    expect(book.pageBounds.bottom, lessThan(size.height));
    expect(book.depth, greaterThan(book.skin * 2));
    final spine = book.surfaces
        .where((f) => f.kind == AppBookSurfaceKind.spine)
        .toList();
    expect(spine, hasLength(1), reason: '装订外壳闭合为一体，不留下分片缝隙');
    final shell = Path()..addPolygon(spine.single.points, true);
    for (final y in [2.0, size.height / 2, size.height - 2]) {
      for (final z in [0.0, book.depth / 2, book.depth]) {
        expect(
          shell.contains(book.project(book.pageBounds.left / 2, y, z)),
          isTrue,
        );
      }
    }
  });

  test('两侧前后封皮及页块的下角贴合原始连续曲线，不因尺寸或位置跳变', () {
    // 密采样的弦偏差 + 简化偏差（肉眼不可见：2× 屏上不到 0.25 物理像素）
    const bound =
        AppBookMetrics.contourTolerance + AppBookMetrics.contourSimplify + .01;
    double distanceToPolygon(Offset point, List<Offset> polygon) {
      var nearest = double.infinity;
      for (var i = 0; i < polygon.length; i++) {
        final a = polygon[i], b = polygon[(i + 1) % polygon.length];
        final d = b - a;
        final t = d.distanceSquared == 0
            ? 0.0
            : (((point - a).dx * d.dx + (point - a).dy * d.dy) /
                      d.distanceSquared)
                  .clamp(0.0, 1.0);
        final distance = (point - (a + d * t)).distance;
        if (distance < nearest) nearest = distance;
      }
      return nearest;
    }

    for (final width in [120.0, 220.0, 330.0]) {
      final size = Size(width, width / AppBookMetrics.aspectRatio);
      final bounds = Offset.zero & size;
      final curve = AppShapes.book.getOuterPath(bounds).computeMetrics().first;
      for (final distance in [-2.0, -1.0, -.3, .3, 1.0, 2.0]) {
        final book = AppBookGeometry(size: size, distance: distance);
        final rear = book.surfaces.first.points;
        final paper = book.surfaces.singleWhere(
          (surface) => surface.kind == AppBookSurfaceKind.paper,
        );
        final paperPath = Path()..addPolygon(paper.points, true);
        final coverShell = Path()
          ..addPolygon(
            book.surfaces
                .where((surface) => surface.kind == AppBookSurfaceKind.cover)
                .elementAt(1)
                .points,
            true,
          );
        for (var step = 0; step < 1600; step++) {
          final p = curve
              .getTangentForOffset(curve.length * step / 1600)!
              .position;
          if (p.dy < size.height - 20) continue;
          expect(
            distanceToPolygon(book.project(p.dx, p.dy, 0), book.frontOutline),
            lessThan(bound),
            reason: 'front width=$width distance=$distance point=$p',
          );
          expect(
            distanceToPolygon(book.project(p.dx, p.dy, book.depth), rear),
            lessThan(bound),
            reason: 'rear width=$width distance=$distance point=$p',
          );
        }
        final pageCurve = AppShapes.bookPages(
          bounds,
          inset: AppBookMetrics.pageInset * book.unit,
          bindingWidth: book.pageBounds.left,
        ).computeMetrics().first;
        for (var step = 0; step < 400; step++) {
          final p = pageCurve
              .getTangentForOffset(pageCurve.length * step / 400)!
              .position;
          final projected = book.project(p.dx, p.dy, book.depth - book.skin);
          expect(
            paperPath.contains(projected) ||
                distanceToPolygon(projected, paper.points) < bound,
            isTrue,
          );
        }
        expect(
          coverShell.getBounds().width,
          greaterThan(paperPath.getBounds().width),
        );
      }
    }
  });

  test('轮廓点数有上限：滚动时每帧要对每本侧书投影、求凸包，点数多了就是主要的 CPU 开销', () {
    // 未简化时前封面约 295 点、侧面最多 246 点、阴影约 240 点；现在约 40 / 41 / 52 点。
    // 上限留出余量，只防"又退回密采样"。
    for (final width in [160.0, 220.0, 320.0]) {
      final book = AppBookGeometry(
        size: Size(width, width / AppBookMetrics.aspectRatio),
        distance: 1,
      );
      expect(book.frontOutline.length, lessThan(80), reason: 'width $width');
      for (final face in book.surfaces) {
        expect(face.points.length, lessThan(80), reason: 'width $width');
      }
      expect(book.shadowOutline.length, lessThan(100), reason: 'width $width');
    }
  });

  test('按压整体移动但桌面影不漂移，减少动态效果仍保留选中大小', () {
    final normal = AppBookGeometry(size: size, distance: .3);
    final pressed = AppBookGeometry(size: size, distance: .3, pressAmount: 1);
    for (var i = 0; i < normal.frontCorners.length; i++) {
      expect(
        (normal.shadowOutline[i] - pressed.shadowOutline[i]).distance,
        lessThan(.001),
      );
      expect(
        pressed.frontCorners[i].dy - normal.frontCorners[i].dy,
        closeTo(4, .001),
      );
    }
    final front = AppBookGeometry(size: size, distance: 0, reduceMotion: true);
    final side = AppBookGeometry(size: size, distance: 1, reduceMotion: true);
    expect(front.frontCorners[0].dy, front.frontCorners[1].dy);
    expect(side.frontCorners[0].dx, side.frontCorners[3].dx);
    expect(
      (side.frontCorners[1] - side.frontCorners[0]).distance /
          (front.frontCorners[1] - front.frontCorners[0]).distance,
      closeTo(AppBookMetrics.restingScale, .001),
    );
  });
}
