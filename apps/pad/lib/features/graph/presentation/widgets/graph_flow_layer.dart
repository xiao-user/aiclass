import 'dart:math' as math;
import 'dart:ui' show PathMetric;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../../../../design_system/design_system.dart';
import '../../../learning/learning.dart';
import '../../domain/graph_flow_plan.dart';
import 'graph_link.dart';

/// 一条已有的可见关系，曲线由原布局计算，流光不改变布线。
class GraphFlowCurve {
  const GraphFlowCurve(this.from, this.to, this.curve);
  final String from, to;
  final EdgeCurve curve;
}

/// 只重绘光带。静态地图与节点不监听这个时钟。
///
/// 光带只演 [PerfTier.flowCycles] 圈就停（`lite` 档不演），之后画面是静态的；选中另一个点、
/// 路径变了才重新演。隐藏又显示、档位变化不重播。规则见 docs/tech/performance.md。
class GraphFlowLayer extends StatefulWidget {
  const GraphFlowLayer({
    super.key,
    required this.curves,
    required this.targets,
  });
  final List<GraphFlowCurve> curves;
  final Set<String> targets;

  @override
  State<GraphFlowLayer> createState() => _GraphFlowLayerState();
}

class _GraphFlowLayerState extends State<GraphFlowLayer>
    with SingleTickerProviderStateMixin {
  late final AnimationController _clock = AnimationController(vsync: this);
  GraphFlowPlan _plan = const GraphFlowPlan([], 0);
  final _metrics = <GraphFlowEdge, PathMetric>{};
  double _cycle = 1;

  /// 这一组光带已经开始（或演完）过了：依赖变化不重播。
  var _played = false;
  var _cycles = 1;

  @override
  void initState() {
    super.initState();
    _prepare();
  }

  void _prepare() {
    _clock.stop();
    _metrics.clear();
    for (final c in widget.curves) {
      final metric = graphLinkPath(c.curve).computeMetrics().firstOrNull;
      if (metric == null || metric.length <= 0) continue;
      final edge = GraphFlowEdge(c.from, c.to, metric.length);
      _metrics[edge] = metric;
    }
    _plan = GraphFlowPlan.compute(
      _metrics.keys,
      widget.targets,
      speed: AppSizes.graphFlowSpeed,
    );
    _cycle =
        _plan.travelSeconds +
        AppSizes.graphFlowTrail / AppSizes.graphFlowSpeed +
        AppMotion.graphFlowRest.inMicroseconds / Duration.microsecondsPerSecond;
    _played = false;
    _clock.value = 0;
  }

  bool _sameCurves(List<GraphFlowCurve> other) {
    if (other.length != widget.curves.length) return false;
    for (var i = 0; i < other.length; i++) {
      final a = other[i], b = widget.curves[i];
      if (a.from != b.from ||
          a.to != b.to ||
          a.curve.start != b.curve.start ||
          a.curve.end != b.curve.end ||
          a.curve.control1 != b.curve.control1 ||
          a.curve.control2 != b.curve.control2) {
        return false;
      }
    }
    return true;
  }

  void _sync() {
    final cycles = PerfScope.tierOf(context).flowCycles;
    final playable =
        _plan.legs.isNotEmpty &&
        cycles > 0 &&
        !context.reduceMotion &&
        TickerMode.valuesOf(context).enabled;
    if (!playable) {
      // 没演的时候画面里不留光带（时间 0 什么都不画）
      _clock.stop();
      if (_clock.value != 0) _clock.value = 0;
      return;
    }
    if (_played) return;
    _played = true;
    _cycles = cycles;
    _clock
      ..duration = Duration(
        microseconds: math.max(
          1,
          (_cycle * cycles * Duration.microsecondsPerSecond).round(),
        ),
      )
      ..forward(from: 0);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(GraphFlowLayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!setEquals(oldWidget.targets, widget.targets) ||
        !_sameCurves(oldWidget.curves)) {
      _prepare();
    }
    _sync();
  }

  @override
  void dispose() {
    _clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: RepaintBoundary(
      child: CustomPaint(
        painter: _FlowPainter(
          clock: _clock,
          plan: _plan,
          metrics: Map.of(_metrics),
          cycle: _cycle,
          cycles: _cycles,
          enabled:
              !context.reduceMotion && TickerMode.valuesOf(context).enabled,
        ),
      ),
    ),
  );
}

class _FlowPainter extends CustomPainter {
  _FlowPainter({
    required this.clock,
    required this.plan,
    required this.metrics,
    required this.cycle,
    required this.cycles,
    required this.enabled,
  }) : super(repaint: clock);
  final AnimationController clock;
  final GraphFlowPlan plan;
  final Map<GraphFlowEdge, PathMetric> metrics;
  final double cycle;
  final int cycles;
  final bool enabled;

  @override
  void paint(Canvas canvas, Size size) {
    if (!enabled) return;
    // 时钟走完所有圈数：每一圈内的时间 = 总进度 × 圈数 取小数部分（走完时回到 0，什么都不画）
    final seconds = (clock.value * cycles) % 1 * cycle;
    for (final leg in plan.legs) {
      final metric = metrics[leg.edge]!;
      final head = (seconds - leg.start) * AppSizes.graphFlowSpeed;
      if (head <= 0 || head > metric.length + AppSizes.graphFlowTrail) continue;
      for (var i = 0; i < 10; i++) {
        final from =
            (head - AppSizes.graphFlowTrail + i * AppSizes.graphFlowTrail / 10)
                .clamp(0.0, metric.length);
        final to =
            (head -
                    AppSizes.graphFlowTrail +
                    (i + 1) * AppSizes.graphFlowTrail / 10)
                .clamp(0.0, metric.length);
        if (to <= from) continue;
        final path = metric.extractPath(from, to);
        final intensity = (i + 1) / 10;
        canvas.drawPath(
          path,
          Paint()
            ..color = HubPalette.graphLinkSelected.withValues(
              alpha: intensity * .25,
            )
            ..style = PaintingStyle.stroke
            ..strokeCap = StrokeCap.round
            ..strokeWidth = AppSizes.graphFlowGlowWidth,
        );
        canvas.drawPath(
          path,
          Paint()
            ..color = Color.lerp(
              HubPalette.graphLinkSelected,
              HubPalette.graphBadgeStarTop,
              intensity,
            )!.withValues(alpha: intensity)
            ..style = PaintingStyle.stroke
            ..strokeCap = StrokeCap.round
            ..strokeWidth = AppSizes.graphFlowCoreWidth,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_FlowPainter old) =>
      old.plan != plan ||
      old.enabled != enabled ||
      old.cycle != cycle ||
      old.cycles != cycles;
}
