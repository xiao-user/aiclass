import 'dart:math' as math;

import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import '../tokens.dart';
import 'spring.dart';
import 'thinking_cover_material.dart';

/// 构思题目时的透光页片：沿圆柱环绕中轴从右向左旋转，两侧渐隐并连续循环。
///
/// 与翻页书封面共用渐变材质，纯 Dart 自绘；没有底板、文字或投影。
/// 减少动态效果时保留静止透视形态。通常与 `ThinkingView` 的说明搭配。
/// 画布透明，背景由父级决定。[playing] 可暂停 / 恢复，组件自行维护旋转相位。
class RotatingPages extends StatefulWidget {
  const RotatingPages({
    super.key,
    this.size = AppSizes.loadingPages,
    this.playing = true,
    this.semanticsLabel,
  });

  /// 画面的宽；高为宽乘以 [aspect]。
  final double size;

  /// 是否播放。暂停时保留当前画面；初次暂停时直接显示静止形态。
  final bool playing;

  /// 独立使用时的读屏文字；已有外部说明时可省略。
  final String? semanticsLabel;
  static const double aspect = 0.6;

  @override
  State<RotatingPages> createState() => _RotatingPagesState();
}

class _RotatingPagesState extends State<RotatingPages>
    with SingleTickerProviderStateMixin {
  final _clock = _PagesClock();
  late final Ticker _ticker = createTicker(_onTick);
  Duration? _last;
  bool _running = false;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncMotion();
  }

  void _syncMotion() {
    final reduce = context.reduceMotion;
    final running =
        widget.playing && !reduce && TickerMode.valuesOf(context).enabled;
    if (reduce) {
      _clock.freeze();
    } else if (!_started && !running) {
      _clock.finishEntrance();
    }
    _started = true;
    if (running == _running) return;
    _running = running;
    _last = null;
    if (running) {
      _ticker.start();
    } else {
      _ticker.stop();
    }
  }

  @override
  void didUpdateWidget(RotatingPages oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.playing != widget.playing) _syncMotion();
  }

  void _onTick(Duration elapsed) {
    final previous = _last;
    _last = elapsed;
    if (previous == null) return;
    final delta =
        (elapsed - previous).inMicroseconds / Duration.microsecondsPerSecond;
    // 恢复前台时不追赶错过的帧。
    _clock.advance(delta.clamp(0.0, 0.1));
  }

  @override
  void dispose() {
    _ticker.dispose();
    _clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final pages = SizedBox(
      width: widget.size,
      height: widget.size * RotatingPages.aspect,
      child: RepaintBoundary(
        child: CustomPaint(
          painter: _PagesPainter(
            clock: _clock,
            material: ThinkingCoverMaterial.of(context),
          ),
        ),
      ),
    );
    return widget.semanticsLabel == null
        ? ExcludeSemantics(child: pages)
        : Semantics(
            label: widget.semanticsLabel,
            image: true,
            child: ExcludeSemantics(child: pages),
          );
  }
}

class _PagesClock extends ChangeNotifier {
  static const double period = 1.6;
  double phase = 0;
  double entering = 0;

  void advance(double delta) {
    phase = (phase + delta / period) % 1;
    final enterSeconds =
        AppMotion.slow.inMicroseconds / Duration.microsecondsPerSecond;
    entering = (entering + delta / enterSeconds).clamp(0.0, 1.0);
    notifyListeners();
  }

  void freeze() {
    phase = 0;
    entering = 1;
    notifyListeners();
  }

  void finishEntrance() {
    entering = 1;
    notifyListeners();
  }
}

/// 同一个圆柱环上的径向页片。正面半周约八张可见，背面完全隐去。
const _panelCount = 16;
const _pitch = 2 * math.pi / _panelCount;
const _innerRadius = 0.20;
const _outerRadius = 0.44;
const _halfHeight = 0.15;
const _cameraDistance = 1.0;

class _RotatingPanel {
  const _RotatingPanel(this.angle);

  final double angle;
  double get depth => math.cos(angle);

  /// 两侧进入 / 离开可见半周时，透明度及变化速度都连续到零。
  double get alpha =>
      0.82 *
      (0.35 + depth * 0.65) *
      _smootherStep((depth / 0.36).clamp(0.0, 1.0));

  Offset project(double radius, double height) {
    final z = radius * depth;
    final scale = _cameraDistance / (_cameraDistance - z);
    return Offset(radius * math.sin(angle) * scale, height * scale);
  }

  Path get path => _roundedPanel([
    project(_outerRadius, -_halfHeight),
    project(_innerRadius, -_halfHeight),
    project(_innerRadius, _halfHeight),
    project(_outerRadius, _halfHeight),
  ]);
}

class _PagesPainter extends CustomPainter {
  _PagesPainter({required this.clock, required this.material})
    : super(repaint: clock);

  final _PagesClock clock;
  final ThinkingCoverMaterial material;

  @override
  void paint(Canvas canvas, Size size) {
    // 轴心、半径与高度固定，只推进角度；不会让两侧同时展开 / 收拢。
    canvas.save();
    canvas.translate(size.width / 2, size.height / 2);
    canvas.scale(size.width);
    final enter = AppMotion.standard.transform(clock.entering);
    // 16 张均匀排列的页片，每个节拍向左推进两个间隔；环尾接回环首时画面一致。
    final panels = [
      for (var index = 0; index < _panelCount; index++)
        _RotatingPanel((index + 0.5 - clock.phase * 2) * _pitch),
    ]..sort((a, b) => a.depth.compareTo(b.depth));
    for (final panel in panels) {
      if (panel.depth <= 0) continue;
      final path = panel.path;
      final face = path.getBounds();
      // 页片经过中轴时侧面对着观察者，投影自然收成零宽，不画退化的渐变。
      if (face.width < 0.00001) continue;
      // 淡入整张材质，避免两层渐变分别降透明度而改变封面颜色。
      canvas.saveLayer(
        face,
        Paint()
          ..color = AppPalette.black.withValues(alpha: panel.alpha * enter),
      );
      canvas.clipPath(path);
      material.paint(canvas, face);
      canvas.restore();
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_PagesPainter oldDelegate) =>
      oldDelegate.material != material || oldDelegate.clock != clock;
}

double _smootherStep(double t) => t * t * t * (t * (t * 6 - 15) + 10);

/// 透视四边形的圆润转角；与翻页书的曲面页片一样采用自绘路径。
Path _roundedPanel(List<Offset> corners) {
  const radius = 0.012;
  Offset toward(Offset corner, Offset adjacent) {
    final edge = adjacent - corner;
    if (edge.distance == 0) return corner;
    return corner +
        edge * (math.min(radius, edge.distance * 0.2) / edge.distance);
  }

  final path = Path();
  for (var i = 0; i < corners.length; i++) {
    final corner = corners[i];
    final before = toward(corner, corners[(i + 3) % 4]);
    final after = toward(corner, corners[(i + 1) % 4]);
    if (i == 0) {
      path.moveTo(before.dx, before.dy);
    } else {
      path.lineTo(before.dx, before.dy);
    }
    path.quadraticBezierTo(corner.dx, corner.dy, after.dx, after.dy);
  }
  return path..close();
}
