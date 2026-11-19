import 'dart:ui';

import 'capture_models.dart';

class QuadTracker {
  QuadTracker({
    this.confirmations = 2,
    this.sameSpot = 0.12,
    this.steady = 0.015,
    this.hold = const Duration(milliseconds: 500),
  });

  final int confirmations;

  final double sameSpot;

  final double steady;

  final Duration hold;

  Quad? _shown;
  DateTime? _lastSeen;
  Quad? _candidate;
  var _streak = 0;

  Quad? get current => _shown;

  Quad? update(Quad? found, DateTime now) {
    final shown = _shown;
    if (found != null && shown != null && _near(shown, found)) {
      final moved = (shown.farthestFrom(found) - steady) / steady;
      _shown = _lerp(shown, found, 0.5 + 0.5 * moved.clamp(0.0, 1.0));
      _lastSeen = now;
      _candidate = null;
      _streak = 0;
      return _shown;
    }

    if (found == null) {
      _candidate = null;
      _streak = 0;
    } else {
      final candidate = _candidate;
      _streak = candidate != null && _near(candidate, found) ? _streak + 1 : 1;
      _candidate = found;
      if (_streak >= confirmations) {
        _shown = found;
        _lastSeen = now;
        _candidate = null;
        _streak = 0;
        return _shown;
      }
    }

    final lastSeen = _lastSeen;
    if (lastSeen != null && now.difference(lastSeen) > hold) {
      _shown = null;
      _lastSeen = null;
    }
    return _shown;
  }

  void reset() {
    _shown = null;
    _lastSeen = null;
    _candidate = null;
    _streak = 0;
  }

  bool _near(Quad a, Quad b) => a.farthestFrom(b) <= sameSpot;

  static Quad _lerp(Quad from, Quad to, double t) {
    final a = from.corners;
    final b = to.corners;
    final c = [for (var i = 0; i < 4; i++) Offset.lerp(a[i], b[i], t)!];
    return Quad(c[0], c[1], c[2], c[3]);
  }
}
