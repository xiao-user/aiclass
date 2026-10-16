import 'dart:math' as math;

import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import '../tokens.dart';
import 'spring.dart';

/// 新出现的字逐个显现：每个字不透明度 0→1、高斯模糊 6→0，时长 [AppMotion.reveal]，
/// 曲线 [AppMotion.revealCurve]，相邻两个字晚 [AppMotion.revealStagger]。
///
/// 用在 AI 的流式文字、思考行换了下一句。**哪些字算"新"**：和上一次画的相比，前面一样的部分不动，
/// 后面的才算新——流式追加时只有尾巴在动；整句换掉就整句重播。[animateInitial] 决定
/// 第一次构建时已有的字算不算新（流式到达的块是 true，恢复出来的内容不要用这个组件）。
///
/// 一批新字最长 [AppMotion.revealSpan] 显现完（含最后一个字自己的 [AppMotion.reveal]）：
/// 字多就把间隔压紧，不让学生干等。
/// 公式（`WidgetSpan`）整体淡入、不逐字。动画只改颜色和模糊，不改字形和排版。
/// "减少动态效果"时直接显示全部；`TickerMode` 关闭时暂停。
class GraphemeRevealText extends StatefulWidget {
  const GraphemeRevealText(
    this.span, {
    super.key,
    this.textAlign,
    this.maxLines,
    this.overflow,
    this.animateInitial = true,
  });

  /// 一段纯文字。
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

/// 排平以后的一段：一段带样式的文字，或者一个公式。
class _Leaf {
  _Leaf.text(this.text, this.style)
    : chars = text!.characters.toList(),
      widget = null;

  _Leaf.widget(this.widget, this.style) : text = null, chars = const ['￼'];

  final String? text;
  final WidgetSpan? widget;
  final TextStyle? style;

  /// 这一段里的每个"字"（字形簇）；公式算一个。
  final List<String> chars;
}

class _GraphemeRevealTextState extends State<GraphemeRevealText>
    with SingleTickerProviderStateMixin {
  /// 模糊的起点（高斯模糊的标准差，和参考动效的 `blur(6px)` 一样）。
  static const double _blur = 6;

  late final Ticker _ticker = createTicker(_tick);

  /// 这个组件自己的时间轴：只在动画进行时往前走，停下来就不动。
  Duration _clock = Duration.zero;
  Duration _runStart = Duration.zero;

  List<_Leaf> _leaves = const [];
  List<String> _chars = const [];

  /// 前面这么多个字已经完全显现、不用再管了。
  int _settled = 0;

  /// 从 [_settled] 起每个字开始显现的时刻（[_clock] 的时间轴）。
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

  /// 有字在显现就让计时走起来；"减少动态效果"开着就不播，直接算显现完。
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

  /// 读进新的内容，算出哪些字是新的、各自什么时候开始显现。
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
    // 前面一样的部分保持原样；后面没变的字沿用原来的时刻，其余都是新的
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

  /// 没开始显现的字（以及新来的字）从现在起等间隔排开：间隔 30 ms，字太多就压紧，
  /// 保证最后一个字不晚于现在起 [AppMotion.revealSpan]。已经开始的字不动。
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
    // 最后一个字显现完（它开始以后还要 reveal 这么久）也不晚于 revealSpan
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

  /// 前面已经显现完的字归到 [_settled] 里。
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

  /// 前面显现完的字按原样，后面的字一个字一个 span，各自带着此刻的透明度和模糊。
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
      final color = resolved.color ?? const Color(0xFF000000);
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

  /// 第 [index] 个字此刻显现到哪（0 是还没开始，1 是显现完）。
  double _level(int index) {
    final birth = _births[index - _settled];
    final t = (_clock - birth).inMicroseconds / AppMotion.reveal.inMicroseconds;
    return AppMotion.revealCurve.transform(t.clamp(0.0, 1.0));
  }
}
