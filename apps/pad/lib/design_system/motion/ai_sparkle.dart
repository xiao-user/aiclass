import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import '../app_colors.dart';
import '../tokens.dart';
import 'spring.dart';

/// AI 的星光：一颗四角星居中，两颗小星错开着一闪一闪，主星轻轻呼吸、左右摇一点点。
///
/// 用在"AI 正在做什么"的一行（思考行、过程页），替掉转圈。一轮 [AppMotion.shimmer]（1.9 秒）；
/// 自绘（`CustomPainter` + 一个 `AnimationController`），纯 Dart，没有美术资源。
/// 画布透明，大小是 [size]（宽高相等）。[playing] 为 false、"减少动态效果"时是静止的一簇星光；
/// `TickerMode` 关闭（页面被盖住）时暂停。
class AiSparkle extends StatefulWidget {
  const AiSparkle({
    super.key,
    this.size = AppIconSizes.s,
    this.playing = true,
    this.semanticsLabel,
  });

  /// 画面的宽和高。
  final double size;

  /// 是否播放。
  final bool playing;

  /// 独立使用时的读屏文字；已有外部说明时省略。
  final String? semanticsLabel;

  @override
  State<AiSparkle> createState() => _AiSparkleState();
}

class _AiSparkleState extends State<AiSparkle>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: AppMotion.shimmer,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(AiSparkle oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.playing != widget.playing) _sync();
  }

  void _sync() {
    final run = widget.playing && !context.reduceMotion;
    if (run) {
      if (!_controller.isAnimating) _controller.repeat();
    } else {
      _controller.stop();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final live = widget.playing && !context.reduceMotion;
    final sparkle = SizedBox.square(
      dimension: widget.size,
      child: RepaintBoundary(
        child: CustomPaint(
          painter: _SparklePainter(
            animation: _controller,
            live: live,
            from: colors.primary,
            to: Color.lerp(colors.primary, ThinkingPalette.coverMint, 0.7)!,
          ),
        ),
      ),
    );
    final label = widget.semanticsLabel;
    return label == null
        ? ExcludeSemantics(child: sparkle)
        : Semantics(
            label: label,
            image: true,
            child: ExcludeSemantics(child: sparkle),
          );
  }
}

class _SparklePainter extends CustomPainter {
  _SparklePainter({
    required this.animation,
    required this.live,
    required this.from,
    required this.to,
  }) : super(repaint: animation);

  final Animation<double> animation;
  final bool live;
  final Color from;
  final Color to;

  /// 小星每一轮里"亮"的那一段占多长（0～1）。
  static const double _twinkleWidth = 0.55;

  @override
  void paint(Canvas canvas, Size size) {
    final t = live ? animation.value : 0.0;
    final w = size.width;

    // 主星：呼吸（大小）+ 轻轻摇
    final breath = 0.5 - 0.5 * math.cos(2 * math.pi * t);
    final main = live ? 0.9 + 0.1 * breath : 1.0;
    final sway = live ? math.sin(2 * math.pi * t) * 0.12 : 0.0;
    _star(
      canvas,
      center: Offset(w * 0.38, w * 0.6),
      radius: w * 0.34 * main,
      turn: sway,
      paint: Paint()
        ..shader = ui.Gradient.linear(
          Offset(w * 0.1, w * 0.3),
          Offset(w * 0.7, w * 0.9),
          [from, to],
        ),
    );

    // 两颗小星：一前一后亮起来、转一点、再暗下去
    _twinkle(
      canvas,
      center: Offset(w * 0.78, w * 0.22),
      radius: w * 0.17,
      level: live ? _pulse(t, 0.3) : 1.0,
    );
    _twinkle(
      canvas,
      center: Offset(w * 0.84, w * 0.76),
      radius: w * 0.1,
      level: live ? _pulse(t, 0.8) : 0.6,
    );
  }

  /// 一轮里以 [center]（0～1）为中心亮起、宽 [_twinkleWidth] 的一下，缓入缓出，值 0～1。
  static double _pulse(double t, double center) {
    var distance = (t - center).abs();
    if (distance > 0.5) distance = 1 - distance;
    final x = (1 - distance / (_twinkleWidth / 2)).clamp(0.0, 1.0);
    return x * x * (3 - 2 * x);
  }

  void _twinkle(
    Canvas canvas, {
    required Offset center,
    required double radius,
    required double level,
  }) {
    // 暗的时候留一点点（不让它消失得太干净），亮的时候一整颗
    final grown = 0.3 + 0.7 * level;
    _star(
      canvas,
      center: center,
      radius: radius * grown,
      turn: (1 - level) * 0.5,
      paint: Paint()..color = to.withValues(alpha: 0.35 + 0.65 * level),
    );
  }

  /// 四角星：尖角在上下左右，四条边向中心凹进去。[turn] 是旋转（弧度）。
  void _star(
    Canvas canvas, {
    required Offset center,
    required double radius,
    required double turn,
    required Paint paint,
  }) {
    final waist = radius * 0.2;
    final path = Path()
      ..moveTo(0, -radius)
      ..quadraticBezierTo(waist, -waist, radius, 0)
      ..quadraticBezierTo(waist, waist, 0, radius)
      ..quadraticBezierTo(-waist, waist, -radius, 0)
      ..quadraticBezierTo(-waist, -waist, 0, -radius)
      ..close();
    canvas
      ..save()
      ..translate(center.dx, center.dy)
      ..rotate(turn)
      ..drawPath(path, paint)
      ..restore();
  }

  @override
  bool shouldRepaint(_SparklePainter old) =>
      old.live != live || old.from != from || old.to != to;
}
