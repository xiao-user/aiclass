import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import '../../../../design_system/design_system.dart';
import '../../domain/capture_models.dart';
import '../../domain/homography.dart';
import 'cover_fit.dart';

/// 把一块像素变成能画的图；用完要 `dispose()`。
Future<ui.Image> decodeRawPixels(RawPixels pixels) {
  final done = Completer<ui.Image>();
  ui.decodeImageFromPixels(
    pixels.rgba,
    pixels.width,
    pixels.height,
    ui.PixelFormat.rgba8888,
    done.complete,
  );
  return done.future;
}

/// 快门闪一下：白色，很快淡掉。换一个 key 就再闪一次（相机页每拍一张换一次）。
/// 开着"减少动态效果"时不闪（闪光本身就是动态效果）。
class ShutterFlash extends StatelessWidget {
  const ShutterFlash({super.key});

  @override
  Widget build(BuildContext context) {
    if (context.reduceMotion) return const SizedBox.shrink();
    return IgnorePointer(
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0.8, end: 0),
        duration: context.motion(AppMotion.fast),
        curve: AppMotion.standard,
        builder: (context, alpha, _) => ColoredBox(
          color: AppCameraColors.onBackground.withValues(alpha: alpha),
          child: const SizedBox.expand(),
        ),
      ),
    );
  }
}

/// 拍下之后的扫描动画（capture.md「自动扫描」），铺满整个相机页，盖在预览和按钮上面：
///
/// 1. **矫正**：照片里歪着的纸，四个角连着纸面一起拉成端正的一张，停在屏幕中央；
///    这时周围的画面压暗，纸被"托"出来。纸拍歪了 90°、倒着的（[turns] 不是 0），拉平的同时
///    绕着中心转正，一步到位
/// 2. **文稿滤镜**：一道亮线从上扫到下，扫过的地方变成白底黑字
/// 3. **收缩**：带着圆角缩小，落到 [thumbnail]（相册入口的位置，左下角），周围的画面恢复
///
/// 动画只是给学生看这一页扫出来是什么样；纸的四个角优先用预览标记，预览不可用时改为照片找边；和拍完以后在照片上
/// 重新找出的可能略有出入，动画之后左边显示的整页以后者为准。
/// 开着"减少动态效果"时不播放，直接调用 [onDone]。
class ScanResultAnimation extends StatefulWidget {
  const ScanResultAnimation({
    super.key,
    required this.photo,
    required this.paper,
    required this.quad,
    required this.frameAspectRatio,
    required this.thumbnail,
    required this.onDone,
    this.turns = 0,
  });

  /// 定格的照片（摆正方向）：动画从它开始，和预览一模一样地铺在屏幕上。
  final ui.Image photo;

  /// 矫正 + 文稿滤镜、**已经转正**之后的纸：宽高比就是纸转正之后真实的宽高比。
  final ui.Image paper;

  /// 纸在照片里的四个角，按照片归一化。
  final Quad quad;

  /// 纸要顺时针转几个 90° 才是正的（0～3）：矫正时一起转。[paper] 已经是转正的，
  /// 这里只决定拉平的过程怎么转。
  final int turns;

  /// 相机预览的宽高比（预览按它铺满屏幕，`coverRect`）：照片和预览按同一个框摆，四个角才对得上。
  final double frameAspectRatio;

  /// 缩略图最后落在哪（本组件坐标系里，一般是相册按钮的位置）；纸按自己的比例缩进去，
  /// 长边等于这块区域的长边。
  final Rect thumbnail;

  /// 动画播完（缩略图已经落定）时调用一次。
  final VoidCallback onDone;

  /// 纸摆正以后在 [size] 这么大的区域里的位置。
  @visibleForTesting
  static Rect flatRect(Size size, double aspectRatio) =>
      _ScanPainter.flatRect(size, aspectRatio);

  @override
  State<ScanResultAnimation> createState() => _ScanResultAnimationState();
}

class _ScanResultAnimationState extends State<ScanResultAnimation>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(vsync: this);
  late final _Mesh _mesh = _Mesh(widget.photo, widget.quad);

  Interval _flatten = const Interval(0, 0);
  Interval _wipe = const Interval(0, 0);
  Interval _shrink = const Interval(0, 0);
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;

    // 三段之间留一小段停顿，让学生看清扫完的这一页
    final flatten = context.springDuration(AppSprings.gentle);
    final wipe = context.motion(AppMotion.slow);
    final hold = context.motion(AppMotion.fast);
    final shrink = context.springDuration(AppSprings.gentle);
    final total = flatten + wipe + hold + shrink;
    if (total == Duration.zero) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) widget.onDone();
      });
      return;
    }
    double at(Duration d) => d.inMicroseconds / total.inMicroseconds;
    _flatten = Interval(0, at(flatten), curve: AppSprings.gentle.curve);
    _wipe = Interval(
      at(flatten),
      at(flatten + wipe),
      curve: AppMotion.standard,
    );
    _shrink = Interval(
      at(flatten + wipe + hold),
      1,
      curve: AppSprings.gentle.curve,
    );
    _controller
      ..duration = total
      ..addStatusListener((status) {
        if (status == AnimationStatus.completed && mounted) widget.onDone();
      })
      ..forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    _mesh.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: AbsorbPointer(
        child: CustomPaint(
          size: Size.infinite,
          painter: _ScanPainter(
            animation: _controller,
            flatten: _flatten,
            wipe: _wipe,
            shrink: _shrink,
            photo: widget.photo,
            paper: widget.paper,
            quad: widget.quad,
            turns: widget.turns % 4,
            frameAspectRatio: widget.frameAspectRatio,
            thumbnail: widget.thumbnail,
            mesh: _mesh,
          ),
        ),
      ),
    );
  }
}

/// 网格：把纸在照片里的那一块切成 [cells] × [cells] 小格，每个格点记下它在照片上的位置
/// （纹理坐标，按像素）。画的时候只换格点在屏幕上的位置，纸面就跟着变形。
///
/// 不用 `Canvas.transform` 配透视矩阵：整张照片过一遍透视，远处的点可能越过"地平线"，
/// 网格只画纸本身，不会出这种事，各个绘制后端的结果也一样。
class _Mesh {
  _Mesh(ui.Image photo, Quad quad) {
    final size = Size(photo.width.toDouble(), photo.height.toDouble());
    final pixels = [
      for (final c in quad.corners)
        Offset(c.dx * size.width, c.dy * size.height),
    ];
    final map = Homography.fromQuads(_unit, pixels);
    ok = map != null;
    const points = (cells + 1) * (cells + 1);
    texture = Float32List(points * 2);
    if (map != null) {
      var k = 0;
      for (var j = 0; j <= cells; j++) {
        for (var i = 0; i <= cells; i++) {
          final p = map.map(Offset(i / cells, j / cells));
          texture[k++] = p.dx;
          texture[k++] = p.dy;
        }
      }
    }
    indices = Uint16List(cells * cells * 6);
    var n = 0;
    for (var j = 0; j < cells; j++) {
      for (var i = 0; i < cells; i++) {
        final a = j * (cells + 1) + i;
        final b = a + 1;
        final c = a + cells + 1;
        final d = c + 1;
        indices[n++] = a;
        indices[n++] = b;
        indices[n++] = c;
        indices[n++] = b;
        indices[n++] = d;
        indices[n++] = c;
      }
    }
    shader = ui.ImageShader(
      photo,
      ui.TileMode.clamp,
      ui.TileMode.clamp,
      Matrix4.identity().storage,
      filterQuality: FilterQuality.medium,
    );
  }

  static const int cells = 14;
  static const List<Offset> _unit = [
    Offset.zero,
    Offset(1, 0),
    Offset(1, 1),
    Offset(0, 1),
  ];

  /// 四个角能算出变换；塌了的四边形（三点共线）不画网格。
  late final bool ok;
  late final Float32List texture;
  late final Uint16List indices;
  late final ui.ImageShader shader;

  void dispose() => shader.dispose();
}

class _ScanPainter extends CustomPainter {
  _ScanPainter({
    required this.animation,
    required this.flatten,
    required this.wipe,
    required this.shrink,
    required this.photo,
    required this.paper,
    required this.quad,
    required this.turns,
    required this.frameAspectRatio,
    required this.thumbnail,
    required this.mesh,
  }) : super(repaint: animation);

  final Animation<double> animation;
  final Interval flatten;
  final Interval wipe;
  final Interval shrink;
  final ui.Image photo;
  final ui.Image paper;
  final Quad quad;
  final int turns;
  final double frameAspectRatio;
  final Rect thumbnail;
  final _Mesh mesh;

  /// 纸摆正以后，占屏幕宽、高的多少（取能放下的最大一档）。
  static const double _fill = 0.8;

  /// 纸摆正时，周围的画面压暗到多深。
  static const double _scrim = 0.8;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.clipRect(Offset.zero & size);
    final v = animation.value;
    final lift = flatten.transform(v);
    final sweep = wipe.transform(v).clamp(0.0, 1.0);
    final drop = shrink.transform(v).clamp(0.0, 1.0);

    // 照片和预览按同一个框铺（盖得严严实实，看不出换了一层），纸的四个角按这个框算
    final frame = coverRect(size, frameAspectRatio);
    final corners = [
      for (final c in quad.corners)
        Offset(
          frame.left + c.dx * frame.width,
          frame.top + c.dy * frame.height,
        ),
    ];
    final paperAspect = paper.width / paper.height;
    final flat = flatRect(size, paperAspect);
    final flatCorners = [
      flat.topLeft,
      flat.topRight,
      flat.bottomRight,
      flat.bottomLeft,
    ];

    // 1. 定格的照片，周围压暗；收缩时一起淡出，露出下面的实时预览
    final still = 1 - drop;
    if (still > 0) {
      canvas
        ..drawImageRect(
          photo,
          Offset.zero & Size(photo.width.toDouble(), photo.height.toDouble()),
          frame,
          // 只用透明度来调浓淡，颜色不参与
          Paint()
            ..color = AppCameraColors.background.withValues(alpha: still)
            ..filterQuality = FilterQuality.medium,
        )
        ..drawRect(
          Offset.zero & size,
          Paint()
            ..color = AppCameraColors.background.withValues(
              alpha: _scrim * lift.clamp(0.0, 1.0) * still,
            ),
        );
    }

    if (drop > 0) {
      _paintShrinking(canvas, flat, drop);
      return;
    }

    // 2. 矫正：纸面从照片里的位置，跟着四个角一起拉成端正的一张（需要的话同时转正）
    final dest = _destination(corners, flatCorners, lift);
    _paintWarped(canvas, dest);

    // 3. 文稿滤镜：亮线从上扫到下，扫过的地方是处理后的纸
    if (sweep > 0) {
      final revealed = flat.top + flat.height * sweep;
      canvas
        ..save()
        ..clipRect(Rect.fromLTRB(flat.left, flat.top, flat.right, revealed))
        ..drawImageRect(
          paper,
          Offset.zero & Size(paper.width.toDouble(), paper.height.toDouble()),
          flat,
          Paint()..filterQuality = FilterQuality.medium,
        )
        ..restore();
      _paintScanLine(canvas, flat, revealed, sweep);
    }

    // 蓝色的框和角点：和预览里标出纸张的一样，跟着纸一起拉直，扫描开始后淡掉
    final outline = 1 - sweep;
    if (outline > 0) _paintOutline(canvas, dest, outline);
  }

  /// 纸的四个角（左上、右上、右下、左下，按照片里的纸）在拉平过程中 [lift]（0～1）这一刻的位置。
  ///
  /// 不转（[turns] 为 0）就是四个角各自直线走到端正的位置。要转正时，整张纸绕着自己此刻的中心
  /// 顺时针转 [turns] 个 90°，转的进度和拉平的进度一起走：
  /// - 终点是转正以后的纸 [flat]（四个角 [flatCorners]）；照片里的第 i 个角，转完落在
  ///   `flatCorners[(i + turns) % 4]`
  /// - 过程中先把纸当成"没转过的"：终点那张纸按反方向转回去，得到它没转时的样子，
  ///   四个角各自直线走过去，形状从歪的纸一路变成端正的；再整个绕着中心转，
  ///   转的角度 = `turns × 90° × lift`，中心从纸现在的位置走到屏幕中央
  /// 这样四个角不会交叉，纸面不会翻成蝴蝶结，180° 时也只是整张纸转了半圈。
  List<Offset> _destination(
    List<Offset> corners,
    List<Offset> flatCorners,
    double lift,
  ) {
    if (turns == 0) {
      return [
        for (var i = 0; i < 4; i++)
          Offset.lerp(corners[i], flatCorners[i], lift)!,
      ];
    }
    final center = flatCorners.reduce((a, b) => a + b) / 4;
    final start = corners.reduce((a, b) => a + b) / 4;
    final middle = Offset.lerp(start, center, lift)!;
    final angle = turns * math.pi / 2 * lift;
    final cosine = math.cos(angle);
    final sine = math.sin(angle);
    final result = <Offset>[];
    for (var i = 0; i < 4; i++) {
      // 没转过的纸的第 i 个角：终点（转完的位置）绕中心反方向转回 turns 个 90°
      final target = _turned(flatCorners[(i + turns) % 4] - center, -turns);
      final shape = Offset.lerp(corners[i] - start, target, lift)!;
      result.add(
        middle +
            Offset(
              shape.dx * cosine - shape.dy * sine,
              shape.dx * sine + shape.dy * cosine,
            ),
      );
    }
    return result;
  }

  /// 把 [v] 顺时针转 [quarters] 个 90°（负数是逆时针；屏幕坐标，y 向下）。
  static Offset _turned(Offset v, int quarters) {
    switch (quarters % 4) {
      case 1:
        return Offset(-v.dy, v.dx);
      case 2:
        return Offset(-v.dx, -v.dy);
      case 3:
        return Offset(v.dy, -v.dx);
    }
    return v;
  }

  void _paintWarped(Canvas canvas, List<Offset> dest) {
    if (!mesh.ok) return;
    final map = Homography.fromQuads(_Mesh._unit, dest);
    if (map == null) return;
    const cells = _Mesh.cells;
    final positions = Float32List((cells + 1) * (cells + 1) * 2);
    var k = 0;
    for (var j = 0; j <= cells; j++) {
      for (var i = 0; i <= cells; i++) {
        final p = map.map(Offset(i / cells, j / cells));
        positions[k++] = p.dx;
        positions[k++] = p.dy;
      }
    }
    final vertices = ui.Vertices.raw(
      ui.VertexMode.triangles,
      positions,
      textureCoordinates: mesh.texture,
      indices: mesh.indices,
    );
    canvas.drawVertices(
      vertices,
      BlendMode.srcOver,
      Paint()..shader = mesh.shader,
    );
    vertices.dispose();
  }

  void _paintOutline(Canvas canvas, List<Offset> points, double alpha) {
    final stroke = Paint()
      ..color = AppCameraColors.detection.withValues(alpha: alpha)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(Path()..addPolygon(points, true), stroke);
    for (final p in points) {
      canvas
        ..drawCircle(
          p,
          7,
          Paint()
            ..color = AppCameraColors.onBackground.withValues(alpha: alpha),
        )
        ..drawCircle(p, 7, stroke);
    }
  }

  void _paintScanLine(Canvas canvas, Rect flat, double y, double sweep) {
    // 刚开始、快扫完时淡入淡出
    final alpha = math.min(1.0, math.min(sweep, 1 - sweep) * 10);
    if (alpha <= 0) return;
    const glow = 36.0;
    final trail = Rect.fromLTRB(flat.left, y - glow, flat.right, y);
    canvas
      ..drawRect(
        trail.intersect(flat),
        Paint()
          ..shader = ui.Gradient.linear(trail.bottomCenter, trail.topCenter, [
            AppCameraColors.detection.withValues(alpha: 0.35 * alpha),
            AppCameraColors.detection.withValues(alpha: 0),
          ]),
      )
      ..drawRect(
        Rect.fromLTRB(flat.left, y - 1.5, flat.right, y + 1.5),
        Paint()..color = AppCameraColors.detection.withValues(alpha: alpha),
      );
  }

  /// 处理好的纸带着圆角缩到缩略图的位置。
  void _paintShrinking(Canvas canvas, Rect flat, double drop) {
    final aspect = paper.width / paper.height;
    final longSide = math.max(thumbnail.width, thumbnail.height);
    final target = Rect.fromCenter(
      center: thumbnail.center,
      width: aspect < 1 ? longSide * aspect : longSide,
      height: aspect < 1 ? longSide : longSide / aspect,
    );
    final rect = Rect.lerp(flat, target, shrink.transform(animation.value))!;
    final radius = BorderRadius.circular(AppRadii.s * drop);
    final path = AppShapes.of(radius).getOuterPath(rect);
    canvas
      ..drawShadow(path, AppCameraColors.handleShadow, 6 * drop, false)
      ..save()
      ..clipPath(path)
      ..drawImageRect(
        paper,
        Offset.zero & Size(paper.width.toDouble(), paper.height.toDouble()),
        rect,
        Paint()..filterQuality = FilterQuality.medium,
      )
      ..restore();
  }

  /// 纸摆正后在屏幕里的位置：居中，放得下的最大一档。
  static Rect flatRect(Size size, double aspectRatio) {
    var height = size.height * _fill;
    var width = height * aspectRatio;
    if (width > size.width * _fill) {
      width = size.width * _fill;
      height = width / aspectRatio;
    }
    return Rect.fromCenter(
      center: size.center(Offset.zero),
      width: width,
      height: height,
    );
  }

  @override
  bool shouldRepaint(_ScanPainter oldDelegate) =>
      oldDelegate.animation != animation ||
      oldDelegate.photo != photo ||
      oldDelegate.paper != paper ||
      oldDelegate.quad != quad ||
      oldDelegate.turns != turns ||
      oldDelegate.thumbnail != thumbnail ||
      oldDelegate.frameAspectRatio != frameAspectRatio;
}
