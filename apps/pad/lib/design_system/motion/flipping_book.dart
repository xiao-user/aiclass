import 'dart:math' as math;

import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import '../tokens.dart';
import 'spring.dart';
import 'thinking_cover_material.dart';

/// 翻页的书：等 AI 的时候放在屏幕中间的加载动画。
///
/// 两个形态用同一套几何，可以单独用，也可以接起来用：
/// - [expanded] 为 false：一本摊开的书，四页错开四分之一拍轮流翻（"正在读、正在分析"）；
/// - [expanded] 为 true：书页从翻动的四页里一层层分出来，展开成半透明的扇面，慢慢地扫过去（"正在构思"）。
///
/// 中途把 [expanded] 从 false 改成 true，是同一本书接着翻、页子逐渐散开，不会重来；改回去则收拢。
/// 出现时从小到大弹出来（弹簧），同时就开始翻页。
///
/// **为什么是自绘**：页子绕书脊转动的透视、翻动时的弯曲、半透明页片，用一组纯 Dart 的几何
/// 就能画出来，不需要美术资源、不引入动画库，颜色和时长走令牌，"减少动态效果"时是一张静止的画
/// （书摊开，一页翻到一半；展开时是定格的扇面），放到鸿蒙上也一样能跑。
///
/// 大小固定：宽 [size]、高 [size] × [FlippingBook.aspect]。前后两段都是青绿渐变封面和半透明白色透光页片，
/// 不画厚度、阴影或字迹；材质色取 `ThinkingPalette`。
/// 画布透明，背景由父级决定。[playing] 可暂停 / 恢复，组件自行维护动画状态。
class FlippingBook extends StatefulWidget {
  const FlippingBook({
    super.key,
    this.expanded = false,
    this.size = AppSizes.loadingBook,
    this.playing = true,
    this.semanticsLabel,
  });

  /// false：书本翻页；true：展开成扇形。
  final bool expanded;

  /// 画面的宽。
  final double size;

  /// 是否播放。暂停时保留当前画面；初次暂停时直接显示静止形态。
  final bool playing;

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
  /// 2026-10-18 从 1250 拉长到 1500：等久了换成扇形那一下更像书页慢慢散开，不像两个动画在切换。
  static const Duration _expandDuration = Duration(milliseconds: 1500);
  static const Curve _expandCurve = Cubic(0.65, 0, 0.35, 1);

  final _clock = _BookClock();

  late final AnimationController _expand = AnimationController(
    vsync: this,
    value: widget.expanded ? 1 : 0,
  );
  late final AnimationController _enter = AnimationController(
    vsync: this,
    duration: AppSprings.gentle.duration,
  );
  late final Ticker _ticker = createTicker(_onTick);

  Duration? _last;
  bool _reduceMotion = false;
  bool _started = false;
  bool _running = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncMotion();
  }

  void _syncMotion() {
    final reduce = context.reduceMotion;
    final running =
        widget.playing && !reduce && TickerMode.valuesOf(context).enabled;
    final first = !_started;
    if (!first && running == _running && reduce == _reduceMotion) return;
    _started = true;
    _reduceMotion = reduce;
    _running = running;
    _last = null;
    if (reduce) {
      // 一张静止的画：书摊开，一页翻到一半
      _ticker.stop();
      _clock.freeze();
      _enter.value = 1;
      _expand.value = widget.expanded ? 1 : 0;
    } else if (running) {
      if (!_ticker.isActive) _ticker.start();
      if (_enter.value < 1 && !_enter.isAnimating) _enter.forward();
      final target = widget.expanded ? 1.0 : 0.0;
      if (_expand.value != target) {
        _expand.animateTo(
          target,
          duration: _expandDuration,
          curve: _expandCurve,
        );
      }
    } else {
      _ticker.stop();
      _enter.stop();
      _expand.stop();
      if (first) _enter.value = 1;
    }
  }

  @override
  void didUpdateWidget(FlippingBook oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.playing != widget.playing) _syncMotion();
    if (oldWidget.expanded == widget.expanded) return;
    final target = widget.expanded ? 1.0 : 0.0;
    if (!_running) {
      _expand.value = target;
    } else {
      _expand.animateTo(target, duration: _expandDuration, curve: _expandCurve);
    }
  }

  void _onTick(Duration elapsed) {
    final previous = _last;
    _last = elapsed;
    if (previous == null) return;
    final dt =
        (elapsed - previous).inMicroseconds / Duration.microsecondsPerSecond;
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
  static const double bookSeconds = 1.8;
  static const double fanSeconds = 3.2;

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

/// 前后两段共用的材质：封面渐变与半透明白色亮页，不用暗部制造厚度。
@immutable
class _BookPalette {
  const _BookPalette({
    required this.cyan,
    required this.mint,
    required this.light,
    required this.paper,
  });

  factory _BookPalette.of(BuildContext context) {
    final cover = ThinkingCoverMaterial.of(context);
    return _BookPalette(
      cyan: cover.cyan,
      mint: cover.mint,
      light: cover.light,
      paper: ThinkingPalette.white,
    );
  }

  final Color cyan;
  final Color mint;
  final Color light;
  final Color paper;

  @override
  bool operator ==(Object other) =>
      other is _BookPalette &&
      other.cyan == cyan &&
      other.mint == mint &&
      other.light == light &&
      other.paper == paper;

  @override
  int get hashCode => Object.hash(cyan, mint, light, paper);
}

// ---- 几何：长度单位是"一页的宽"，书脊在 x = 0，页子向两边各伸出 1 ----

/// 一页的高；单层封面比纸多出来的边。
const double _pageHeight = 1.42;
const double _coverMargin = 0.04;

/// 沿页宽切成多少片（弯曲的页子用折线逼近）。
const int _slices = 10;

/// 展开时七页在翻；书本形态四页可见，主角两页更清楚，辅助两页更透明。
const int _fanPages = 7;
const List<int> _heroPages = [0, 3];
const List<int> _bookPages = [0, 2, 3, 5];

/// 四张可见页每隔四分之一拍翻起，其余页展开时再分开；相位顺序不交叉。
const List<double> _bookOffsets = [0, 0, 0.25, 0.5, 0.5, 0.75, 0.75];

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

  static _Camera of(double expand) =>
      _Camera(distance: _lerp(4.4, 4, expand), lift: _lerp(0.34, 0.42, expand));
}

/// 一页在某个角度下的形状：从书脊出发，沿页宽 [_slices] 片累积弯曲。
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
      x += math.cos(angle) / _slices;
      z += math.sin(angle) / _slices;
      xs[i + 1] = x;
      zs[i + 1] = z;
    }
  }

  final List<double> xs = List.filled(_slices + 1, 0);
  final List<double> zs = List.filled(_slices + 1, 0);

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
    final pop = AppSprings.gentle.transform(entering);
    final fade = (entering / 0.35).clamp(0.0, 1.0);

    // 单位长度（一页的宽）的像素数：书连单层封面占画面宽的 83%
    final unit = size.width * 0.4;
    final bob = math.sin(clock.seconds * 2 * math.pi / _BookClock.floatSeconds);
    final scale = _lerp(0.78, 1, pop) * _lerp(1, 1.04, e);

    if (fade < 1) {
      // 整本书一起淡入；翻页本身从第一帧就开始。
      canvas.saveLayer(
        Offset.zero & size,
        Paint()..color = AppPalette.black.withValues(alpha: fade),
      );
    }
    canvas.save();
    canvas.translate(size.width / 2, size.height * 0.62 + bob * unit * 0.012);
    canvas.scale(unit * scale);

    _paintCover(canvas);
    _paintFlyingPages(canvas, e);

    canvas.restore();
    if (fade < 1) canvas.restore();
  }

  // ---- 单层渐变封面：颜色连续过渡，不加厚度或投影 ----

  void _paintCover(Canvas canvas) {
    const face = Rect.fromLTRB(
      -1 - _coverMargin,
      -_pageHeight / 2 - _coverMargin,
      1 + _coverMargin,
      _pageHeight / 2 + _coverMargin,
    );
    final shape = RSuperellipse.fromRectXY(face, 0.09, 0.09);
    canvas.save();
    canvas.clipRSuperellipse(shape);
    ThinkingCoverMaterial(
      cyan: palette.cyan,
      mint: palette.mint,
      light: palette.light,
    ).paint(canvas, face);
    canvas.restore();
  }

  // ---- 翻动的页子：书本形态四页，展开以后七页 ----

  void _paintFlyingPages(Canvas canvas, double e) {
    final camera = _Camera.of(e);
    final curl = _lerp(0.95, 1.25, e);
    final pages = <_Flyer>[];
    for (var k = 0; k < _fanPages; k++) {
      final hero = _heroPages.contains(k);
      final bookAlpha = hero ? 0.92 : (_bookPages.contains(k) ? 0.55 : 0.0);
      final offset = _lerp(_bookOffsets[k], k / _fanPages, e);
      final progress = (clock.phase + offset) % 1;
      final theta = math.pi * _flip(progress);
      // 书本形态更早渐隐、缓慢渐显；归零后才跨过循环边界，避免整片纸突然消失。
      // 1.8 秒的一拍里，渐显 360 ms、渐隐 540 ms；展开后两端各 416 ms。
      final fadeIn = _lerp(0.20, 0.13, e);
      final fadeOut = _lerp(0.30, 0.13, e);
      final visibility =
          _smootherStep(progress / fadeIn) *
          _smootherStep((1 - progress) / fadeOut);
      final alpha =
          visibility *
          (hero
              ? _lerp(bookAlpha, 0.70, e)
              : _lerp(bookAlpha, 0.58, math.pow(e, 1.3).toDouble()));
      if (alpha <= 0) continue;
      pages.add(_Flyer(_PageMesh(theta, curl), alpha));
    }
    // 离画面近的后画
    pages.sort((a, b) => a.mesh.height.compareTo(b.mesh.height));
    for (final page in pages) {
      _paintPage(canvas, page.mesh, camera, alpha: page.alpha);
    }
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
    required double alpha,
  }) {
    final path = _outline(mesh, camera);
    final bounds = path.getBounds();
    // 页片是白色透光层，亮度集中在上缘，底部逐渐透明；不是青色的实心纸。
    canvas.drawPath(
      path,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            palette.paper.withValues(alpha: 0.68 * alpha),
            palette.paper.withValues(alpha: 0.42 * alpha),
            palette.paper.withValues(alpha: 0.26 * alpha),
          ],
          stops: const [0, 0.55, 1],
        ).createShader(bounds),
    );
    // 很淡的白色柔边，提亮轮廓但不形成硬描边或落地阴影。
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.012
        ..strokeJoin = StrokeJoin.round
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 0.012)
        ..color = palette.paper.withValues(alpha: 0.16 * alpha),
    );
  }

  @override
  bool shouldRepaint(_BookPainter old) =>
      old.palette != palette ||
      old.clock != clock ||
      old.expand != expand ||
      old.enter != enter;
}

/// 一张正在翻的薄页片：形状与不透明度。
class _Flyer {
  const _Flyer(this.mesh, this.alpha);

  final _PageMesh mesh;
  final double alpha;
}

/// 翻一页的进度（0～1）→ 翻过的比例（0～1）：起落慢、中间快，像手把纸带过去。
double _flip(double t) => (1 - math.cos(math.pi * t)) / 2;

double _lerp(double a, double b, double t) => a + (b - a) * t;

/// 渐显 / 渐隐两端的速度和加速度都为零，中间保留清楚的半透明页片。
double _smootherStep(double t) {
  final clamped = t.clamp(0.0, 1.0);
  return clamped * clamped * clamped * (10 + clamped * (-15 + 6 * clamped));
}

/// 从 [from] 朝 [to] 走 [distance]，但不超过两点距离的 45%（边很短时圆角跟着变小）。
Offset _toward(Offset from, Offset to, double distance) {
  final delta = to - from;
  final length = delta.distance;
  if (length < 1e-9) return from;
  return from + delta * (math.min(distance, length * 0.45) / length);
}
