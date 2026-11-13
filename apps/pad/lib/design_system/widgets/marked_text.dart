import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import '../app_colors.dart';
import '../app_tone.dart';
import '../tokens.dart';
import 'app_board.dart';
import 'math_text.dart';
import 'rich_text_parser.dart';

/// 带马克笔标注的文字（板书讲解的题目协同标注，explain.md「题目协同标注」）。
///
/// 和 [MathText] 一样排文字和行内公式；[marks] 是原文 [source] 里要标的范围（UTF-16 下标），
/// 在那几个字下面画马克笔底（提示语气的马克笔黄，不新增令牌）。新出现的标注从左往右划过去
/// （`AppMotion.slow`），去掉的淡出（`AppMotion.fast`）；范围碰到公式就整个公式一起亮。
/// 标注只重画、不重排，也不重建公式。"减少动态效果"时直接出现、直接消失。读屏照常读文字。
class AppMarkedText extends StatefulWidget {
  const AppMarkedText(
    this.source, {
    super.key,
    this.style,
    this.marks = const [],
  });

  final String source;
  final TextStyle? style;
  final List<TextRange> marks;

  @override
  State<AppMarkedText> createState() => _AppMarkedTextState();
}

/// 一处要画的标注：排好的段落里的范围，划到多少（0～1），多不透明（0～1）。
@immutable
class PaintedTextMark {
  const PaintedTextMark(this.start, this.end, this.progress, this.opacity);

  final int start;
  final int end;
  final double progress;
  final double opacity;
}

class _AppMarkedTextState extends State<AppMarkedText>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker = createTicker(_tick);
  final _painted = ValueNotifier<List<PaintedTextMark>>(const []);

  /// 早就出现了的标注（划完了）记成这个时刻。
  static const _settled = Duration(days: -1);

  /// 每个标注什么时候出现的（时钟读数）；正在淡出的什么时候开始淡。
  final _since = <TextRange, Duration>{};
  final _leaving = <TextRange, Duration>{};
  Duration _now = Duration.zero;

  // 排版缓存：原文、字体变了才重算
  String? _laidSource;
  TextStyle? _laidStyle;
  InlineSpan _span = const TextSpan();
  List<int> _paragraphStart = const [];
  List<int> _paragraphEnd = const [];

  @override
  void initState() {
    super.initState();
    for (final mark in widget.marks) {
      _since[mark] = _settled; // 一开始就在的：不重播
    }
  }

  @override
  void didUpdateWidget(AppMarkedText old) {
    super.didUpdateWidget(old);
    final now = _ticker.isActive ? _now : Duration.zero;
    if (!_ticker.isActive) _now = Duration.zero;
    for (final mark in widget.marks) {
      if (!_since.containsKey(mark)) {
        _since[mark] = now;
        _leaving.remove(mark);
      }
    }
    for (final mark in _since.keys.toList()) {
      if (!widget.marks.contains(mark)) {
        _since.remove(mark);
        _leaving[mark] = now;
      }
    }
    _start();
  }

  @override
  void dispose() {
    _ticker.dispose();
    _painted.dispose();
    super.dispose();
  }

  bool get _instant => MediaQuery.disableAnimationsOf(context);

  void _start() {
    if (_instant) {
      _leaving.clear();
      _since.updateAll((_, _) => _settled);
      _publish();
      return;
    }
    if (!_ticker.isActive) unawaited(_ticker.start());
    _publish();
  }

  void _tick(Duration elapsed) {
    _now = elapsed;
    _publish();
    const sweep = AppMotion.slow;
    const fade = AppMotion.fast;
    final busy =
        _since.values.any((t) => _now - t < sweep) ||
        _leaving.values.any((t) => _now - t < fade);
    _leaving.removeWhere((_, t) => _now - t >= fade);
    if (!busy) {
      _ticker.stop();
      _since.updateAll((_, _) => _settled);
      _now = Duration.zero;
    }
  }

  void _publish() {
    final out = <PaintedTextMark>[];
    void add(TextRange mark, double progress, double opacity) {
      final range = _paragraphRange(mark);
      if (range == null || opacity <= 0) return;
      out.add(PaintedTextMark(range.$1, range.$2, progress, opacity));
    }

    for (final MapEntry(key: mark, value: since) in _leaving.entries) {
      final t = (_now - since).inMicroseconds / AppMotion.fast.inMicroseconds;
      add(mark, 1, 1 - AppMotion.exit.transform(t.clamp(0.0, 1.0)));
    }
    for (final MapEntry(key: mark, value: since) in _since.entries) {
      final t = (_now - since).inMicroseconds / AppMotion.slow.inMicroseconds;
      add(mark, AppMotion.standard.transform(t.clamp(0.0, 1.0)), 1);
    }
    _painted.value = out;
  }

  /// 原文范围 → 排好的段落里的范围；落在公式里的字都算整个公式。范围里一个排出来的字都没有就是 null。
  (int, int)? _paragraphRange(TextRange mark) {
    int? start;
    int? end;
    final limit = math.min(mark.end, _paragraphStart.length);
    for (var i = math.max(mark.start, 0); i < limit; i++) {
      if (_paragraphEnd[i] <= _paragraphStart[i]) continue;
      start = math.min(start ?? _paragraphStart[i], _paragraphStart[i]);
      end = math.max(end ?? _paragraphEnd[i], _paragraphEnd[i]);
    }
    return start == null || end == null ? null : (start, end);
  }

  void _layout(TextStyle base) {
    if (_laidSource == widget.source && _laidStyle == base) return;
    _laidSource = widget.source;
    _laidStyle = base;
    final source = widget.source;
    final starts = List<int>.filled(source.length, 0);
    final ends = List<int>.filled(source.length, 0);
    final children = <InlineSpan>[];
    var offset = 0;
    for (final segment in parseRichText(source, withOffsets: true)) {
      final span = MathText.segmentSpan(segment, base);
      final length = span
          .toPlainText(includeSemanticsLabels: false)
          .length;
      switch (segment) {
        case TextSegment(:final sourceIndex?):
          for (var k = 0; k < sourceIndex.length; k++) {
            starts[sourceIndex[k]] = offset + k;
            ends[sourceIndex[k]] = offset + k + 1;
          }
        case MathSegment(:final sourceStart, :final sourceEnd)
            when sourceStart >= 0:
          for (var i = sourceStart; i < sourceEnd; i++) {
            starts[i] = offset;
            ends[i] = offset + length;
          }
        default:
          break;
      }
      offset += length;
      children.add(span);
    }
    _span = TextSpan(children: children);
    _paragraphStart = starts;
    _paragraphEnd = ends;
  }

  @override
  Widget build(BuildContext context) {
    final base = DefaultTextStyle.of(context).style.merge(widget.style);
    _layout(base);
    _publish();
    final marker = context.tone(AppTone.hint).marker;
    return _MarkedParagraph(
      painted: _painted,
      color: marker.withValues(
        alpha: AppBoardLine.highlightAlphaFor(context.colors.brightness),
      ),
      child: RichText(
        text: _span,
        textScaler: MediaQuery.textScalerOf(context),
        textHeightBehavior: DefaultTextHeightBehavior.maybeOf(context),
      ),
    );
  }
}

/// 在子组件（[RichText] 排好的段落）的字形框下面画标注；标注变了只重画。
class _MarkedParagraph extends SingleChildRenderObjectWidget {
  const _MarkedParagraph({
    required this.painted,
    required this.color,
    required super.child,
  });

  final ValueListenable<List<PaintedTextMark>> painted;
  final Color color;

  @override
  RenderMarkedParagraph createRenderObject(BuildContext context) =>
      RenderMarkedParagraph(painted, color);

  @override
  void updateRenderObject(
    BuildContext context,
    RenderMarkedParagraph renderObject,
  ) => renderObject.update(painted, color);
}

class RenderMarkedParagraph extends RenderProxyBox {
  RenderMarkedParagraph(this._painted, this._color);

  ValueListenable<List<PaintedTextMark>> _painted;
  Color _color;

  /// 最近一次画出来的标注框（本组件坐标），测试用。
  @visibleForTesting
  List<Rect> paintedRects = const [];

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _painted.addListener(markNeedsPaint);
  }

  @override
  void detach() {
    _painted.removeListener(markNeedsPaint);
    super.detach();
  }

  void update(ValueListenable<List<PaintedTextMark>> painted, Color color) {
    if (!identical(painted, _painted)) {
      if (attached) _painted.removeListener(markNeedsPaint);
      _painted = painted;
      if (attached) _painted.addListener(markNeedsPaint);
    }
    if (color != _color) _color = color;
    markNeedsPaint();
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final paragraph = child;
    final rects = <Rect>[];
    if (paragraph is RenderParagraph) {
      final canvas = context.canvas;
      for (final mark in _painted.value) {
        final boxes = paragraph.getBoxesForSelection(
          TextSelection(baseOffset: mark.start, extentOffset: mark.end),
        );
        if (boxes.isEmpty) continue;
        final total = boxes.fold<double>(0, (sum, b) => sum + b.right - b.left);
        var budget = total * mark.progress;
        final paint = Paint()
          ..color = _color.withValues(alpha: _color.a * mark.opacity);
        for (final box in boxes) {
          if (budget <= 0) break;
          final width = math.min(box.right - box.left, budget);
          budget -= width;
          final rect = Rect.fromLTRB(
            box.left - AppSpacing.xs / 2,
            box.top - AppSpacing.xs / 2,
            box.left + width + AppSpacing.xs / 2,
            box.bottom + AppSpacing.xs / 2,
          );
          rects.add(rect);
          canvas.drawRSuperellipse(
            ui.RSuperellipse.fromRectAndRadius(
              rect.shift(offset),
              const Radius.circular(AppRadii.xs),
            ),
            paint,
          );
        }
      }
    }
    paintedRects = rects;
    super.paint(context, offset);
  }
}
