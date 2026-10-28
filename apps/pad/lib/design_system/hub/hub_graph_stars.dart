import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../motion/ambient_clock.dart';
import '../motion/spring.dart';
import '../perf/perf_scope.dart';
import '../tokens.dart';

/// 图谱星空：图集与缓冲复用，每次节拍一次批量绘制，不参与地图手势。
///
/// 时间来自 [AmbientClock]（定时器驱动的低帧率时钟，帧率随性能档位，空闲 30 秒停）：不自己 `repeat()`，
/// 所以静止时不排帧。隐藏（`TickerMode` 关）或"减少动态效果"时退出订阅，画面停在当前相位，恢复后接着走。
class HubGraphStars extends StatefulWidget {
  const HubGraphStars({super.key});

  @override
  State<HubGraphStars> createState() => _HubGraphStarsState();
}

class _HubGraphStarsState extends State<HubGraphStars> {
  final _geometry = _StarGeometry();
  final _repaint = _Ping();
  late final ui.Image _atlas;

  /// 没有 [PerfScope] 时自带的时钟（测试、预览）。
  AmbientClock? _local;
  AmbientClock? _clock;
  var _subscribed = false;

  @override
  void initState() {
    super.initState();
    _atlas = _StarAtlas.create();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final clock = PerfScope.clockOf(context) ?? (_local ??= AmbientClock());
    if (!identical(clock, _clock)) {
      _unsubscribe();
      _clock = clock;
    }
    if (!context.reduceMotion && TickerMode.valuesOf(context).enabled) {
      _subscribe();
    } else {
      _unsubscribe();
    }
  }

  void _subscribe() {
    if (_subscribed) return;
    _clock!.addListener(_repaint.ping);
    _subscribed = true;
  }

  void _unsubscribe() {
    if (!_subscribed) return;
    _clock!.removeListener(_repaint.ping);
    _subscribed = false;
  }

  @override
  void dispose() {
    _unsubscribe();
    _local?.dispose();
    _repaint.dispose();
    _atlas.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: ExcludeSemantics(
      child: RepaintBoundary(
        child: CustomPaint(
          painter: _StarsPainter(
            clock: _clock!,
            repaint: _repaint,
            geometry: _geometry,
            atlas: _atlas,
          ),
          child: const SizedBox.expand(),
        ),
      ),
    ),
  );
}

/// 把时钟的节拍转给画笔的 `repaint`：只有订阅着的星空才会收到，隐藏的页面不会让时钟一直走。
class _Ping extends ChangeNotifier {
  void ping() => notifyListeners();
}

/// 两个白色精灵：远点、带弱光晕的近点。颜色/透明度由顶点颜色批量调制。
/// 图集 64×32，约 8 KiB；只创建一次，不在帧循环里创建渐变或离屏图层。
abstract final class _StarAtlas {
  static const cell = 32.0;
  static const core = 4.0;

  static ui.Image create() {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    final paint = Paint()..color = HubPalette.onHub;
    for (var sprite = 0; sprite < 2; sprite++) {
      final center = Offset(cell * (sprite + .5), cell / 2);
      if (sprite == 1) {
        const radius = core * AppSizes.graphStarHalo / AppSizes.graphStarLarge;
        canvas.drawCircle(
          center,
          radius,
          Paint()
            ..shader = RadialGradient(
              colors: [
                HubPalette.onHub.withValues(alpha: .2),
                HubPalette.onHub.withValues(alpha: 0),
              ],
            ).createShader(Rect.fromCircle(center: center, radius: radius)),
        );
      }
      canvas.drawCircle(center, core, paint);
    }
    final picture = recorder.endRecording();
    try {
      // GPU 存在时直接生成驻留纹理，不回读像素到 Dart。
      return picture.toImageSync((cell * 2).toInt(), cell.toInt());
    } finally {
      picture.dispose();
    }
  }
}

class _Star {
  const _Star({
    required this.x,
    required this.y,
    required this.drift,
    required this.sinPhase,
    required this.cosPhase,
    required this.alphaBase,
    required this.alphaWave,
    required this.rgb,
    required this.fast,
  });
  final double x, y, drift, sinPhase, cosPhase, alphaBase, alphaWave;
  final int rgb;
  final bool fast;
}

/// 几何、相位及 TypedData 只随视口尺寸创建。稳态帧不创建星点/颜色/坐标对象。
class _StarGeometry {
  Size? _size;
  List<_Star> stars = const [];
  Float32List transforms = Float32List(0);
  Float32List rects = Float32List(0);
  Int32List colors = Int32List(0);
  // 小星点缩到亚像素时使用 mipmap，避免双线性采样导致亮度跳闪。
  final paint = Paint()..filterQuality = FilterQuality.medium;

  void prepare(Size size) {
    if (_size == size) return;
    _size = size;
    final random = math.Random(73129);
    final count = (size.width * size.height / AppSizes.graphStarArea)
        .round()
        .clamp(0, AppSizes.graphStarLimit);
    transforms = Float32List(count * 4);
    rects = Float32List(count * 4);
    colors = Int32List(count);
    stars = List.generate(count, (index) {
      final x = random.nextDouble() * size.width;
      final y = random.nextDouble() * size.height;
      final near = random.nextDouble() > .91;
      final radius = near
          ? AppSizes.graphStarLarge
          : AppSizes.graphStarSmall +
                random.nextDouble() *
                    (AppSizes.graphStarMedium - AppSizes.graphStarSmall);
      final hue = random.nextDouble();
      final color = hue < .77
          ? HubPalette.graphStarBlue
          : hue < .94
          ? HubPalette.graphStarIce
          : HubPalette.graphStarWarm;
      final opacity = near
          ? .66 + random.nextDouble() * .2
          : .24 + random.nextDouble() * .34;
      final phase = random.nextDouble() * math.pi * 2;
      final depth = index % 3 == 0 ? .5 : 0.0;
      final drift = near
          ? AppSizes.graphStarDriftNear
          : AppSizes.graphStarDrift * (.5 + random.nextDouble() * .5);
      final scale = radius / _StarAtlas.core;
      final slot = index * 4;
      transforms[slot] = scale;
      rects[slot] = near ? _StarAtlas.cell : 0;
      rects[slot + 2] = rects[slot] + _StarAtlas.cell;
      rects[slot + 3] = _StarAtlas.cell;
      return _Star(
        x: x - scale * _StarAtlas.cell / 2,
        y: y - scale * _StarAtlas.cell / 2,
        drift: drift,
        sinPhase: math.sin(phase),
        cosPhase: math.cos(phase),
        alphaBase: opacity * (1 - depth / 2) * 255,
        alphaWave: opacity * depth / 2 * 255,
        rgb: color.toARGB32() & 0x00FFFFFF,
        fast: index.isOdd,
      );
    });
  }

  void update(double phase) {
    // 两次三角函数，合成 1/2/4/8 倍频；每颗星只做乘加。
    final s1 = math.sin(phase), c1 = math.cos(phase);
    final s2 = 2 * s1 * c1, c2 = c1 * c1 - s1 * s1;
    final s4 = 2 * s2 * c2, c4 = c2 * c2 - s2 * s2;
    final s8 = 2 * s4 * c4, c8 = c4 * c4 - s4 * s4;
    for (var i = 0; i < stars.length; i++) {
      final star = stars[i];
      final sin = star.fast ? s2 : s1;
      final cos = star.fast ? c2 : c1;
      final breathSin = star.fast ? s8 : s4;
      final breathCos = star.fast ? c8 : c4;
      final slot = i * 4;
      transforms[slot + 2] =
          star.x + (sin * star.cosPhase + cos * star.sinPhase) * star.drift;
      transforms[slot + 3] =
          star.y +
          (cos * star.cosPhase - sin * star.sinPhase) * star.drift * .6;
      final alpha =
          (star.alphaBase +
                  star.alphaWave *
                      (breathSin * star.cosPhase + breathCos * star.sinPhase))
              .round();
      colors[i] = (alpha << 24) | star.rgb;
    }
  }
}

class _StarsPainter extends CustomPainter {
  _StarsPainter({
    required this.clock,
    required Listenable repaint,
    required this.geometry,
    required this.atlas,
  }) : super(repaint: repaint);
  final AmbientClock clock;
  final _StarGeometry geometry;
  final ui.Image atlas;

  @override
  void paint(Canvas canvas, Size size) {
    geometry.prepare(size);
    if (geometry.stars.isEmpty) return;
    geometry.update(clock.phase(AppMotion.graphStars) * math.pi * 2);
    canvas.drawRawAtlas(
      atlas,
      geometry.transforms,
      geometry.rects,
      geometry.colors,
      BlendMode.modulate,
      null,
      geometry.paint,
    );
  }

  @override
  bool shouldRepaint(_StarsPainter old) =>
      old.clock != clock || old.geometry != geometry || old.atlas != atlas;
}
