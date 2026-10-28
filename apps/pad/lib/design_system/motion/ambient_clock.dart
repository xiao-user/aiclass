import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';

import '../perf/frame_budget_monitor.dart';
import '../perf/perf_tier.dart';
import '../tokens/perf.dart';

/// 环境动画的时钟：装饰性的持续动画（图谱的星空）都从它取时间。
///
/// 和 `AnimationController.repeat()` 的区别——后者每个 vsync 都唤醒引擎重画整屏；这个是**定时器驱动**的
/// 低帧率时钟（帧率由 [PerfTier] 定，见 [PerfTier.ambientFps]），而且：
/// - 只在有订阅者时运行，没有订阅者就没有定时器（隐藏的页面、"减少动态效果"时订阅者会自己退出）；
/// - 距离上一次触摸超过 [idleAfter] 就停，下一次触摸立刻恢复；停下时画面保持原样，[seconds] 冻结；
/// - [seconds] 只在运行时增长，暂停再恢复时相位接得上，不会跳。
///
/// 相位是把每个定时器节拍的名义间隔累加起来的，不读墙上时钟：负载高的时候动画变慢而不是追赶，
/// 测试里用假时钟也是确定的。规则见 docs/tech/performance.md。
class AmbientClock extends ChangeNotifier {
  AmbientClock({
    this.monitor,
    this._tier = PerfTier.full,
    this.idleAfter = AppPerf.ambientIdle,
  }) {
    monitor?.addListener(_onTierChanged);
  }

  /// 档位的来源；为空就固定用构造时给的档位。
  final FrameBudgetMonitor? monitor;
  final Duration idleAfter;
  final PerfTier _tier;

  PerfTier get tier => monitor?.tier ?? _tier;

  // 整数微秒累加：浮点累加 500 次会差 1e-14，周期整数倍处的相位就不是 0 了
  var _micros = 0;
  Timer? _timer;
  Duration _interval = Duration.zero;
  var _idleTicks = 0;
  var _idle = false;
  var _routed = false;
  var _disposed = false;

  /// 累计的环境时间（秒）。只在运行时增长。
  double get seconds => _micros / Duration.microsecondsPerSecond;

  /// 定时器是否在走。
  bool get running => _timer != null;

  /// 是否因为太久没有触摸而停着。
  bool get idle => _idle;

  /// 在 [period] 的周期里走到了哪里（0..1）。
  double phase(Duration period) =>
      (_micros % period.inMicroseconds) / period.inMicroseconds;

  @override
  void addListener(VoidCallback listener) {
    super.addListener(listener);
    _sync();
  }

  @override
  void removeListener(VoidCallback listener) {
    super.removeListener(listener);
    if (!_disposed) _sync();
  }

  void _onTierChanged() {
    // 帧率变了就按新的间隔重来；变成静止就停
    _stop();
    _sync();
  }

  void _sync() {
    final subscribed = hasListeners;
    if (subscribed && !_routed) {
      // 任何触摸都算"有人在用"：全局路由不参与手势竞争，只看一眼
      GestureBinding.instance.pointerRouter.addGlobalRoute(_onPointer);
      _routed = true;
    } else if (!subscribed && _routed) {
      GestureBinding.instance.pointerRouter.removeGlobalRoute(_onPointer);
      _routed = false;
    }
    final fps = tier.ambientFps;
    final want = subscribed && fps > 0 && !_idle;
    if (want && _timer == null) {
      _interval = Duration(microseconds: Duration.microsecondsPerSecond ~/ fps);
      _idleTicks = 0;
      _timer = Timer.periodic(_interval, _tick);
    } else if (!want && _timer != null) {
      _stop();
    }
  }

  void _stop() {
    _timer?.cancel();
    _timer = null;
  }

  void _tick(Timer _) {
    _micros += _interval.inMicroseconds;
    _idleTicks++;
    if (_interval * _idleTicks >= idleAfter) {
      _idle = true;
      _stop();
    }
    notifyListeners();
  }

  void _onPointer(PointerEvent event) {
    _idleTicks = 0;
    if (_idle) {
      _idle = false;
      _sync();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _stop();
    if (_routed) {
      GestureBinding.instance.pointerRouter.removeGlobalRoute(_onPointer);
      _routed = false;
    }
    monitor?.removeListener(_onTierChanged);
    super.dispose();
  }
}
