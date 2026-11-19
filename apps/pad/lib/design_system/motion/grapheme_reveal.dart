import 'dart:math' as math;

import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import '../tokens.dart';
import 'spring.dart';

class GraphemeRevealText extends StatefulWidget {
  const GraphemeRevealText(
    this.span, {
    super.key,
    this.textAlign,
    this.maxLines,
    this.overflow,
    this.animateInitial = true,
  });

  GraphemeRevealText.text(
    String text, {
    Key? key,
    TextStyle? style,
    TextAlign? textAlign,
    int? maxLines,
    TextOverflow? overflow,
    bool animateInitial = true,
  }) : this(
         TextSpan(text: text, style: style),
         key: key,
         textAlign: textAlign,
         maxLines: maxLines,
         overflow: overflow,
         animateInitial: animateInitial,
       );

  final InlineSpan span;
  final TextAlign? textAlign;
  final int? maxLines;
  final TextOverflow? overflow;
  final bool animateInitial;

  @override
  State<GraphemeRevealText> createState() => _GraphemeRevealTextState();
}

class _Leaf {
  _Leaf.text(this.text, this.style)
    : chars = text!.characters.toList(),
      widget = null;

  _Leaf.widget(this.widget, this.style) : text = null, chars = const ['￼'];

  final String? text;
  final WidgetSpan? widget;
  final TextStyle? style;

  final List<String> chars;
}

class _GraphemeRevealTextState extends State<GraphemeRevealText>
    with SingleTickerProviderStateMixin {
  static const double _blur = 6;

  late final Ticker _ticker = createTicker(_tick);

  Duration _clock = Duration.zero;
  Duration _runStart = Duration.zero;

  List<_Leaf> _leaves = const [];
  List<String> _chars = const [];

  int _settled = 0;

  List<Duration> _births = [];

  @override
  void initState() {
    super.initState();
    _ingest(widget.animateInitial);
  }

  @override
  void didUpdateWidget(GraphemeRevealText oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.span == oldWidget.span) return;
    _ingest(true);
    _run();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _run();
  }

  void _run() {
    if (context.reduceMotion) {
      _settled = _chars.length;
      _births = [];
      _ticker.stop();
      return;
    }
    if (_births.isNotEmpty && !_ticker.isActive) {
      _runStart = _clock;
      _ticker.start();
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  void _ingest(bool animate) {
    final leaves = <_Leaf>[];
    _flatten(widget.span, null, leaves);
    final next = [for (final leaf in leaves) ...leaf.chars];
    final previous = _chars;
    _leaves = leaves;
    _chars = next;

    if (!animate) {
      _settled = next.length;
      _births = [];
      return;
    }
    var common = 0;
    final limit = math.min(previous.length, next.length);
    while (common < limit && previous[common] == next[common]) {
      common++;
    }
    var kept = <Duration>[];
    if (common >= _settled) {
      kept = _births.sublist(0, math.min(_births.length, common - _settled));
    } else {
      _settled = common;
    }
    final start = _settled + kept.length;
    final fresh = next.length - start;
    _births = [...kept, for (var i = 0; i < fresh; i++) Duration.zero];
    _respace(kept.length);
    _advance();
  }

  void _respace(int keptCount) {
    var firstPending = keptCount;
    for (var i = 0; i < keptCount; i++) {
      if (_births[i] > _clock) {
        firstPending = i;
        break;
      }
    }
    final pending = _births.length - firstPending;
    if (pending <= 0) return;
    final step = Duration(
      microseconds: math.min(
        AppMotion.revealStagger.inMicroseconds,
        (AppMotion.revealSpan - AppMotion.reveal).inMicroseconds ~/ pending,
      ),
    );
    for (var i = 0; i < pending; i++) {
      _births[firstPending + i] = _clock + step * i;
    }
  }

  void _advance() {
    var done = 0;
    while (done < _births.length &&
        _births[done] + AppMotion.reveal <= _clock) {
      done++;
    }
    if (done == 0) return;
    _births = _births.sublist(done);
    _settled += done;
  }

  void _tick(Duration elapsed) {
    _clock = _runStart + elapsed;
    _advance();
    if (_births.isEmpty) _ticker.stop();
    setState(() {});
  }

  static void _flatten(InlineSpan span, TextStyle? parent, List<_Leaf> out) {
    if (span is TextSpan) {
      final own = span.style;
      final style = own == null ? parent : (parent?.merge(own) ?? own);
      final text = span.text;
      if (text != null && text.isNotEmpty) out.add(_Leaf.text(text, style));
      for (final child in span.children ?? const <InlineSpan>[]) {
        _flatten(child, style, out);
      }
    } else if (span is WidgetSpan) {
      out.add(_Leaf.widget(span, parent));
    }
  }

  @override
  Widget build(BuildContext context) {
    final animating = _births.isNotEmpty && !context.reduceMotion;
    return Text.rich(
      animating ? _animatedSpan(context) : widget.span,
      textAlign: widget.textAlign,
      maxLines: widget.maxLines,
      overflow: widget.overflow,
    );
  }

  TextSpan _animatedSpan(BuildContext context) {
    final inherited = DefaultTextStyle.of(context).style;
    final children = <InlineSpan>[];
    var index = 0;
    for (final leaf in _leaves) {
      final count = leaf.chars.length;
      final widgetSpan = leaf.widget;
      if (widgetSpan != null) {
        children.add(
          index < _settled
              ? widgetSpan
              : WidgetSpan(
                  alignment: widgetSpan.alignment,
                  baseline: widgetSpan.baseline,
                  style: widgetSpan.style,
                  child: Opacity(
                    opacity: _level(index),
                    child: widgetSpan.child,
                  ),
                ),
        );
        index += count;
        continue;
      }
      final resolved = inherited.merge(leaf.style);
      final color = resolved.color ?? AppPalette.black;
      var plain = StringBuffer();
      void flush() {
        if (plain.isEmpty) return;
        children.add(TextSpan(text: plain.toString(), style: leaf.style));
        plain = StringBuffer();
      }

      for (var k = 0; k < count; k++, index++) {
        final level = index < _settled ? 1.0 : _level(index);
        if (level >= 1) {
          plain.write(leaf.chars[k]);
          continue;
        }
        flush();
        children.add(
          TextSpan(
            text: leaf.chars[k],
            style: (leaf.style ?? const TextStyle()).copyWith(
              color: level <= 0 ? color.withValues(alpha: 0) : null,
              foreground: level <= 0
                  ? null
                  : (Paint()
                      ..color = color.withValues(alpha: color.a * level)
                      ..maskFilter = _blur * (1 - level) < 0.05
                          ? null
                          : MaskFilter.blur(
                              BlurStyle.normal,
                              _blur * (1 - level),
                            )),
            ),
          ),
        );
      }
      flush();
    }
    return TextSpan(children: children);
  }

  double _level(int index) {
    final birth = _births[index - _settled];
    final t = (_clock - birth).inMicroseconds / AppMotion.reveal.inMicroseconds;
    return AppMotion.revealCurve.transform(t.clamp(0.0, 1.0));
  }
}
