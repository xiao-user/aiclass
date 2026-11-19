import 'dart:math' as math;

import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import '../tokens.dart';
import 'spring.dart';
import 'thinking_cover_material.dart';

class FlippingBook extends StatefulWidget {
  const FlippingBook({
    super.key,
    this.expanded = false,
    this.size = AppSizes.loadingBook,
    this.playing = true,
    this.semanticsLabel,
  });

  final bool expanded;

  final double size;

  final bool playing;

  final String? semanticsLabel;

  static const double aspect = 0.9;

  @override
  State<FlippingBook> createState() => _FlippingBookState();
}

class _FlippingBookState extends State<FlippingBook>
    with TickerProviderStateMixin {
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

class _BookClock extends ChangeNotifier {
  static const double frozenPhase = 0.42;

  static const double startPhase = 0.25;

  static const double bookSeconds = 1.8;
  static const double fanSeconds = 3.2;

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

const double _pageHeight = 1.42;
const double _coverMargin = 0.04;

const int _slices = 10;

const int _fanPages = 7;
const List<int> _heroPages = [0, 3];
const List<int> _bookPages = [0, 2, 3, 5];

const List<double> _bookOffsets = [0, 0, 0.25, 0.5, 0.5, 0.75, 0.75];

class _Camera {
  const _Camera({required this.distance, required this.lift});

  final double distance;

  final double lift;

  double scale(double z) => distance / (distance - z);

  Offset project(double x, double v, double z) =>
      Offset(x * scale(z), v * scale(z) - lift * z);

  static _Camera of(double expand) =>
      _Camera(distance: _lerp(4.4, 4, expand), lift: _lerp(0.34, 0.42, expand));
}

class _PageMesh {
  _PageMesh(double theta, double curl) {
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

    final unit = size.width * 0.4;
    final bob = math.sin(clock.seconds * 2 * math.pi / _BookClock.floatSeconds);
    final scale = _lerp(0.78, 1, pop) * _lerp(1, 1.04, e);

    if (fade < 1) {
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
    pages.sort((a, b) => a.mesh.height.compareTo(b.mesh.height));
    for (final page in pages) {
      _paintPage(canvas, page.mesh, camera, alpha: page.alpha);
    }
  }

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

class _Flyer {
  const _Flyer(this.mesh, this.alpha);

  final _PageMesh mesh;
  final double alpha;
}

double _flip(double t) => (1 - math.cos(math.pi * t)) / 2;

double _lerp(double a, double b, double t) => a + (b - a) * t;

double _smootherStep(double t) {
  final clamped = t.clamp(0.0, 1.0);
  return clamped * clamped * clamped * (10 + clamped * (-15 + 6 * clamped));
}

Offset _toward(Offset from, Offset to, double distance) {
  final delta = to - from;
  final length = delta.distance;
  if (length < 1e-9) return from;
  return from + delta * (math.min(distance, length * 0.45) / length);
}
