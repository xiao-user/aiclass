import 'dart:math' as math;

import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import '../tokens.dart';
import 'flipping_book.dart';
import 'spring.dart';

/// 书页里的光：等 AI 的一本书，光从书页缝里升起来。
///
/// 和 [FlippingBook] 是同一本书（同样的翻页、入场、暂停和"减少动态效果"处理），
/// 在书的上下各加一层光：
/// - 书后面是一圈很淡的环境光；
/// - 书前面是书页开口的一线亮边、从书脊升起的光雾，和几颗慢慢升起的光点。
///
/// 过程页的主视觉就是这本书本身，没有大星光（2026-10-19：用户反馈星光出现在
/// 书页上方太突兀，要完全去掉；光从书里出来才是一个整体）。
///
/// 大小固定：宽 [size]，高 [size] × [BookGlow.aspect]（1.22：书 0.9 + 上方升起的光 0.32）。
/// 画布透明，背景由父级决定。[playing] 为 false 时暂停；初次暂停时是完整的光，
/// 不是暗的；"减少动态效果"时是一张静止的画（书定格、光完整、光点停在半空）。
/// `TickerMode` 关闭时暂停，恢复时不追赶隐藏期间的时间。
class BookGlow extends StatefulWidget {
  const BookGlow({
    super.key,
    this.size = AppSizes.loadingBook,
    this.playing = true,
    this.semanticsLabel,
  });

  /// 画面的宽。
  final double size;

  /// 是否播放。暂停时保留当前画面；初次暂停时直接显示完整的光。
  final bool playing;

  /// 独立使用时的读屏文字；不传就不读（旁边通常已经有一句文字说明）。
  final String? semanticsLabel;

  /// 高 / 宽：书 + 上方升起的光。
  static const double aspect = 1.22;

  @override
  State<BookGlow> createState() => _BookGlowState();
}

class _BookGlowState extends State<BookGlow>
    with SingleTickerProviderStateMixin {
  /// 静止画面停在哪一刻：光已经完全升起，几颗光点停在半空。
  static const double _stillSeconds = 4.2;

  final _clock = _GlowClock();
  late final Ticker _ticker = createTicker(_onTick);

  Duration? _last;
  bool _started = false;
  bool _running = false;
  bool _reduceMotion = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncMotion();
  }

  @override
  void didUpdateWidget(BookGlow oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.playing != widget.playing) _syncMotion();
  }

  void _syncMotion() {
    final reduce = context.reduceMotion;
    final running =
        widget.playing && !reduce && TickerMode.valuesOf(context).enabled;
    final first = !_started;
    if (!first && running == _running && reduce == _reduceMotion) return;
    _started = true;
    _running = running;
    _reduceMotion = reduce;
    _last = null;
    if (reduce) {
      _ticker.stop();
      _clock.freeze(_stillSeconds);
    } else if (running) {
      if (!_ticker.isActive) _ticker.start();
    } else {
      _ticker.stop();
      if (first) _clock.freeze(_stillSeconds);
    }
  }

  void _onTick(Duration elapsed) {
    final previous = _last;
    _last = elapsed;
    if (previous == null) return;
    final dt =
        (elapsed - previous).inMicroseconds / Duration.microsecondsPerSecond;
    // 页面被挡住、切到后台再回来时会有很大的间隔：不要让光点一下子跳很远
    _clock.advance(dt.clamp(0.0, 0.1));
  }

  @override
  void dispose() {
    _ticker.dispose();
    _clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final w = widget.size;
    final bookH = w * FlippingBook.aspect;
    final height = w * BookGlow.aspect;
    final bookTopY = height - bookH;
    final content = SizedBox(
      width: w,
      height: height,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          // 书页后面的环境光：只在书的上方和两侧看得见
          Positioned.fill(
            child: IgnorePointer(
              child: CustomPaint(
                painter: _AmbientPainter(
                  clock: _clock,
                  unit: w,
                  bookTopY: bookTopY,
                  bookH: bookH,
                ),
              ),
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: FlippingBook(size: w, playing: widget.playing),
          ),
          // 书页缝里的光：画在书的上面，像从书脊和页缝里透出来
          Positioned.fill(
            child: IgnorePointer(
              child: CustomPaint(
                painter: _GutterPainter(
                  clock: _clock,
                  unit: w,
                  bookTopY: bookTopY,
                  bookH: bookH,
                ),
              ),
            ),
          ),
        ],
      ),
    );
    final label = widget.semanticsLabel;
    return label == null
        ? ExcludeSemantics(child: content)
        : Semantics(
            label: label,
            image: true,
            child: ExcludeSemantics(child: content),
          );
  }
}

/// 光的时钟。和书自己的 `_BookClock` 分开：书收起 / 展开时翻页速度会变，
/// 光不需要跟着变，只要一直往上走。
class _GlowClock extends ChangeNotifier {
  double seconds = 0;

  void advance(double dt) {
    seconds += dt;
    notifyListeners();
  }

  void freeze(double at) {
    seconds = at;
    notifyListeners();
  }
}

/// 书页后面的环境光。
class _AmbientPainter extends CustomPainter {
  _AmbientPainter({
    required this.clock,
    required this.unit,
    required this.bookTopY,
    required this.bookH,
  }) : super(repaint: clock);

  final _GlowClock clock;
  final double unit;
  final double bookTopY;
  final double bookH;

  @override
  void paint(Canvas canvas, Size size) {
    final t = clock.seconds;
    final glow = _smooth(((t - 0.15) / 1.7).clamp(0.0, 1.0));
    final breathe = _breathe(t);
    final center = Offset(size.width / 2, bookTopY + bookH * 0.42);
    final radius = unit * 0.55;
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..shader = RadialGradient(
          colors: [
            ThinkingPalette.coverMint.withValues(
              alpha: 0.16 * glow * breathe,
            ),
            ThinkingPalette.coverMint.withValues(alpha: 0),
          ],
        ).createShader(Rect.fromCircle(center: center, radius: radius)),
    );
  }

  @override
  bool shouldRepaint(_AmbientPainter old) =>
      old.unit != unit || old.bookTopY != bookTopY || old.bookH != bookH;
}

/// 从书页缝里透出来的光：书页开口处最亮，向上的光雾逐渐散开，再加几颗光点。
class _GutterPainter extends CustomPainter {
  _GutterPainter({
    required this.clock,
    required this.unit,
    required this.bookTopY,
    required this.bookH,
  }) : super(repaint: clock);

  final _GlowClock clock;
  final double unit;
  final double bookTopY;
  final double bookH;

  @override
  void paint(Canvas canvas, Size size) {
    final t = clock.seconds;
    final glow = _smooth(((t - 0.15) / 1.7).clamp(0.0, 1.0));
    final breathe = _breathe(t);
    final strength = glow * breathe;
    final cx = size.width / 2;
    final sourceY = bookTopY + unit * 0.27;
    final topY = unit * 0.05;

    // 书页开口的一线亮边：光的源头，不让光雾看起来像悬空的一团
    final rim = Rect.fromCenter(
      center: Offset(cx, sourceY - unit * 0.005),
      width: unit * 0.50,
      height: unit * 0.075,
    );
    canvas.drawOval(
      rim,
      Paint()
        ..shader = RadialGradient(
          colors: [
            ThinkingPalette.white.withValues(alpha: 0.36 * strength),
            ThinkingPalette.white.withValues(alpha: 0),
          ],
        ).createShader(rim)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, unit * 0.010),
    );

    // 书脊处的光晕：落在封面和翻动的页片上，让光看起来是从书里出来的
    final bloom = Rect.fromCircle(
      center: Offset(cx, sourceY - unit * 0.03),
      radius: unit * 0.32,
    );
    canvas.drawOval(
      bloom,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(0, 0.3),
          radius: 0.75,
          colors: [
            ThinkingPalette.white.withValues(alpha: 0.34 * strength),
            ThinkingPalette.coverMint.withValues(alpha: 0.16 * strength),
            ThinkingPalette.coverMint.withValues(alpha: 0),
          ],
          stops: const [0, 0.42, 1],
        ).createShader(bloom)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, unit * 0.05),
    );

    // 外层：散开的光雾
    _plume(
      canvas,
      cx: cx,
      baseY: sourceY,
      topY: topY,
      halfBase: unit * 0.16,
      halfTop: unit * 0.08,
      paint: Paint()
        ..shader = _plumeShader(
          top: topY,
          height: sourceY - topY,
          color: ThinkingPalette.coverMint,
          alpha: 0.20 * strength,
        )
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, unit * 0.020),
    );
    // 内层：靠近书脊的亮芯
    _plume(
      canvas,
      cx: cx,
      baseY: sourceY,
      topY: topY,
      halfBase: unit * 0.075,
      halfTop: unit * 0.03,
      paint: Paint()
        ..shader = _plumeShader(
          top: topY,
          height: sourceY - topY,
          color: ThinkingPalette.white,
          alpha: 0.36 * strength,
        )
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, unit * 0.010),
    );

    // 光点：从书页间升起，越往上越淡
    for (var i = 0; i < 6; i++) {
      final period = 2.8 + (i % 3) * 0.42;
      final phase = ((t / period) + i / 6) % 1;
      final travel = _easeInOut(phase);
      final start = sourceY - unit * 0.02;
      final end = topY + unit * 0.02;
      final y = start + (end - start) * travel;
      final sway =
          math.sin(phase * 2 * math.pi + i * 2.1) *
          unit *
          0.09 *
          (1 - phase * 0.35);
      final x = cx + sway + ((i - 2.5) / 2.5) * unit * 0.035;
      final fade = math
          .pow(math.sin(math.pi * phase).clamp(0.0, 1.0), 1.4)
          .toDouble();
      final alpha = fade * 0.85 * strength;
      if (alpha <= 0.005) continue;
      final radius = unit * (0.0065 + 0.0035 * ((i % 3) / 2));
      final color = Color.lerp(
        ThinkingPalette.coverMint,
        ThinkingPalette.coverCyan,
        (i % 4) / 3,
      )!;
      canvas.drawCircle(
        Offset(x, y),
        radius * 2.6,
        Paint()
          ..color = color.withValues(alpha: alpha * 0.45)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, radius * 1.6),
      );
      canvas.drawCircle(
        Offset(x, y),
        radius,
        Paint()
          ..color = ThinkingPalette.white.withValues(alpha: alpha)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, radius * 0.6),
      );
    }
  }

  Shader _plumeShader({
    required double top,
    required double height,
    required Color color,
    required double alpha,
  }) {
    final rect = Rect.fromLTRB(0, top, 1, top + height);
    return LinearGradient(
      begin: Alignment.bottomCenter,
      end: Alignment.topCenter,
      colors: [
        color.withValues(alpha: alpha),
        color.withValues(alpha: alpha * 0.55),
        color.withValues(alpha: 0),
      ],
      stops: const [0, 0.35, 1],
    ).createShader(rect);
  }

  void _plume(
    Canvas canvas, {
    required double cx,
    required double baseY,
    required double topY,
    required double halfBase,
    required double halfTop,
    required Paint paint,
  }) {
    final midY = (baseY + topY) / 2;
    final halfMid = (halfBase + halfTop) * 0.72;
    final path = Path()
      ..moveTo(cx - halfBase, baseY)
      ..cubicTo(
        cx - halfBase,
        midY,
        cx - halfMid,
        midY,
        cx - halfTop,
        topY,
      )
      ..lineTo(cx + halfTop, topY)
      ..cubicTo(
        cx + halfMid,
        midY,
        cx + halfBase,
        midY,
        cx + halfBase,
        baseY,
      )
      ..close();
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(_GutterPainter old) =>
      old.unit != unit || old.bookTopY != bookTopY || old.bookH != bookH;
}

/// 光的呼吸：两个不同长度的正弦叠在一起，不会和 1.8 秒的翻页节奏一起打拍子。
double _breathe(double t) =>
    0.84 +
    0.10 * math.sin(t * 2 * math.pi / 3.7) +
    0.06 * math.sin(t * 2 * math.pi / 5.3 + 1.1);

double _smooth(double t) {
  final x = t.clamp(0.0, 1.0);
  return x * x * (3 - 2 * x);
}

/// 光点上升：起落慢、中间快。
double _easeInOut(double t) => t < 0.5
    ? 4 * t * t * t
    : 1 - math.pow(-2 * t + 2, 3).toDouble() / 2;
