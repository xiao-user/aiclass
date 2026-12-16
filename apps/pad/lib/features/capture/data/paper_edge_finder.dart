import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' show Offset;

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:image/image.dart' as img;

class PaperEdgeFinder {
  const PaperEdgeFinder();

  List<Offset>? find(img.Image image) => search(image).full().corners;

  PaperEdgeSearch search(img.Image image) => PaperEdgeSearch._(image);

  @visibleForTesting
  PaperEdgeResult analyze(img.Image image, {bool partial = false}) {
    final search = this.search(image);
    return partial ? search.partial() : search.full();
  }

  static double _blurSigmaFor(int width, int height) =>
      (1.5 * math.max(width, height) / 512).clamp(0.7, 1.5);

  static const double _minScore = 0.06;

  static const double _cornerFloor = 0.15;

  static const double _strongLift = 60;
  static const double _strongCornerFloor = 0.4;

  static const double _noiseMultiple = 3;

  static const double _fullVoteStrength = 3;

  static const int _voteSpread = 3;

  static const double _minLineVotes = 0.05;
  static const int _maxPeaks = 200;

  static const double _minRun = 0.1;

  static const int _runGap = 3;

  static const int _sectors = 12;
  static const int _maxLinesPerSector = 8;
  static const int _maxLines = 48;

  static const double _maxParallel = 60 * math.pi / 180;
  static const double _maxPartialParallel = 40 * math.pi / 180;

  static const double _minGap = 0.12;

  static const double _minCross = 50 * math.pi / 180;

  static const double _cornerMargin = 0.03;

  static const double _outsideMargin = 0.25;
  static const double _realOutsideMargin = 0.35;

  static const int _maxFrameSides = 1;

  static const double _minVisibleSide = 0.3;
  static const double _minRealPartialVisible = 0.15;

  static const double _cutPenalty = 0.8;

  static const double _partialSupport = 0.5;
  static const double _realPartialSupport = 0.45;
  static const double _partialCorner = 0.4;
  static const double _partialConsistency = 0.5;
  static const double _partialArea = 0.2;
  static const double _minPartialScore = 0.08;

  static const double _minPartialLift = -15;

  static const double _minCornerAngle = 45;
  static const double _maxCornerAngle = 135;

  static const double _minArea = 0.08;
  static const double _maxArea = 0.98;

  static const double _materialLuma = 40;
  static const double _materialChroma = 6;

  static const double _maxAspect = 3;

  static const double _minSideSupport = 0.35;

  static const int _supportReach = 2;
  static const double _supportAngle = 12 * math.pi / 180;

  static List<_Line> _findLines(_EdgeMap edges) {
    final w = edges.width;
    final h = edges.height;
    final offset = math.sqrt(w * w + h * h).ceil();
    final rhoBins = 2 * offset + 1;
    const thetaBins = 180;
    final cosT = Float64List(thetaBins);
    final sinT = Float64List(thetaBins);
    for (var t = 0; t < thetaBins; t++) {
      cosT[t] = math.cos(t * math.pi / thetaBins);
      sinT[t] = math.sin(t * math.pi / thetaBins);
    }

    final votes = Float32List(thetaBins * rhoBins);
    for (var y = 0; y < h; y++) {
      for (var x = 0; x < w; x++) {
        final i = y * w + x;
        final strength = edges.strength[i];
        if (strength == 0) continue;
        final weight = math.min(strength / _fullVoteStrength, 1.0);
        final center = (edges.normal[i] * thetaBins / math.pi).round();
        for (var d = -_voteSpread; d <= _voteSpread; d++) {
          final t = (center + d) % thetaBins;
          final r = (x * cosT[t] + y * sinT[t] + offset).round();
          votes[t * rhoBins + r] += weight * (1 - d.abs() / (_voteSpread + 1));
        }
      }
    }

    final minVotes = _minLineVotes * math.min(w, h);
    final peaks = <(double, int, int)>[];
    for (var t = 0; t < thetaBins; t++) {
      for (var r = 0; r < rhoBins; r++) {
        final value = votes[t * rhoBins + r];
        if (value < minVotes) continue;
        var isPeak = true;
        for (var dt = -2; dt <= 2 && isPeak; dt++) {
          var tt = t + dt;
          var flip = false;
          if (tt < 0) {
            tt += thetaBins;
            flip = true;
          } else if (tt >= thetaBins) {
            tt -= thetaBins;
            flip = true;
          }
          for (var dr = -2; dr <= 2; dr++) {
            if (dt == 0 && dr == 0) continue;
            var rr = r + dr;
            if (flip) rr = rhoBins - 1 - rr;
            if (rr < 0 || rr >= rhoBins) continue;
            final other = votes[tt * rhoBins + rr];
            if (other > value ||
                (other == value && tt * rhoBins + rr < t * rhoBins + r)) {
              isPeak = false;
              break;
            }
          }
        }
        if (isPeak) peaks.add((value, t, r));
      }
    }
    peaks.sort((a, b) => b.$1.compareTo(a.$1));

    final minRun = _minRun * math.min(w, h);
    final candidates = <_Line>[];
    for (final (_, t, r) in peaks) {
      final line = _Line(t * math.pi / thetaBins, (r - offset).toDouble());
      if (candidates.any((l) => l.isNear(line))) continue;
      line.measureSupport(edges);
      if (line.longestRun >= minRun) candidates.add(line);
      if (candidates.length == _maxPeaks) break;
    }
    candidates.sort((a, b) => b.longestRun.compareTo(a.longestRun));

    final claimed = Uint8List(w * h);
    final perSector = List<int>.filled(_sectors, 0);
    final lines = <_Line>[];
    for (final line in candidates) {
      final sector = (line.theta / math.pi * _sectors).floor() % _sectors;
      if (perSector[sector] == _maxLinesPerSector) continue;
      final unclaimed = line.unclaimedRun(claimed);
      if (unclaimed < math.max(minRun, 0.6 * line.longestRun)) continue;
      line.claim(edges, claimed);
      perSector[sector]++;
      lines.add(line);
      if (lines.length == _maxLines) break;
    }
    return lines;
  }

  static ({_Candidate? best, _Candidate? chosen}) _bestQuad(
    _EdgeMap edges,
    List<_Line> lines,
    bool partial,
  ) {
    final minSide = math.min(edges.width, edges.height);
    final maxParallel = partial ? _maxPartialParallel : _maxParallel;
    final cx = (edges.width - 1) / 2;
    final cy = (edges.height - 1) / 2;
    final all = [
      ...lines,
      if (partial) ..._Line.frameOf(edges.width, edges.height),
    ];
    final pairs = <_Pair>[];
    for (var i = 0; i < all.length; i++) {
      for (var j = i + 1; j < all.length; j++) {
        final a = all[i];
        final b = all[j];
        if (a.isFrame && b.isFrame) continue;
        var diff = (a.theta - b.theta).abs();
        final wrapped = diff > math.pi / 2;
        if (wrapped) diff = math.pi - diff;
        if (diff > maxParallel) continue;
        final gap = wrapped
            ? (a.offsetOf(cx, cy) + b.offsetOf(cx, cy)).abs()
            : (a.offsetOf(cx, cy) - b.offsetOf(cx, cy)).abs();
        if (gap < _minGap * minSide) continue;
        var angle = (a.theta + b.theta + (wrapped ? math.pi : 0)) / 2;
        if (angle >= math.pi) angle -= math.pi;
        pairs.add(_Pair(a, b, angle));
      }
    }

    final luminance = edges.luminanceRange;
    _Candidate? best;
    for (var p = 0; p < pairs.length; p++) {
      for (var q = p + 1; q < pairs.length; q++) {
        final first = pairs[p];
        final second = pairs[q];
        var cross = (first.angle - second.angle).abs();
        if (cross > math.pi / 2) cross = math.pi - cross;
        if (cross < _minCross) continue;
        if (first.shares(second)) continue;
        final sides = [first.a, second.b, first.b, second.a];
        if (sides.where((s) => s.isFrame).length > _maxFrameSides) continue;
        final candidate = _evaluate(edges, luminance, sides, partial);
        if (candidate == null) continue;
        if (best != null && candidate.relaxed().score <= best.score) continue;
        final lift = _materialLift(edges, candidate);
        if (lift == null || (partial && lift < _minPartialLift)) continue;
        final scored = lift >= _strongLift ? candidate.relaxed() : candidate;
        if (best == null || scored.score > best.score) best = scored;
      }
    }
    final minScore = partial ? _minPartialScore : _minScore;
    return (
      best: best,
      chosen: best != null && best.score >= minScore ? best : null,
    );
  }

  static _Candidate? _evaluate(
    _EdgeMap edges,
    ({double low, double high}) luminance,
    List<_Line> sides,
    bool partial,
  ) {
    final corners = _corners(sides);
    if (corners == null) return null;
    final w = edges.width;
    final h = edges.height;
    final allRealSides = sides.every((s) => !s.isFrame);
    final margin =
        (partial
            ? (allRealSides ? _realOutsideMargin : _outsideMargin)
            : _cornerMargin) *
        math.max(w, h);
    for (final c in corners) {
      if (c.dx < -margin ||
          c.dy < -margin ||
          c.dx > w - 1 + margin ||
          c.dy > h - 1 + margin) {
        return null;
      }
    }
    final area = _convexArea(corners);
    if (area == null) return null;
    final allInside = corners.every((c) => _inFrame(c, w, h));
    final fraction =
        (allInside ? area : _polygonArea(_clipToFrame(corners, w, h))) /
        (w * h);
    if (fraction < _minArea || fraction > _maxArea) return null;
    final across =
        ((corners[1] - corners[0]).distance +
            (corners[2] - corners[3]).distance) /
        2;
    final down =
        ((corners[3] - corners[0]).distance +
            (corners[2] - corners[1]).distance) /
        2;
    if (math.max(across, down) > _maxAspect * math.min(across, down)) {
      return null;
    }

    final minSide = math.min(w, h);
    final minVisible = partial && allRealSides
        ? _minRealPartialVisible
        : _minVisibleSide;
    var cuts = 0;
    var product = 1.0;
    var real = 0;
    var weakest = 1.0;
    for (var i = 0; i < 4; i++) {
      final side = sides[i];
      if (side.isFrame) {
        cuts++;
        continue;
      }
      final a = corners[i];
      final b = corners[(i + 1) % 4];
      final shown = allInside ? (a, b) : _clipSegment(a, b, w, h);
      if (shown == null) return null;
      final length = (shown.$2 - shown.$1).distance;
      if (length < minVisible * (b - a).distance ||
          length < _minRun * minSide) {
        return null;
      }
      final support = side.supportBetween(shown.$1, shown.$2);
      if (support < _minSideSupport) return null;
      product *= support;
      weakest = math.min(weakest, support);
      real++;
    }
    final tolerance = _cornerMargin * math.max(w, h);
    for (final c in corners) {
      if (c.dx < -tolerance ||
          c.dy < -tolerance ||
          c.dx > w - 1 + tolerance ||
          c.dy > h - 1 + tolerance) {
        cuts++;
      }
    }
    if (real == 0) return null;
    final edgeScore = math.pow(product, 1 / real).toDouble();
    final cornerEvidence = _cornerEvidence(
      sides,
      corners,
      partial ? w : null,
      partial ? h : null,
    );
    final weakestCorner = cornerEvidence.fold(1.0, math.min);
    final strongestCorner = cornerEvidence.fold(0.0, math.max);
    final consistency = edges.innerBandConsistency(corners);

    if (partial) {
      if (cuts == 0 ||
          consistency < _partialConsistency ||
          fraction < _partialArea) {
        return null;
      }
      if (allRealSides) {
        if (weakest < _realPartialSupport ||
            strongestCorner < _partialCorner) {
          return null;
        }
      } else if (weakest < _partialSupport || weakestCorner < _partialCorner) {
        return null;
      }
    }

    final inside = edges.meanLuminance(corners);
    final span = math.max(1.0, luminance.high - luminance.low);
    final brightness = ((inside - luminance.low) / span).clamp(0.2, 1.0);

    return _Candidate(
      sides,
      corners,
      base:
          edgeScore *
          edgeScore *
          consistency *
          brightness *
          math.sqrt(fraction) *
          math.pow(_cutPenalty, cuts),
      cornerEvidence: cornerEvidence,
      partial: partial,
    );
  }

  static double? _materialLift(_EdgeMap edges, _Candidate candidate) {
    final corners = candidate.corners;
    final center = Offset(
      corners.fold(0.0, (s, c) => s + c.dx) / 4,
      corners.fold(0.0, (s, c) => s + c.dy) / 4,
    );
    final reach = math.max(3.0, 6 * math.max(edges.width, edges.height) / 512);
    var lift = double.infinity;
    for (var i = 0; i < 4; i++) {
      if (candidate.sides[i].isFrame) continue;
      final contrast = edges.sideContrast(
        corners[i],
        corners[(i + 1) % 4],
        center,
        reach,
      );
      if (contrast == null) continue;
      if (contrast.luma < _materialLuma && contrast.chroma < _materialChroma) {
        return null;
      }
      lift = math.min(lift, contrast.lift);
    }
    return lift.isFinite ? lift : 0;
  }

  static List<double> _cornerEvidence(
    List<_Line> sides,
    List<Offset> corners,
    int? w,
    int? h,
  ) {
    final result = <double>[];
    for (var i = 0; i < 4; i++) {
      final corner = corners[i];
      if (w != null && h != null && !_inFrame(corner, w, h)) continue;
      Offset near(Offset toward) {
        final length = (toward - corner).distance;
        final reach = math.max(6.0, 0.15 * length);
        return Offset.lerp(corner, toward, math.min(1.0, reach / length))!;
      }

      final outgoing = sides[i];
      final incoming = sides[(i + 3) % 4];
      var evidence = 1.0;
      if (!outgoing.isFrame) {
        evidence = math.min(
          evidence,
          outgoing.supportBetween(corner, near(corners[(i + 1) % 4])),
        );
      }
      if (!incoming.isFrame) {
        evidence = math.min(
          evidence,
          incoming.supportBetween(near(corners[(i + 3) % 4]), corner),
        );
      }
      result.add(evidence);
    }
    return result;
  }

  static double _cornerScore(List<double> evidence, double floor) {
    if (evidence.isEmpty) return 1;
    var product = 1.0;
    for (final e in evidence) {
      product *= math.max(floor, e);
    }
    return math.pow(product, 1 / evidence.length).toDouble();
  }

  static List<Offset>? _corners(List<_Line> sides) {
    final corners = <Offset>[];
    for (var i = 0; i < 4; i++) {
      final c = sides[(i + 3) % 4].intersect(sides[i]);
      if (c == null) return null;
      corners.add(c);
    }
    return corners;
  }

  static double? _convexArea(List<Offset> corners) {
    var sign = 0;
    var twiceArea = 0.0;
    for (var i = 0; i < 4; i++) {
      final a = corners[i];
      final b = corners[(i + 1) % 4];
      final c = corners[(i + 2) % 4];
      final u = a - b;
      final v = c - b;
      final turn = u.dx * v.dy - u.dy * v.dx;
      final s = turn.sign.toInt();
      if (s == 0 || (sign != 0 && s != sign)) return null;
      sign = s;
      twiceArea += a.dx * b.dy - b.dx * a.dy;
      final cos = (u.dx * v.dx + u.dy * v.dy) / (u.distance * v.distance);
      final angle = math.acos(cos.clamp(-1.0, 1.0)) * 180 / math.pi;
      if (angle < _minCornerAngle || angle > _maxCornerAngle) return null;
    }
    return twiceArea.abs() / 2;
  }

  static bool _inFrame(Offset p, int w, int h) =>
      p.dx >= -0.5 && p.dy >= -0.5 && p.dx <= w - 0.5 && p.dy <= h - 0.5;

  static (Offset, Offset)? _clipSegment(Offset a, Offset b, int w, int h) {
    var t0 = 0.0;
    var t1 = 1.0;
    final dx = b.dx - a.dx;
    final dy = b.dy - a.dy;
    for (final (p, q) in [
      (-dx, a.dx),
      (dx, w - 1 - a.dx),
      (-dy, a.dy),
      (dy, h - 1 - a.dy),
    ]) {
      if (p == 0) {
        if (q < 0) return null;
        continue;
      }
      final r = q / p;
      if (p < 0) {
        if (r > t1) return null;
        if (r > t0) t0 = r;
      } else {
        if (r < t0) return null;
        if (r < t1) t1 = r;
      }
    }
    return (
      Offset(a.dx + t0 * dx, a.dy + t0 * dy),
      Offset(a.dx + t1 * dx, a.dy + t1 * dy),
    );
  }

  static List<Offset> _clipToFrame(List<Offset> polygon, int w, int h) {
    var points = polygon;
    final planes = <(bool Function(Offset), Offset Function(Offset, Offset))>[
      (
        (p) => p.dx >= 0,
        (a, b) => Offset(0, a.dy + (b.dy - a.dy) * (0 - a.dx) / (b.dx - a.dx)),
      ),
      (
        (p) => p.dx <= w - 1,
        (a, b) => Offset(
          w - 1.0,
          a.dy + (b.dy - a.dy) * (w - 1 - a.dx) / (b.dx - a.dx),
        ),
      ),
      (
        (p) => p.dy >= 0,
        (a, b) => Offset(a.dx + (b.dx - a.dx) * (0 - a.dy) / (b.dy - a.dy), 0),
      ),
      (
        (p) => p.dy <= h - 1,
        (a, b) => Offset(
          a.dx + (b.dx - a.dx) * (h - 1 - a.dy) / (b.dy - a.dy),
          h - 1.0,
        ),
      ),
    ];
    for (final (inside, cut) in planes) {
      if (points.isEmpty) break;
      final next = <Offset>[];
      for (var i = 0; i < points.length; i++) {
        final a = points[i];
        final b = points[(i + 1) % points.length];
        if (inside(a)) {
          next.add(a);
          if (!inside(b)) next.add(cut(a, b));
        } else if (inside(b)) {
          next.add(cut(a, b));
        }
      }
      points = next;
    }
    return points;
  }

  static double _polygonArea(List<Offset> points) {
    var twice = 0.0;
    for (var i = 0; i < points.length; i++) {
      final a = points[i];
      final b = points[(i + 1) % points.length];
      twice += a.dx * b.dy - b.dx * a.dy;
    }
    return twice.abs() / 2;
  }

  static List<Offset> _pullIntoFrame(List<Offset> corners, int w, int h) {
    Offset clamp(Offset p) => Offset(
      p.dx.clamp(0.0, w - 1.0).toDouble(),
      p.dy.clamp(0.0, h - 1.0).toDouble(),
    );
    final tolerance = _cornerMargin * math.max(w, h);
    bool nearFrame(Offset p) =>
        p.dx >= -tolerance &&
        p.dy >= -tolerance &&
        p.dx <= w - 1 + tolerance &&
        p.dy <= h - 1 + tolerance;
    return [
      for (var i = 0; i < 4; i++)
        if (nearFrame(corners[i]))
          clamp(corners[i])
        else
          _exitPoint(corners[(i + 3) % 4], corners[i], w, h) ??
              _exitPoint(corners[(i + 1) % 4], corners[i], w, h) ??
              clamp(corners[i]),
    ];
  }

  static Offset? _exitPoint(Offset from, Offset to, int w, int h) {
    if (!_inFrame(from, w, h)) return null;
    return _clipSegment(from, to, w, h)?.$2;
  }

  static List<Offset> _refine(_EdgeMap edges, _Candidate candidate) {
    final w = edges.width;
    final h = edges.height;
    final corners = candidate.corners;
    final refitted = <_Line>[];
    for (var i = 0; i < 4; i++) {
      final side = candidate.sides[i];
      final shown = side.isFrame
          ? null
          : _clipSegment(corners[i], corners[(i + 1) % 4], w, h);
      refitted.add(
        (shown == null ? null : _refit(edges, side, shown.$1, shown.$2)) ??
            side,
      );
    }
    final refined = _corners(refitted);
    if (refined == null) return corners;
    for (var i = 0; i < 4; i++) {
      final limit = _inFrame(corners[i], w, h) ? 4.0 : 0.04 * math.max(w, h);
      if ((refined[i] - corners[i]).distance > limit) return corners;
    }
    return refined;
  }

  static _Line? _refit(_EdgeMap edges, _Line line, Offset from, Offset to) {
    final w = edges.width;
    final h = edges.height;
    final t0 = math.min(line.paramOf(from), line.paramOf(to));
    final t1 = math.max(line.paramOf(from), line.paramOf(to));
    final inset = (t1 - t0) * 0.08;
    final used = <int>{};
    var sw = 0.0, sx = 0.0, sy = 0.0, sxx = 0.0, syy = 0.0, sxy = 0.0;
    for (var t = t0 + inset; t <= t1 - inset; t += 1) {
      final p = line.at(t);
      for (var s = -3; s <= 3; s++) {
        final x = (p.dx + s * line.nx).round();
        final y = (p.dy + s * line.ny).round();
        if (x < 0 || y < 0 || x >= w || y >= h) continue;
        final i = y * w + x;
        final strength = edges.strength[i];
        if (strength == 0 || !line.alignedWith(edges.normal[i])) continue;
        if (!used.add(i)) continue;
        final weight = math.min(strength / _fullVoteStrength, 1.0);
        sw += weight;
        sx += weight * x;
        sy += weight * y;
        sxx += weight * x * x;
        syy += weight * y * y;
        sxy += weight * x * y;
      }
    }
    if (used.length < 8) return null;
    final mx = sx / sw;
    final my = sy / sw;
    final cxx = sxx / sw - mx * mx;
    final cyy = syy / sw - my * my;
    final cxy = sxy / sw - mx * my;
    var theta = 0.5 * math.atan2(2 * cxy, cxx - cyy) + math.pi / 2;
    while (theta >= math.pi) {
      theta -= math.pi;
    }
    while (theta < 0) {
      theta += math.pi;
    }
    return _Line(theta, mx * math.cos(theta) + my * math.sin(theta));
  }

  static List<Offset> _clockwiseFromTopLeft(List<Offset> corners) {
    final cx = corners.fold(0.0, (s, c) => s + c.dx) / 4;
    final cy = corners.fold(0.0, (s, c) => s + c.dy) / 4;
    double angleOf(Offset c) => math.atan2(c.dy - cy, c.dx - cx);
    final sorted = [...corners]
      ..sort((a, b) => angleOf(a).compareTo(angleOf(b)));
    const upLeft = -3 * math.pi / 4;
    var start = 0;
    var closest = double.infinity;
    for (var i = 0; i < 4; i++) {
      var diff = (angleOf(sorted[i]) - upLeft).abs();
      if (diff > math.pi) diff = 2 * math.pi - diff;
      if (diff < closest) {
        closest = diff;
        start = i;
      }
    }
    return [for (var k = 0; k < 4; k++) sorted[(start + k) % 4]];
  }
}

class PaperEdgeSearch {
  PaperEdgeSearch._(img.Image image)
    : _edges = _EdgeMap.of(
        image,
        PaperEdgeFinder._blurSigmaFor(image.width, image.height),
      ) {
    _lines = PaperEdgeFinder._findLines(_edges);
  }

  final _EdgeMap _edges;
  late final List<_Line> _lines;

  PaperEdgeResult full() => _result(partial: false);

  PaperEdgeResult partial() => _result(partial: true);

  PaperEdgeResult _result({required bool partial}) {
    final edges = _edges;
    final (:best, :chosen) = PaperEdgeFinder._bestQuad(edges, _lines, partial);
    final found = [for (final l in _lines) (theta: l.theta, rho: l.rho)];
    if (chosen == null) {
      return PaperEdgeResult(
        lines: found,
        score: best?.score ?? 0,
        candidate: best?.corners,
      );
    }
    final corners = PaperEdgeFinder._pullIntoFrame(
      PaperEdgeFinder._refine(edges, chosen),
      edges.width,
      edges.height,
    );
    return PaperEdgeResult(
      lines: found,
      corners: PaperEdgeFinder._clockwiseFromTopLeft(corners),
      score: chosen.score,
      candidate: chosen.corners,
      partial: chosen.partial,
    );
  }
}

@visibleForTesting
class PaperEdgeResult {
  const PaperEdgeResult({
    required this.lines,
    this.corners,
    this.score = 0,
    this.candidate,
    this.partial = false,
  });

  final bool partial;

  final List<Offset>? candidate;

  final List<({double theta, double rho})> lines;

  final List<Offset>? corners;
  final double score;
}

class _EdgeMap {
  _EdgeMap._(
    this.width,
    this.height,
    this.channels,
    this.strength,
    this.normal,
  );

  factory _EdgeMap.of(img.Image image, double blurSigma) {
    final source = image.format == img.Format.uint8 && !image.hasPalette
        ? image
        : image.convert(format: img.Format.uint8, numChannels: 3);
    final w = source.width;
    final h = source.height;
    final n = w * h;
    final rgb = source.getBytes(order: img.ChannelOrder.rgb);
    final lum = Float32List(n);
    final redGreen = Float32List(n);
    final yellowBlue = Float32List(n);
    for (var i = 0, j = 0; i < n; i++, j += 3) {
      final r = rgb[j].toDouble();
      final g = rgb[j + 1].toDouble();
      final b = rgb[j + 2].toDouble();
      lum[i] = 0.299 * r + 0.587 * g + 0.114 * b;
      redGreen[i] = r - g;
      yellowBlue[i] = (r + g) / 2 - b;
    }
    final gain = _contrastGain(lum);
    if (gain > 1) {
      for (var i = 0; i < n; i++) {
        lum[i] *= gain;
        redGreen[i] *= gain;
        yellowBlue[i] *= gain;
      }
    }
    final channels = [
      for (final c in [lum, redGreen, yellowBlue]) _blur(c, w, h, blurSigma),
    ];

    final dirX = Float32List(n);
    final dirY = Float32List(n);
    final magnitude = Float32List(n);
    for (var y = 1; y < h - 1; y++) {
      for (var x = 1; x < w - 1; x++) {
        final i = y * w + x;
        var jxx = 0.0;
        var jyy = 0.0;
        var jxy = 0.0;
        for (final p in channels) {
          final sx =
              (p[i - w + 1] +
                  2 * p[i + 1] +
                  p[i + w + 1] -
                  p[i - w - 1] -
                  2 * p[i - 1] -
                  p[i + w - 1]) /
              8;
          final sy =
              (p[i + w - 1] +
                  2 * p[i + w] +
                  p[i + w + 1] -
                  p[i - w - 1] -
                  2 * p[i - w] -
                  p[i - w + 1]) /
              8;
          jxx += sx * sx;
          jyy += sy * sy;
          jxy += sx * sy;
        }
        final half = (jxx - jyy) / 2;
        final largest = (jxx + jyy) / 2 + math.sqrt(half * half + jxy * jxy);
        final angle = 0.5 * math.atan2(2 * jxy, jxx - jyy);
        dirX[i] = math.cos(angle);
        dirY[i] = math.sin(angle);
        magnitude[i] = math.sqrt(largest);
      }
    }

    final sample = <double>[for (var i = 0; i < n; i += 7) magnitude[i]]
      ..sort();
    final threshold = math.max(
      0.6,
      PaperEdgeFinder._noiseMultiple * sample[sample.length ~/ 4],
    );

    const tan22 = 0.4142;
    final strength = Float32List(n);
    final normal = Float32List(n);
    for (var y = 1; y < h - 1; y++) {
      for (var x = 1; x < w - 1; x++) {
        final i = y * w + x;
        final m = magnitude[i];
        if (m < threshold) continue;
        final ax = dirX[i].abs();
        final ay = dirY[i].abs();
        final int before;
        final int after;
        if (ay <= ax * tan22) {
          before = i - 1;
          after = i + 1;
        } else if (ax <= ay * tan22) {
          before = i - w;
          after = i + w;
        } else if ((dirX[i] > 0) == (dirY[i] > 0)) {
          before = i - w - 1;
          after = i + w + 1;
        } else {
          before = i - w + 1;
          after = i + w - 1;
        }
        if (m < magnitude[before] || m <= magnitude[after]) continue;
        var angle = math.atan2(dirY[i], dirX[i]);
        if (angle < 0) angle += math.pi;
        if (angle >= math.pi) angle -= math.pi;
        strength[i] = m;
        normal[i] = angle;
      }
    }
    return _EdgeMap._(w, h, channels, strength, normal);
  }

  final int width;
  final int height;

  final List<Float32List> channels;

  Float32List get luminance => channels[0];

  final Float32List strength;

  final Float32List normal;

  late final ({double low, double high}) luminanceRange = () {
    final sample = <double>[
      for (var i = 0; i < luminance.length; i += 5) luminance[i],
    ]..sort();
    return (
      low: sample[sample.length ~/ 10],
      high: sample[sample.length * 9 ~/ 10],
    );
  }();

  double meanLuminance(List<Offset> corners) {
    var sum = 0.0;
    var count = 0;
    for (var a = 1; a <= 7; a++) {
      final u = a / 8;
      final top = Offset.lerp(corners[0], corners[1], u)!;
      final bottom = Offset.lerp(corners[3], corners[2], u)!;
      for (var b = 1; b <= 7; b++) {
        final p = Offset.lerp(top, bottom, b / 8)!;
        final x = p.dx.round();
        final y = p.dy.round();
        if (x < 0 || y < 0 || x >= width || y >= height) continue;
        sum += luminance[y * width + x];
        count++;
      }
    }
    return count == 0 ? 0 : sum / count;
  }

  double innerBandConsistency(List<Offset> corners) {
    const inset = 4.0;
    const samples = 15;
    final cx = corners.fold(0.0, (s, c) => s + c.dx) / 4;
    final cy = corners.fold(0.0, (s, c) => s + c.dy) / 4;
    final sides = <List<(double, double)>>[];
    for (var i = 0; i < 4; i++) {
      final a = corners[i];
      final b = corners[(i + 1) % 4];
      final length = (b - a).distance;
      if (length == 0) return 0;
      var nx = -(b.dy - a.dy) / length;
      var ny = (b.dx - a.dx) / length;
      final mid = Offset.lerp(a, b, 0.5)!;
      if ((cx - mid.dx) * nx + (cy - mid.dy) * ny < 0) {
        nx = -nx;
        ny = -ny;
      }
      final band = <(double, double)>[];
      for (var k = 1; k <= samples; k++) {
        final p = Offset.lerp(a, b, k / (samples + 1))!;
        final x = (p.dx + nx * inset).round();
        final y = (p.dy + ny * inset).round();
        if (x < 0 || y < 0 || x >= width || y >= height) continue;
        band.add((channels[1][y * width + x], channels[2][y * width + x]));
      }
      if (band.isEmpty) return 0;
      sides.add(band);
    }
    final paper = (
      _median([
        for (final band in sides)
          for (final s in band) s.$1,
      ]),
      _median([
        for (final band in sides)
          for (final s in band) s.$2,
      ]),
    );
    bool covered((double, double) s) {
      final d1 = s.$1 - paper.$1;
      final d2 = s.$2 - paper.$2;
      return d1 * d1 + d2 * d2 > _occluderColor * _occluderColor;
    }

    final bands = <(double, double)>[];
    for (final band in sides) {
      final visible = [
        for (final s in band)
          if (!covered(s)) s,
      ];
      final kept = visible.length * 3 >= band.length ? visible : band;
      bands.add((
        _median([for (final s in kept) s.$1]),
        _median([for (final s in kept) s.$2]),
      ));
    }
    var worst = 0.0;
    for (var i = 0; i < 4; i++) {
      for (var j = i + 1; j < 4; j++) {
        final d1 = bands[i].$1 - bands[j].$1;
        final d2 = bands[i].$2 - bands[j].$2;
        worst = math.max(worst, math.sqrt(d1 * d1 + d2 * d2));
      }
    }
    final ratio = worst / 10;
    return 1 / (1 + ratio * ratio * ratio * ratio);
  }

  static const double _occluderColor = 30;

  static double _contrastGain(Float32List lum) {
    final sample = <double>[for (var i = 0; i < lum.length; i += 7) lum[i]]
      ..sort();
    final span =
        sample[sample.length * 98 ~/ 100] - sample[sample.length * 2 ~/ 100];
    return (_normalSpan / math.max(span, 1)).clamp(1.0, 4.0);
  }

  static const double _normalSpan = 180;

  ({double luma, double chroma, double lift})? sideContrast(
    Offset a,
    Offset b,
    Offset center,
    double offset,
  ) {
    const samples = 15;
    final length = (b - a).distance;
    if (length == 0) return null;
    var nx = -(b.dy - a.dy) / length;
    var ny = (b.dx - a.dx) / length;
    final mid = Offset.lerp(a, b, 0.5)!;
    if ((center.dx - mid.dx) * nx + (center.dy - mid.dy) * ny < 0) {
      nx = -nx;
      ny = -ny;
    }
    final inside = [<double>[], <double>[], <double>[]];
    final outside = [<double>[], <double>[], <double>[]];
    for (var k = 1; k <= samples; k++) {
      final p = Offset.lerp(a, b, k / (samples + 1))!;
      final xi = (p.dx + nx * offset).round();
      final yi = (p.dy + ny * offset).round();
      final xo = (p.dx - nx * offset).round();
      final yo = (p.dy - ny * offset).round();
      if (xi < 0 || yi < 0 || xi >= width || yi >= height) continue;
      if (xo < 0 || yo < 0 || xo >= width || yo >= height) continue;
      for (var c = 0; c < 3; c++) {
        inside[c].add(channels[c][yi * width + xi]);
        outside[c].add(channels[c][yo * width + xo]);
      }
    }
    if (inside[0].length < 5) return null;
    final d1 = _median(inside[1]) - _median(outside[1]);
    final d2 = _median(inside[2]) - _median(outside[2]);
    final lift = _median(inside[0]) - _median(outside[0]);
    return (luma: lift.abs(), chroma: math.sqrt(d1 * d1 + d2 * d2), lift: lift);
  }

  static double _median(List<double> values) {
    values.sort();
    return values[values.length ~/ 2];
  }

  static Float32List _blur(Float32List source, int w, int h, double sigma) {
    final radius = (sigma * 3).ceil();
    final kernel = Float64List(2 * radius + 1);
    var total = 0.0;
    for (var k = -radius; k <= radius; k++) {
      final value = math.exp(-(k * k) / (2 * sigma * sigma));
      kernel[k + radius] = value;
      total += value;
    }
    for (var k = 0; k < kernel.length; k++) {
      kernel[k] /= total;
    }
    final horizontal = Float32List(w * h);
    for (var y = 0; y < h; y++) {
      final row = y * w;
      for (var x = 0; x < w; x++) {
        var sum = 0.0;
        for (var k = -radius; k <= radius; k++) {
          final xx = (x + k).clamp(0, w - 1);
          sum += source[row + xx] * kernel[k + radius];
        }
        horizontal[row + x] = sum;
      }
    }
    final out = Float32List(w * h);
    for (var y = 0; y < h; y++) {
      for (var x = 0; x < w; x++) {
        var sum = 0.0;
        for (var k = -radius; k <= radius; k++) {
          final yy = (y + k).clamp(0, h - 1);
          sum += horizontal[yy * w + x] * kernel[k + radius];
        }
        out[y * w + x] = sum;
      }
    }
    return out;
  }
}

class _Line {
  _Line(this.theta, this.rho, {this.isFrame = false})
    : nx = math.cos(theta),
      ny = math.sin(theta);

  static List<_Line> frameOf(int w, int h) => [
    _Line(0, 0, isFrame: true),
    _Line(0, w - 1.0, isFrame: true),
    _Line(math.pi / 2, 0, isFrame: true),
    _Line(math.pi / 2, h - 1.0, isFrame: true),
  ];

  final bool isFrame;

  final double theta;
  final double rho;
  final double nx;
  final double ny;

  Offset at(double t) => Offset(rho * nx - t * ny, rho * ny + t * nx);

  double paramOf(Offset p) => -p.dx * ny + p.dy * nx;

  double offsetOf(double x, double y) => x * nx + y * ny - rho;

  Offset? intersect(_Line other) {
    final det = nx * other.ny - ny * other.nx;
    if (det.abs() < 1e-6) return null;
    return Offset(
      (rho * other.ny - ny * other.rho) / det,
      (nx * other.rho - rho * other.nx) / det,
    );
  }

  bool alignedWith(double angle) {
    var diff = (angle - theta).abs();
    if (diff > math.pi / 2) diff = math.pi - diff;
    return diff <= PaperEdgeFinder._supportAngle;
  }

  bool isNear(_Line other) {
    var diff = (theta - other.theta).abs();
    final wrapped = diff > math.pi / 2;
    if (wrapped) diff = math.pi - diff;
    final distance = wrapped
        ? (rho + other.rho).abs()
        : (rho - other.rho).abs();
    return diff <= math.pi / 180 && distance <= 2;
  }

  late final double _t0;
  late final Int32List _pixels;
  late final Float32List _support;

  late final int longestRun;

  void measureSupport(_EdgeMap edges) {
    final w = edges.width;
    final h = edges.height;
    final half = math.sqrt(w * w + h * h);
    _t0 = -half;
    final count = (2 * half).ceil() + 1;
    final pixels = Int32List(count);
    final prefix = Float32List(count + 1);
    for (var k = 0; k < count; k++) {
      final p = at(_t0 + k);
      var found = -1;
      for (
        var j = 0;
        j <= 2 * PaperEdgeFinder._supportReach && found < 0;
        j++
      ) {
        final s = j.isOdd ? -(j + 1) ~/ 2 : j ~/ 2;
        final x = (p.dx + s * nx).round();
        final y = (p.dy + s * ny).round();
        if (x < 0 || y < 0 || x >= w || y >= h) continue;
        final i = y * w + x;
        if (edges.strength[i] > 0 && alignedWith(edges.normal[i])) found = i;
      }
      pixels[k] = found;
      prefix[k + 1] = prefix[k] + (found >= 0 ? 1 : 0);
    }
    _pixels = pixels;
    _support = prefix;
    longestRun = _longestRun(null);
  }

  int unclaimedRun(Uint8List claimed) => _longestRun(claimed);

  void claim(_EdgeMap edges, Uint8List claimed) {
    final w = edges.width;
    final h = edges.height;
    for (final i in _pixels) {
      if (i < 0) continue;
      final x = i % w;
      final y = i ~/ w;
      for (var s = -1; s <= 1; s++) {
        final xx = (x + s * nx).round();
        final yy = (y + s * ny).round();
        if (xx < 0 || yy < 0 || xx >= w || yy >= h) continue;
        claimed[yy * w + xx] = 1;
      }
    }
  }

  int _longestRun(Uint8List? claimed) {
    var longest = 0;
    var runStart = -1;
    var lastHit = -1;
    for (var k = 0; k < _pixels.length; k++) {
      final i = _pixels[k];
      if (i < 0 || (claimed != null && claimed[i] != 0)) continue;
      if (runStart < 0 || k - lastHit - 1 > PaperEdgeFinder._runGap) {
        runStart = k;
      }
      lastHit = k;
      longest = math.max(longest, k - runStart + 1);
    }
    return longest;
  }

  double supportBetween(Offset a, Offset b) {
    final last = _support.length - 1;
    final ka = (paramOf(a) - _t0).round().clamp(0, last);
    final kb = (paramOf(b) - _t0).round().clamp(0, last);
    final lo = math.min(ka, kb);
    final hi = math.max(ka, kb);
    if (hi == lo) return 0;
    return (_support[hi] - _support[lo]) / (hi - lo);
  }
}

class _Pair {
  _Pair(this.a, this.b, this.angle);

  final _Line a;
  final _Line b;

  final double angle;

  bool shares(_Pair other) =>
      identical(a, other.a) ||
      identical(a, other.b) ||
      identical(b, other.a) ||
      identical(b, other.b);
}

class _Candidate {
  _Candidate(
    this.sides,
    this.corners, {
    required this.base,
    required this.cornerEvidence,
    this.partial = false,
    this.strong = false,
  });

  final bool partial;

  final List<_Line> sides;
  final List<Offset> corners;

  final double base;

  final List<double> cornerEvidence;

  final bool strong;

  late final double score =
      base *
      PaperEdgeFinder._cornerScore(
        cornerEvidence,
        strong
            ? PaperEdgeFinder._strongCornerFloor
            : PaperEdgeFinder._cornerFloor,
      );

  _Candidate relaxed() => strong
      ? this
      : _Candidate(
          sides,
          corners,
          base: base,
          cornerEvidence: cornerEvidence,
          partial: partial,
          strong: true,
        );
}
