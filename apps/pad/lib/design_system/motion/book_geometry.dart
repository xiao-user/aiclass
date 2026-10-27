import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../tokens/book.dart';
import '../tokens/shapes.dart';
import '../tokens/spacing.dart';

/// 实体的面，而非贴在封面四周的装饰条。
enum AppBookSurfaceKind { cover, paper, spine }

@immutable
class AppBookSurface {
  const AppBookSurface(this.kind, this.points);
  final AppBookSurfaceKind kind;
  final List<Offset> points;
}

/// 纯几何：选择层级、相机、封皮悬边、内缩页块和圆弧书脊。
/// 封面 Widget、所有实体面和命中区域共用 [transform]。
class AppBookGeometry {
  AppBookGeometry({
    required this.size,
    required this.distance,
    this.cameraOffset,
    this.pressAmount = 0,
    this.reduceMotion = false,
  }) : selection = _selection(distance);

  final Size size;
  final bool reduceMotion;
  final double selection;
  final double distance;

  /// 按下去的程度：0 = 没按，1 = 按到底（弹簧回弹时可以略小于 0 或大于 1）。
  final double pressAmount;

  /// 书槽中心相对视口中央的实际距离，所有书本共用相机原点。
  final double? cameraOffset;
  double get position =>
      cameraOffset ?? distance * (size.width + AppBookMetrics.gap);

  static double _selection(double distance) {
    final t = distance.abs().clamp(0.0, 1.0);
    return 1 - t * t * (3 - 2 * t);
  }

  double get scale =>
      AppBookMetrics.restingScale +
      (1 - AppBookMetrics.restingScale) * selection;
  double get lift => reduceMotion ? 0 : AppBookMetrics.lift * selection;
  double get press => AppSpacing.xs * pressAmount;
  double get unit => size.width / AppBookMetrics.width;
  double get depth => AppBookMetrics.thickness * unit;
  double get skin => AppBookMetrics.coverThickness * unit;

  /// 页块在前后封皮内部，三面有真实内缩；靠书脊的一侧由装订包住。
  Rect get pageBounds => Rect.fromLTRB(
    size.width * AppBookMetrics.spineShare,
    AppBookMetrics.pageInset * unit,
    size.width - AppBookMetrics.pageInset * unit,
    size.height - AppBookMetrics.pageInset * unit,
  );

  late final Matrix4 transform = _transform();
  Matrix4 _transform() {
    final amount = reduceMotion ? 0.0 : 1 - selection;
    final pitch = AppBookMetrics.restingPitch * amount;
    final offset = position;
    final projection = Matrix4.identity()
      ..setEntry(3, 2, AppBookMetrics.perspectiveDepth * amount / size.height)
      ..translateByDouble(offset, 0, 0, 1)
      ..rotateX(-pitch)
      ..scaleByDouble(scale, scale, scale, 1);
    return Matrix4.identity()
      ..translateByDouble(
        size.width / 2 - offset,
        size.height - lift + press,
        0,
        1,
      )
      ..multiply(projection)
      ..translateByDouble(-size.width / 2, -size.height, 0, 1);
  }

  Offset project(double x, double y, double z) {
    final m = transform.storage;
    final w = m[3] * x + m[7] * y + m[11] * z + m[15];
    return Offset(
      (m[0] * x + m[4] * y + m[8] * z + m[12]) / w,
      (m[1] * x + m[5] * y + m[9] * z + m[13]) / w,
    );
  }

  List<Offset> _rect(Rect rect, double z) => [
    project(rect.left, rect.top, z),
    project(rect.right, rect.top, z),
    project(rect.right, rect.bottom, z),
    project(rect.left, rect.bottom, z),
  ];

  late final List<Offset> frontCorners = _rect(Offset.zero & size, 0);
  late final List<Offset> frontOutline = _outline(Offset.zero & size, 0);

  // 与镜头无关的截面按尺寸缓存；滚动中只投影，不重新测量路径。
  late final _BookProfile _profile = _BookProfile.forSize(size);
  List<Offset> _outline(Rect rect, double z) => [
    for (final p
        in rect == (Offset.zero & size) ? _profile.cover : _profile.pages)
      project(p.dx, p.dy, z),
  ];

  late final List<Offset> shadowOutline = _shadowOutline();
  List<Offset> _shadowOutline() {
    final outline = _hull([
      ...frontOutline,
      for (final face in surfaces) ...face.points,
    ]).map((p) => p + Offset(0, lift - press)).toList();
    // 外接框的中心（凸包的点已经是极值，不必为取中心再建一条 Path）
    var left = double.infinity, top = double.infinity;
    var right = -double.infinity, bottom = -double.infinity;
    for (final p in outline) {
      if (p.dx < left) left = p.dx;
      if (p.dx > right) right = p.dx;
      if (p.dy < top) top = p.dy;
      if (p.dy > bottom) bottom = p.dy;
    }
    final center = Offset((left + right) / 2, (top + bottom) / 2);
    final width = 1 + (AppBookMetrics.selectedShadowWidth - 1) * selection;
    final height = 1 + (AppBookMetrics.selectedShadowHeight - 1) * selection;
    return [
      for (final p in outline)
        center +
            Offset((p.dx - center.dx) * width, (p.dy - center.dy) * height),
    ];
  }

  // 阴影来自完整实体的外轮廓，页块不会把未选中的短阴影全部遮住。
  // 动画里每帧、每本书都要算好几次：不用 Set 去重（对象哈希很慢），排序后相邻去重即可，
  // 结果和先去重再排序完全一样。
  static List<Offset> _hull(List<Offset> points) {
    final sorted = List<Offset>.of(points)..sort(_byXThenY);
    var count = 0;
    for (final p in sorted) {
      if (count == 0 || sorted[count - 1] != p) sorted[count++] = p;
    }
    sorted.length = count;
    if (count < 3) return sorted;
    List<Offset> half(bool forward) {
      final result = <Offset>[];
      for (var k = 0; k < count; k++) {
        final p = sorted[forward ? k : count - 1 - k];
        while (result.length > 1 &&
            _turn(result[result.length - 2], result.last, p) <= 0) {
          result.removeLast();
        }
        result.add(p);
      }
      return result..removeLast();
    }

    return [...half(true), ...half(false)];
  }

  static int _byXThenY(Offset a, Offset b) {
    final x = a.dx.compareTo(b.dx);
    return x == 0 ? a.dy.compareTo(b.dy) : x;
  }

  static double _turn(Offset a, Offset b, Offset c) =>
      (b.dx - a.dx) * (c.dy - a.dy) - (b.dy - a.dy) * (c.dx - a.dx);

  /// 纸页和封底也属于可点击实体；桌面投影和书本间的空隙不属于实体。
  bool contains(Offset point) =>
      (Path()..addPolygon(frontOutline, true)).contains(point) ||
      surfaces.any(
        (face) => (Path()..addPolygon(face.points, true)).contains(point),
      );

  late final List<AppBookSurface> surfaces = _surfaces();
  List<AppBookSurface> _surfaces() {
    if (selection == 1 || reduceMotion) return const [];
    final result = <AppBookSurface>[];
    final cover = Offset.zero & size;
    void slab(Rect rect, double near, double far, AppBookSurfaceKind kind) {
      // 凸实体截面的投影外壳，合并为一个面，避免逐小片绘制造成接缝。
      result.add(
        AppBookSurface(
          kind,
          _hull([..._outline(rect, near), ..._outline(rect, far)]),
        ),
      );
    }

    // 封底的实体及页块先画，前封皮最后遮挡不可见的面。
    result.add(
      AppBookSurface(AppBookSurfaceKind.cover, _outline(cover, depth)),
    );
    slab(cover, depth - skin, depth, AppBookSurfaceKind.cover);
    slab(pageBounds, skin, depth - skin, AppBookSurfaceKind.paper);

    // 各深度的装订截面共用封皮端角，包含上下端盖，合并为闭合凸外壳。
    final binding = <Offset>[];
    final bindingWidth = pageBounds.left + AppBookMetrics.pageInset * unit;
    for (var i = 0; i <= AppBookMetrics.spineSegments; i++) {
      final angle = math.pi * i / AppBookMetrics.spineSegments;
      for (final p in _profile.binding) {
        final weight = (1 - p.dx / bindingWidth).clamp(0.0, 1.0);
        binding.add(
          project(
            p.dx -
                math.sin(angle) *
                    AppBookMetrics.spineBulge *
                    unit *
                    (1 - selection) *
                    weight,
            p.dy,
            (1 - math.cos(angle)) * depth / 2,
          ),
        );
      }
    }
    result.add(AppBookSurface(AppBookSurfaceKind.spine, _hull(binding)));
    slab(cover, 0, skin, AppBookSurfaceKind.cover);
    return result;
  }
}

/// 不同实体层的轮廓来自同一封皮曲线。误差按曲率控制，不按整圈平均分点。
class _BookProfile {
  _BookProfile(Size size) {
    final bounds = Offset.zero & size;
    final inset = AppBookMetrics.pageInset * size.width / AppBookMetrics.width;
    final bindingWidth = size.width * AppBookMetrics.spineShare;
    cover = _flatten(AppShapes.book.getOuterPath(bounds));
    pages = _flatten(
      AppShapes.bookPages(bounds, inset: inset, bindingWidth: bindingWidth),
    );
    binding = _flatten(
      AppShapes.bookBinding(bounds, width: bindingWidth + inset),
    );
  }

  late final List<Offset> cover, pages, binding;
  static final _cache = <Size, _BookProfile>{};
  static _BookProfile forSize(Size size) {
    final cached = _cache.remove(size);
    if (cached != null) {
      _cache[size] = cached;
      return cached;
    }
    final result = _BookProfile(size);
    if (_cache.length >= AppBookMetrics.contourCacheSize) {
      _cache.remove(_cache.keys.first);
    }
    return _cache[size] = result;
  }

  static List<Offset> _flatten(Path path) {
    final metric = path.computeMetrics().first;
    Offset point(double distance) =>
        metric.getTangentForOffset(distance)!.position;
    double deviation(Offset p, Offset a, Offset b) {
      final direction = b - a;
      if (direction.distanceSquared == 0) return (p - a).distance;
      final t =
          (((p - a).dx * direction.dx + (p - a).dy * direction.dy) /
                  direction.distanceSquared)
              .clamp(0.0, 1.0);
      return (p - (a + direction * t)).distance;
    }

    final points = <Offset>[];
    void segment(double start, double end, Offset a, Offset b, int depth) {
      final span = end - start;
      final middle = point((start + end) / 2);
      final error = [
        deviation(middle, a, b),
        deviation(point(start + span / 4), a, b),
        deviation(point(start + span * 3 / 4), a, b),
      ].reduce(math.max);
      if (depth < AppBookMetrics.contourMaxDepth &&
          (span > AppBookMetrics.contourMaxStep ||
              error > AppBookMetrics.contourTolerance)) {
        segment(start, (start + end) / 2, a, middle, depth + 1);
        segment((start + end) / 2, end, middle, b, depth + 1);
      } else {
        points.add(a);
      }
    }

    for (var i = 0; i < AppBookMetrics.contourInitialSegments; i++) {
      final start = metric.length * i / AppBookMetrics.contourInitialSegments;
      final end =
          metric.length * (i + 1) / AppBookMetrics.contourInitialSegments;
      segment(start, end, point(start), point(end), 0);
    }
    return List.unmodifiable(_simplify(points, AppBookMetrics.contourSimplify));
  }

  /// 闭合折线的道格拉斯—普克简化：简化后离原折线最多 [tolerance]。
  /// 密采样保证了圆角、窄小的装订角不被跨过；简化只去掉直边上的等距点和圆角里多余的点。
  /// 每个尺寸只算一次（有缓存），不在动画帧里跑。
  static List<Offset> _simplify(List<Offset> ring, double tolerance) {
    final n = ring.length;
    if (n <= 4) return ring;
    // 锚点：上下左右四个极值点。外接框保持原样，阴影 / 命中的中心不会因简化而偏移
    var left = 0, right = 0, top = 0, bottom = 0;
    for (var i = 1; i < n; i++) {
      if (ring[i].dx < ring[left].dx) left = i;
      if (ring[i].dx > ring[right].dx) right = i;
      if (ring[i].dy < ring[top].dy) top = i;
      if (ring[i].dy > ring[bottom].dy) bottom = i;
    }
    final anchors = {left, right, top, bottom}.toList()..sort();
    if (anchors.length < 2) anchors.add(anchors.single == 0 ? n ~/ 2 : 0);
    anchors.sort();
    final keep = List<bool>.filled(n, false);
    final pending = <(int, int)>[];
    for (var k = 0; k < anchors.length; k++) {
      keep[anchors[k]] = true;
      // 相邻锚点之间的开链；最后一段绕回第一个锚点（下标超过 n-1 的按环绕取）
      pending.add((
        anchors[k],
        k + 1 < anchors.length ? anchors[k + 1] : anchors.first + n,
      ));
    }
    while (pending.isNotEmpty) {
      final (from, to) = pending.removeLast();
      if (to - from < 2) continue;
      final a = ring[from % n], b = ring[to % n];
      var worst = -1.0;
      var at = from;
      for (var i = from + 1; i < to; i++) {
        final d = _segmentDistance(ring[i % n], a, b);
        if (d > worst) {
          worst = d;
          at = i;
        }
      }
      if (worst > tolerance) {
        keep[at % n] = true;
        pending
          ..add((from, at))
          ..add((at, to));
      }
    }
    return [
      for (var i = 0; i < n; i++)
        if (keep[i]) ring[i],
    ];
  }

  static double _segmentDistance(Offset p, Offset a, Offset b) {
    final d = b - a;
    if (d.distanceSquared == 0) return (p - a).distance;
    final t = (((p - a).dx * d.dx + (p - a).dy * d.dy) / d.distanceSquared)
        .clamp(0.0, 1.0);
    return (p - (a + d * t)).distance;
  }
}
