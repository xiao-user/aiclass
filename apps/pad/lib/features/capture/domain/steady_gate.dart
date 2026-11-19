import 'dart:ui' show Rect;

import 'capture_models.dart';

class SteadyGate {
  SteadyGate({
    this.hold = const Duration(milliseconds: 900),
    this.tolerance = 0.025,
    this.minArea = 0.2,
    this.rearmDistance = 0.08,
    this.rearmAbsence = const Duration(milliseconds: 600),
  });

  final Duration hold;

  final double tolerance;

  final double minArea;

  final double rearmDistance;

  final Duration rearmAbsence;

  Quad? _anchor;
  DateTime? _since;
  var _armed = true;
  Quad? _spentAt;
  DateTime? _absentSince;
  var _progress = 0.0;

  bool get armed => _armed;

  double get progress => _progress;

  bool update(
    LiveDocument? document,
    DateTime now, {
    Rect area = const Rect.fromLTRB(0, 0, 1, 1),
  }) {
    if (!_armed) {
      _rearmIfMoved(document, now);
      if (!_armed) return false;
    }
    if (document == null ||
        !document.completeWithin(area) ||
        document.quad.area < minArea) {
      _restart();
      return false;
    }
    final quad = document.quad;
    final anchor = _anchor;
    final since = _since;
    if (anchor == null ||
        since == null ||
        quad.farthestFrom(anchor) > tolerance) {
      _anchor = quad;
      _since = now;
      _progress = 0;
      return false;
    }
    final elapsed = now.difference(since);
    if (elapsed < hold) {
      _progress = elapsed.inMicroseconds / hold.inMicroseconds;
      return false;
    }
    spend(quad);
    return true;
  }

  void spend(Quad? at) {
    _armed = false;
    _spentAt = at;
    _absentSince = null;
    _restart();
  }

  void reset() => _restart();

  void _restart() {
    _anchor = null;
    _since = null;
    _progress = 0;
  }

  void _rearmIfMoved(LiveDocument? document, DateTime now) {
    if (document == null) {
      _absentSince ??= now;
      if (now.difference(_absentSince!) >= rearmAbsence) _armed = true;
      return;
    }
    _absentSince = null;
    final spentAt = _spentAt;
    if (spentAt == null ||
        document.quad.farthestFrom(spentAt) >= rearmDistance) {
      _armed = true;
    }
  }
}
