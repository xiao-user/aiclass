import 'dart:math' as math;
import 'dart:ui';

import 'capture_models.dart';

/// 把相机预览里一次次的找边结果变成"现在该画在哪里"（capture.md「实时找边」）。
///
/// 结果不能直接画：偶尔一帧找错会闪一下，手稍微一抖框就跟着抖。所以：
/// - 连续两次找到差不多的位置才画出来
/// - 之后每次往新位置挪一大半，看起来平滑、不抖
/// - 突然跳到别处：在新位置也连续找到两次才跟过去
/// - 找不到时先保留一会儿（偶尔漏一帧不闪），超过 [hold] 才消失
class QuadTracker {
  QuadTracker({
    this.confirmations = 2,
    this.sameSpot = 0.08,
    this.smoothing = 0.6,
    this.hold = const Duration(milliseconds: 600),
  });

  /// 连续几次找到差不多的位置才画出来。
  final int confirmations;

  /// 两次结果的每个角挪动都不超过这么多（按宽、高归一化）就算"差不多的位置"。
  final double sameSpot;

  /// 已经画着时，每次往新结果挪多少（0～1）。
  final double smoothing;

  /// 多久没再找到就不画了。
  final Duration hold;

  Quad? _shown;
  DateTime? _lastSeen;
  Quad? _candidate;
  var _streak = 0;

  /// 现在该画的位置；不该画时为 null。
  Quad? get current => _shown;

  /// 输入一次找边结果（[found] 为 null 表示这一帧没找到），返回现在该画的位置。
  Quad? update(Quad? found, DateTime now) {
    final shown = _shown;
    if (found != null && shown != null && _near(shown, found)) {
      _shown = _lerp(shown, found, smoothing);
      _lastSeen = now;
      _candidate = null;
      _streak = 0;
      return _shown;
    }

    // 新出现的位置（或者跳到了别处）：连续几次都在这附近才采用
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

  /// 重新开始（换了方向、相机重新打开）。
  void reset() {
    _shown = null;
    _lastSeen = null;
    _candidate = null;
    _streak = 0;
  }

  bool _near(Quad a, Quad b) {
    final ca = a.corners;
    final cb = b.corners;
    for (var i = 0; i < 4; i++) {
      final d = ca[i] - cb[i];
      if (math.max(d.dx.abs(), d.dy.abs()) > sameSpot) return false;
    }
    return true;
  }

  static Quad _lerp(Quad from, Quad to, double t) {
    final a = from.corners;
    final b = to.corners;
    final c = [for (var i = 0; i < 4; i++) Offset.lerp(a[i], b[i], t)!];
    return Quad(c[0], c[1], c[2], c[3]);
  }
}
