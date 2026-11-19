import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';

import '../perf/frame_budget_monitor.dart';
import '../perf/perf_tier.dart';
import '../tokens/perf.dart';

class AmbientClock extends ChangeNotifier {
  AmbientClock({
    this.monitor,
    this._tier = PerfTier.full,
    this.idleAfter = AppPerf.ambientIdle,
  }) {
    monitor?.addListener(_onTierChanged);
  }

  final FrameBudgetMonitor? monitor;
  final Duration idleAfter;
  final PerfTier _tier;

  PerfTier get tier => monitor?.tier ?? _tier;

  var _micros = 0;
  Timer? _timer;
  Duration _interval = Duration.zero;
  var _idleTicks = 0;
  var _idle = false;
  var _routed = false;
  var _disposed = false;

  double get seconds => _micros / Duration.microsecondsPerSecond;

  bool get running => _timer != null;

  bool get idle => _idle;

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
    _stop();
    _sync();
  }

  void _sync() {
    final subscribed = hasListeners;
    if (subscribed && !_routed) {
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
