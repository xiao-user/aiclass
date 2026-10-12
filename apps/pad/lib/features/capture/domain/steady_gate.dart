import 'dart:ui' show Rect;

import 'capture_models.dart';

/// 判断"纸张拿稳了、该自动拍了"（capture.md「自动扫描」）。
///
/// 每次实时找边（经过 `QuadTracker` 平滑）都喂进来：
/// - 只有整张纸都在画面里（[LiveDocument.completeWithin]）、而且不太小（[minArea]）才算数；
///   晃动、纸没拍全、纸移开都让计时重来
/// - 每个角相对计时开始时的位置挪动不超过 [tolerance]，连续 [hold] 就返回 true（只返回一次）
/// - 拍过一次以后（自动拍、按快门拍都一样，见 [spend]）不再触发，直到纸移开 [rearmAbsence]，
///   或者位置挪动超过 [rearmDistance]：从拍题讲题页退回来、纸还在原处时不会又拍一次
class SteadyGate {
  SteadyGate({
    this.hold = const Duration(milliseconds: 900),
    this.tolerance = 0.025,
    this.minArea = 0.2,
    this.rearmDistance = 0.08,
    this.rearmAbsence = const Duration(milliseconds: 600),
  });

  /// 拿稳要多久。
  final Duration hold;

  /// 拿稳期间每个角最多挪动多少（按画面宽、高归一化）。
  final double tolerance;

  /// 纸至少占画面的多少（按面积）：避免对着一张便利贴、一本书也去拍。
  final double minArea;

  /// 拍过之后，纸挪动超过这么多就算换了位置，重新准备好。
  final double rearmDistance;

  /// 拍过之后，纸移开多久就算拿走了，重新准备好。
  final Duration rearmAbsence;

  Quad? _anchor;
  DateTime? _since;
  var _armed = true;
  Quad? _spentAt;
  DateTime? _absentSince;
  var _progress = 0.0;

  /// 准备好了：下一次拿稳会触发。刚拍过、纸还没移开时为 false。
  bool get armed => _armed;

  /// 拿稳的进度 0～1。
  double get progress => _progress;

  /// 输入这一次实时找边的结果（[document] 为 null 表示这一帧没有纸）。[area] 是屏幕上看得见的
  /// 那一块（按整帧归一化，预览铺满屏幕时两边会裁掉一条）：纸要完整地在里面。
  /// 拿稳了返回 true，之后要等重新准备好才会再返回 true。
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

  /// 拍过了（自动拍或者按快门）：[at] 是拍的时候纸在画面里的位置，没有找到纸时为 null。
  void spend(Quad? at) {
    _armed = false;
    _spentAt = at;
    _absentSince = null;
    _restart();
  }

  /// 重新开始计时（转了屏、相机重新打开）。是否准备好不变。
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
