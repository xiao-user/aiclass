import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import '../app_colors.dart';
import '../tokens.dart';
import 'spring.dart';

/// 翻页的书：等 AI 的时候放在屏幕中间的加载动画。
///
/// 两个形态用同一套几何，可以单独用，也可以接起来用：
/// - [expanded] 为 false：一本摊开的书，两页错开半拍轮流翻，一直翻下去（"正在读、正在分析"）；
/// - [expanded] 为 true：书页从翻动的两页里一层层分出来，展开成半透明的扇面，慢慢地扫过去（"正在构思"）。
///
/// 中途把 [expanded] 从 false 改成 true，是同一本书接着翻、页子逐渐散开，不会重来；改回去则收拢。
/// 出现时从小到大弹出来（弹簧），同时就开始翻页。
///
/// **为什么是自绘**：页子绕书脊转动的透视、翻动时的弯曲、半透明叠层，用一组纯 Dart 的几何
/// 就能画出来，不需要美术资源、不引入动画库，颜色和时长走令牌，"减少动态效果"时是一张静止的画
/// （书摊开，一页翻到一半；展开时是定格的扇面），放到鸿蒙上也一样能跑。
///
/// 大小固定：宽 [size]、高 [size] × [FlippingBook.aspect]。封面的薄荷到水青渐变取
/// `HubPalette.actionTop / actionBottom`，纸色跟随主题。
class FlippingBook extends StatefulWidget {
  const FlippingBook({
    super.key,
    this.expanded = false,
    this.size = AppSizes.loadingBook,
    this.semanticsLabel,
  });

  /// false：书本翻页；true：展开成扇形。
  final bool expanded;

  /// 画面的宽。
  final double size;

  /// 读屏文字；不传就不读（旁边通常已经有一句文字说明）。
  final String? semanticsLabel;

  /// 高 / 宽。上面留了翻起来的页子的高度。
  static const double aspect = 0.9;

  @override
  State<FlippingBook> createState() => _FlippingBookState();
}

class _FlippingBookState extends State<FlippingBook>
    with TickerProviderStateMixin {
  /// 展开 / 收拢用时：比一般的状态切换慢，页子要一层层分开才看得清。
  static const Duration _expandDuration = Duration(milliseconds: 1100);
  static const Curve _expandCurve = Cubic(0.65, 0, 0.35, 1);

  final _clock = _BookClock();

  late final AnimationController _expand = AnimationController(
    vsync: this,
    value: widget.expanded ? 1 : 0,
  );
  late final AnimationController _enter = AnimationController(
    vsync: this,
    duration: AppSprings.snappy.duration,
  );
  late final Ticker _ticker = createTicker(_onTick);

  Duration _last = Duration.zero;
  bool _reduceMotion = false;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduce = context.reduceMotion;
    if (_started && reduce == _reduceMotion) return;
    _started = true;
    _reduceMotion = reduce;
    if (reduce) {
      // 一张静止的画：书摊开，一页翻到一半
      _ticker.stop();
      _clock.freeze();
      _enter.value = 1;
      _expand.value = widget.expanded ? 1 : 0;
    } else {
      _last = Duration.zero;
      if (!_ticker.isActive) _ticker.start();
      if (_enter.value < 1 && !_enter.isAnimating) _enter.forward();
    }
  }

  @override
  void didUpdateWidget(FlippingBook oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.expanded == widget.expanded) return;
    final target = widget.expanded ? 1.0 : 0.0;
    if (_reduceMotion) {
      _expand.value = target;
    } else {
      _expand.animateTo(target, duration: _expandDuration, curve: _expandCurve);
    }
  }

  void _onTick(Duration elapsed) {
    final dt =
        (elapsed - _last).inMicroseconds / Duration.microsecondsPerSecond;
    _last = elapsed;
    // 页面被挡住、切到后台再回来时会有很大的间隔：不要让书一下子翻很多页
    _clock.advance(dt.clamp(0.0, 0.1), _expand.value);
  }

  @override
  void dispose() {
    _ticker.dispose();
    _expand.dispose();
    _enter.dispose();
    _clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final book = SizedBox(
      width: widget.size,
      height: widget.size * FlippingBook.aspect,
      child: RepaintBoundary(
        child: CustomPaint(
          painter: _BookPainter(
            clock: _clock,
            expand: _expand,
            enter: _enter,
            palette: _BookPalette.of(context),
          ),
        ),
      ),
    );
    final label = widget.semanticsLabel;
    return label == null
        ? ExcludeSemantics(child: book)
        : Semantics(
            label: label,
            image: true,
            child: ExcludeSemantics(child: book),
          );
  }
}

/// 翻页的节拍。时间不是直接读控制器，而是自己累加：展开时翻页速度会变慢，
/// 速度变了相位也不能跳，否则书页会瞬移。
class _BookClock extends ChangeNotifier {
  /// 静止画面（减少动态效果）停在哪一拍：一页翻到半空，另一页刚落下。
  static const double frozenPhase = 0.42;

  /// 开场的一拍：一页刚从右边抬起，另一页刚落在左边——出现的同时就能看见翻页。
  static const double startPhase = 0.25;

  /// 一页从右翻到左要多久：书本形态 / 扇形形态。
  static const double bookSeconds = 1.6;
  static const double fanSeconds = 2.8;

  /// 整本书上下轻轻浮动一个来回。
  static const double floatSeconds = 3.4;

  double phase = startPhase;
  double seconds = 0;

  void advance(double dt, double expand) {
    final period = bookSeconds + (fanSeconds - bookSeconds) * expand;
    phase = (phase + dt / period) % 1;
    seconds += dt;
    notifyListeners();
  }

  void freeze() {
    phase = frozenPhase;
    seconds = 0;
    notifyListeners();
  }
}

/// 一本书用到的颜色。
@immutable
class _BookPalette {
  const _BookPalette({
    required this.coverTop,
    required this.coverBottom,
    required this.paper,
    required this.ink,
    required this.glass,
    required this.glassDeep,
    required this.shadow,
  });

  factory _BookPalette.of(BuildContext context) {
    final scheme = context.colors;
    final dark = context.isDark;
    return _BookPalette(
      coverTop: HubPalette.actionTop,
      coverBottom: HubPalette.actionBottom,
      // 纸永远是浅的、字永远是深的：深色主题下书页也是微微压暗的白纸，不融进背景
      paper: dark
          ? Color.lerp(scheme.onSurface, scheme.surface, 0.1)!
          : scheme.surfaceContainerLowest,
      ink: dark ? scheme.surface : scheme.onSurface,
      glass: HubPalette.actionBottom,
      glassDeep: Color.lerp(
        HubPalette.actionBottom,
        const Color(0xFF000000),
        0.45,
      )!,
      shadow: dark ? const Color(0xFF000000) : scheme.onSurface,
    );
  }

  final Color coverTop;
  final Color coverBottom;
  final Color paper;

  /// 纸上的字、页边的线。
  final Color ink;

  /// 展开成扇形以后书页的色调，和书页侧立起来时的暗部（比 [glass] 深一档）。
  final Color glass;
  final Color glassDeep;
  final Color shadow;

  @override
  bool operator ==(Object other) =>
      other is _BookPalette &&
      other.coverTop == coverTop &&
      other.coverBottom == coverBottom &&
      other.paper == paper &&
      other.ink == ink &&
      other.glass == glass &&
      other.glassDeep == glassDeep &&
      other.shadow == shadow;

  @override
  int get hashCode =>
      Object.hash(coverTop, coverBottom, paper, ink, glass, glassDeep, shadow);
}

// ---- 几何：长度单位是"一页的宽"，书脊在 x = 0，页子向两边各伸出 1 ----

/// 一页的高；封面比纸多出来的边；封面的厚度。
const double _pageHeight = 1.28;
const double _coverMargin = 0.11;
const double _coverThickness = 0.07;

/// 沿页宽切成多少片（弯曲的页子用折线逼近）。
const int _slices = 10;

/// 展开时一共几页在翻；书本形态只有 [_heroPages] 里的两页可见。
const int _fanPages = 7;
const List<int> _heroPages = [0, 3];

/// 每页的相位偏移：书本形态下，除了两页主角，其余几页先和主角叠在一起（看不见），展开时才分开。
const List<double> _bookOffsets = [0, 0, 0, 0.5, 0.5, 0.5, 0.5];

/// 相机：页子抬起来时变大（透视）、往上抬（俯视的角度）。
class _Camera {
  const _Camera({required this.distance, required this.lift});

  /// 相机离书面的距离；越近，翻起来的页子越大。
  final double distance;

  /// 页子每抬高 1，在画面里往上移多少。
  final double lift;

  double scale(double z) => distance / (distance - z);

  Offset project(double x, double v, double z) =>
      Offset(x * scale(z), v * scale(z) - lift * z);

  static _Camera of(double expand) => _Camera(
    distance: _lerp(4.4, 3.5, expand),
    lift: _lerp(0.34, 0.5, expand),
  );
}

/// 一页在某个角度下的形状：从书脊出发，沿页宽 [_slices] 片，每片的方向是 [angles]。
class _PageMesh {
  _PageMesh(double theta, double curl) {
    // 弯曲：外缘比靠书脊的一侧转得快（像手捏着外角翻），翻到一半时弯得最厉害，平放时是平的
    final bend = curl * math.sin(theta);
    var x = 0.0;
    var z = 0.0;
    xs[0] = 0;
    zs[0] = 0;
    for (var i = 0; i < _slices; i++) {
      final u = (i + 0.5) / _slices;
      final angle = theta + bend * (u - 0.5);
      angles[i] = angle;
      x += math.cos(angle) / _slices;
      z += math.sin(angle) / _slices;
      xs[i + 1] = x;
      zs[i + 1] = z;
    }
  }

  final List<double> xs = List.filled(_slices + 1, 0);
  final List<double> zs = List.filled(_slices + 1, 0);
  final List<double> angles = List.filled(_slices, 0);

  /// 页面上离书脊 [u]（0～1）、离页面中线 [v] 的那一点，投影到画面上。
  Offset at(double u, double v, _Camera camera) {
    final f = (u * _slices).clamp(0.0, _slices.toDouble());
    final i = math.min(f.floor(), _slices - 1);
    final t = f - i;
    return camera.project(
      _lerp(xs[i], xs[i + 1], t),
      v,
      _lerp(zs[i], zs[i + 1], t),
    );
  }

  /// 外缘离画面的"高度"，用来给页子排前后。
  double get height => zs[_slices];
}

/// 光从左上前方来（单位向量，x 朝右、z 朝向观众）；侧立的页子最多被压暗这么多。
const Offset _light = Offset(-0.4, 0.92);
const double _shade = 0.17;

/// 纸上的几行字：离页面中线的位置、从离书脊多远写到多远、粗细。
const List<({double v, double from, double to, double weight})> _textLines = [
  (v: -0.42, from: 0.17, to: 0.55, weight: 1.7),
  (v: -0.27, from: 0.17, to: 0.86, weight: 1),
  (v: -0.15, from: 0.17, to: 0.78, weight: 1),
  (v: -0.03, from: 0.17, to: 0.88, weight: 1),
  (v: 0.09, from: 0.17, to: 0.7, weight: 1),
  (v: 0.21, from: 0.17, to: 0.84, weight: 1),
  (v: 0.33, from: 0.17, to: 0.5, weight: 1),
];

class _BookPainter extends CustomPainter {
  _BookPainter({
    required this.clock,
    required this.expand,
    required this.enter,
    required this.palette,
  }) : super(repaint: Listenable.merge([clock, expand, enter]));

  final _BookClock clock;
  final Animation<double> expand;
  final Animation<double> enter;
  final _BookPalette palette;

  @override
  void paint(Canvas canvas, Size size) {
    final e = expand.value.clamp(0.0, 1.0);
    final entering = enter.value;
    final pop = AppSprings.snappy.transform(entering);
    final fade = (entering / 0.35).clamp(0.0, 1.0);

    // 单位长度（一页的宽）的像素数：书连封面占画面宽的 88%
    final unit = size.width * 0.4;
    final bob = math.sin(clock.seconds * 2 * math.pi / _BookClock.floatSeconds);
    final scale = _lerp(0.55, 1, pop) * _lerp(1, 1.08, e);

    if (fade < 1) {
      // 淡入时整本书先画进一个离屏层。层要比画面框大一圈：光晕和影子比框大，层只有框那么大的话，
      // 它们会被硬切在框上，淡入结束（不再用离屏层）的那一帧又突然放开
      canvas.saveLayer(
        (Offset.zero & size).inflate(unit * 2),
        Paint()..color = Color.fromRGBO(0, 0, 0, fade),
      );
    }
    canvas.save();
    canvas.translate(size.width / 2, size.height * 0.6 + bob * unit * 0.03);
    canvas.scale(unit * scale);

    _paintGlow(canvas, e);
    _paintCover(canvas, e);
    _paintStack(canvas, e, left: true);
    _paintStack(canvas, e, left: false);
    _paintFlyingPages(canvas, e);

    canvas.restore();
    if (fade < 1) canvas.restore();
  }

  // ---- 背景光和落在桌面上的影子 ----

  void _paintGlow(Canvas canvas, double e) {
    final glow = Rect.fromCircle(center: const Offset(0, -0.1), radius: 1.75);
    canvas.drawRect(
      glow,
      Paint()
        ..shader = ui.Gradient.radial(glow.center, glow.width / 2, [
          palette.glass.withValues(alpha: 0.2 + 0.16 * e),
          palette.glass.withValues(alpha: 0),
        ]),
    );
    canvas.drawOval(
      Rect.fromCenter(
        center: const Offset(0, _pageHeight / 2 + 0.3),
        width: 2.5,
        height: 0.3,
      ),
      Paint()
        ..color = palette.shadow.withValues(alpha: 0.16)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 0.1),
    );
  }

  // ---- 封面：下面一层是厚度，上面是渐变的面 ----

  void _paintCover(Canvas canvas, double e) {
    final dim = _lerp(1, 0.55, e);
    const face = Rect.fromLTRB(
      -1 - _coverMargin,
      -_pageHeight / 2 - _coverMargin * 0.8,
      1 + _coverMargin,
      _pageHeight / 2 + _coverMargin,
    );
    const radius = 0.13;
    canvas.drawRSuperellipse(
      RSuperellipse.fromRectXY(
        face.shift(const Offset(0, _coverThickness)),
        radius,
        radius,
      ),
      Paint()
        ..color = Color.lerp(
          palette.coverBottom,
          const Color(0xFF000000),
          0.28,
        )!.withValues(alpha: dim),
    );
    canvas.drawRSuperellipse(
      RSuperellipse.fromRectXY(face, radius, radius),
      Paint()
        ..shader = ui.Gradient.linear(face.topLeft, face.bottomRight, [
          palette.coverTop.withValues(alpha: dim),
          palette.coverBottom.withValues(alpha: dim),
        ]),
    );
    // 封面上沿一道细高光
    canvas.drawRSuperellipse(
      RSuperellipse.fromRectXY(face.deflate(0.012), radius, radius),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.02
        ..color = const Color(0xFFFFFFFF).withValues(alpha: 0.35 * dim),
    );
  }

  // ---- 左右两叠静止的书页 ----

  void _paintStack(Canvas canvas, double e, {required bool left}) {
    const camera = _Camera(distance: 4.4, lift: 0);
    final mesh = _PageMesh(left ? math.pi : 0, 0);
    final alpha = _lerp(1, 0.72, e);
    // 下面几层只露出一条纸边，让人看出是一叠
    for (var layer = 2; layer >= 0; layer--) {
      canvas.save();
      canvas.translate((left ? -1 : 1) * layer * 0.012, layer * 0.024);
      _paintPage(
        canvas,
        mesh,
        camera,
        paper: Color.lerp(palette.paper, palette.ink, layer * 0.05)!,
        alpha: alpha,
        outline: true,
      );
      canvas.restore();
    }
    // 书脊两侧的暗部
    final path = _outline(mesh, camera);
    final dir = left ? -1.0 : 1.0;
    canvas.drawPath(
      path,
      Paint()
        ..shader = ui.Gradient.linear(Offset.zero, Offset(dir * 0.36, 0), [
          palette.shadow.withValues(alpha: 0.2 * alpha),
          palette.shadow.withValues(alpha: 0),
        ]),
    );
    _paintText(canvas, mesh, camera, alpha: 0.2 * (1 - e) * alpha);
  }

  // ---- 翻动的页子：书本形态两页，展开以后七页 ----

  void _paintFlyingPages(Canvas canvas, double e) {
    final camera = _Camera.of(e);
    final curl = _lerp(0.95, 1.25, e);
    final pages = <_Flyer>[];
    for (var k = 0; k < _fanPages; k++) {
      final hero = _heroPages.contains(k);
      final offset = _lerp(_bookOffsets[k], k / _fanPages, e);
      final progress = (clock.phase + offset) % 1;
      final theta = math.pi * _flip(progress);
      // 主角从不透明的纸慢慢变成半透明；其余的页子随展开逐渐出现
      final alpha = hero
          ? _lerp(1, 0.62, e)
          : 0.55 * math.pow(e, 1.3).toDouble();
      if (alpha < 0.01) continue;
      pages.add(_Flyer(_PageMesh(theta, curl), alpha, theta));
    }
    // 离画面近的后画
    pages.sort((a, b) => a.mesh.height.compareTo(b.mesh.height));
    for (final page in pages) {
      _paintFlyer(canvas, page, camera, e);
    }
  }

  void _paintFlyer(Canvas canvas, _Flyer page, _Camera camera, double e) {
    final mesh = page.mesh;
    final lift = math.sin(page.theta);
    final paper = Color.lerp(palette.paper, palette.glass, 0.45 * e)!;
    // 页子投在下面书页上的影子：只有书本形态有，抬得越高越淡越散
    if (e < 0.6 && lift > 0.05) {
      canvas.save();
      canvas.translate(-0.04 * lift, 0.07 * lift);
      canvas.drawPath(
        _outline(mesh, camera),
        Paint()
          ..color = palette.shadow.withValues(
            alpha: 0.1 * lift * (1 - e / 0.6) * page.alpha,
          )
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, 0.05 + 0.06 * lift),
      );
      canvas.restore();
    }
    _paintPage(
      canvas,
      mesh,
      camera,
      paper: paper,
      alpha: page.alpha,
      outline: true,
      shaded: true,
      glassEdge: e,
      shadeColor: Color.lerp(palette.shadow, palette.glassDeep, e)!,
      shade: _lerp(_shade, _shade * 0.6, e),
    );
    // 页子侧立起来时字挤成一排横杠，不好看：越接近侧立字越淡
    final edgeOn = math.pow(lift, 8).toDouble();
    _paintText(
      canvas,
      mesh,
      camera,
      alpha: 0.16 * (1 - e) * page.alpha * (1 - edgeOn),
    );
  }

  // ---- 一页 ----

  /// 把页面的轮廓取出来：上沿、下沿各 [_slices] + 1 个点，外侧的两个角圆一点。
  Path _outline(_PageMesh mesh, _Camera camera) {
    final top = [
      for (var i = 0; i <= _slices; i++)
        mesh.at(i / _slices, -_pageHeight / 2, camera),
    ];
    final bottom = [
      for (var i = 0; i <= _slices; i++)
        mesh.at(i / _slices, _pageHeight / 2, camera),
    ];
    final r = 0.09 * camera.scale(mesh.zs[_slices]);
    final path = Path()..moveTo(top[0].dx, top[0].dy);
    for (var i = 1; i < _slices; i++) {
      path.lineTo(top[i].dx, top[i].dy);
    }
    final outerTop = top[_slices];
    final a = _toward(outerTop, top[_slices - 1], r);
    final b = _toward(outerTop, bottom[_slices], r);
    path
      ..lineTo(a.dx, a.dy)
      ..quadraticBezierTo(outerTop.dx, outerTop.dy, b.dx, b.dy);
    final outerBottom = bottom[_slices];
    final c = _toward(outerBottom, top[_slices], r);
    final d = _toward(outerBottom, bottom[_slices - 1], r);
    path
      ..lineTo(c.dx, c.dy)
      ..quadraticBezierTo(outerBottom.dx, outerBottom.dy, d.dx, d.dy);
    for (var i = _slices - 2; i >= 0; i--) {
      path.lineTo(bottom[i].dx, bottom[i].dy);
    }
    return path..close();
  }

  void _paintPage(
    Canvas canvas,
    _PageMesh mesh,
    _Camera camera, {
    required Color paper,
    required double alpha,
    bool outline = false,
    bool shaded = false,
    double glassEdge = 0,
    Color? shadeColor,
    double shade = _shade,
  }) {
    final path = _outline(mesh, camera);
    final fill = Paint();
    final bounds = path.getBounds();
    if (shaded && bounds.width > 0.001) {
      // 每一片按朝向打光：正对着光最亮，侧立起来最暗；用一条横向渐变画出来，片与片之间没有接缝
      final colors = <Color>[];
      final stops = <double>[];
      var previous = 0.0;
      for (var i = 0; i < _slices; i++) {
        final angle = mesh.angles[i];
        final facing =
            (-math.sin(angle) * _light.dx + math.cos(angle) * _light.dy)
                .abs()
                .clamp(0.0, 1.0);
        colors.add(
          Color.lerp(
            paper,
            shadeColor ?? palette.shadow,
            shade * (1 - facing),
          )!.withValues(alpha: alpha),
        );
        final centre = camera
            .project(
              (mesh.xs[i] + mesh.xs[i + 1]) / 2,
              0,
              (mesh.zs[i] + mesh.zs[i + 1]) / 2,
            )
            .dx;
        final stop = ((centre - bounds.left) / bounds.width).clamp(0.0, 1.0);
        stops.add(math.max(stop, previous));
        previous = stops.last;
      }
      fill.shader = ui.Gradient.linear(
        bounds.centerLeft,
        bounds.centerRight,
        colors,
        stops,
      );
    } else {
      fill.color = paper.withValues(alpha: alpha);
    }
    canvas.drawPath(path, fill);
    if (outline) {
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.018
          ..strokeJoin = StrokeJoin.round
          ..color = Color.lerp(
            palette.ink.withValues(alpha: 0.12 * alpha),
            palette.glass.withValues(alpha: 0.7 * alpha),
            glassEdge,
          )!,
      );
    }
  }

  /// 纸上的几行字：和纸一起弯、一起变形。
  void _paintText(
    Canvas canvas,
    _PageMesh mesh,
    _Camera camera, {
    required double alpha,
  }) {
    if (alpha < 0.01) return;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..color = palette.ink.withValues(alpha: alpha);
    const width = 0.032;
    for (final line in _textLines) {
      final path = Path();
      const steps = 6;
      for (var i = 0; i <= steps; i++) {
        final u = _lerp(line.from, line.to, i / steps);
        final p = mesh.at(u, line.v, camera);
        i == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
      }
      canvas.drawPath(path, paint..strokeWidth = width * line.weight);
    }
  }

  @override
  bool shouldRepaint(_BookPainter old) =>
      old.palette != palette ||
      old.clock != clock ||
      old.expand != expand ||
      old.enter != enter;
}

/// 一页正在翻的页子：形状、不透明度、翻到了多少度（0 = 平放在右边，π = 平放在左边）。
class _Flyer {
  const _Flyer(this.mesh, this.alpha, this.theta);

  final _PageMesh mesh;
  final double alpha;
  final double theta;
}

/// 翻一页的进度（0～1）→ 翻过的比例（0～1）：起落慢、中间快，像手把纸带过去。
double _flip(double t) => (1 - math.cos(math.pi * t)) / 2;

double _lerp(double a, double b, double t) => a + (b - a) * t;

/// 从 [from] 朝 [to] 走 [distance]，但不超过两点距离的 45%（边很短时圆角跟着变小）。
Offset _toward(Offset from, Offset to, double distance) {
  final delta = to - from;
  final length = delta.distance;
  if (length < 1e-9) return from;
  return from + delta * (math.min(distance, length * 0.45) / length);
}
