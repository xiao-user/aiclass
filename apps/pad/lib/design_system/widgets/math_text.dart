import 'package:flutter_math_fork/flutter_math.dart';
import 'package:material_ui/material_ui.dart';

import '../motion/grapheme_reveal.dart';
import 'rich_text_parser.dart';

/// 文字与行内公式混排。公式解析失败时退回显示源码，不会白屏。
class MathText extends StatelessWidget {
  const MathText(
    this.source, {
    super.key,
    this.style,
    this.textAlign,
    this.maxLines,
    this.streaming = false,
    this.reveal = false,
  });

  final String source;
  final TextStyle? style;
  final TextAlign? textAlign;
  final int? maxLines;

  /// 正在流式输出时，未闭合的公式显示为占位符，而不是一闪而过的源码。
  final bool streaming;

  /// 新到的字逐个显现（[GraphemeRevealText]）：AI 这一轮正在流式到达的文字。
  /// 已有的内容（恢复会话、往回翻看）不要传；source 变长时只有新增的字播。
  final bool reveal;

  @override
  Widget build(BuildContext context) {
    final base = DefaultTextStyle.of(context).style.merge(style);
    final segments = parseRichText(source, streaming: streaming);
    final span = TextSpan(
      children: [for (final s in segments) segmentSpan(s, base)],
    );
    final overflow = maxLines == null ? null : TextOverflow.ellipsis;
    if (reveal) {
      return GraphemeRevealText(
        span,
        textAlign: textAlign,
        maxLines: maxLines,
        overflow: overflow,
      );
    }
    return Text.rich(
      span,
      textAlign: textAlign,
      maxLines: maxLines,
      overflow: overflow,
    );
  }

  /// 一段文字或公式排成的样子（`AppMarkedText`、字幕也用同一套排法）。
  static InlineSpan segmentSpan(RichSegment segment, TextStyle base) {
    return switch (segment) {
      TextSegment(:final text, :final bold) => TextSpan(
        text: text,
        style: bold ? base.copyWith(fontWeight: FontWeight.w700) : base,
      ),
      MathSegment(:final latex, :final display) =>
        (display ? null : _plainSpan(latex, base)) ??
            _mathSpan(latex, display, base),
      PendingMathSegment() => TextSpan(
        text: ' … ',
        style: base.copyWith(color: base.color?.withValues(alpha: 0.5)),
      ),
    };
  }

  /// 公式源码超过这个长度就允许在中间断行（`texBreak`）。再短的公式一行放得下，不值得拆。
  static const _breakAbove = 14;

  /// 复杂公式。比一行宽的公式会在运算符、逗号、分号处换行，每一段还放不下就整体缩小：
  /// 不能让公式冲出容器（实测整个题库里有 4% 的题在 440 宽的题目卡里会溢出，字号 130% 时 21%）。
  static InlineSpan _mathSpan(String latex, bool display, TextStyle base) {
    final long = latex.length > _breakAbove;
    final source = compatible(latex);
    final math = Math.tex(
      long ? withBreakPoints(source) : source,
      mathStyle: display ? MathStyle.display : MathStyle.text,
      textStyle: base,
      // 嵌在文字里的组件，Flutter 自己会按系统字号放大；公式组件不能再放大一次（否则字号 130% 时
      // 公式比旁边的文字大 1.3 倍，也是溢出的原因之一）
      textScaleFactor: 1,
      onErrorFallback: (error) => Text(latex, style: base),
    );
    final parts = long ? math.texBreak().parts : [math];
    return TextSpan(
      children: [
        for (final part in parts)
          WidgetSpan(
            alignment: PlaceholderAlignment.middle,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: part,
            ),
          ),
      ],
    );
  }

  /// 试卷里常见、公式组件不认识的写法，换成它认识的：圆弧 `\overparen{AB}`（整个题库里有 18 道题用到）
  /// 不换的话整条公式解析失败，显示成一长串源码。
  @visibleForTesting
  static String compatible(String latex) => latex.replaceAllMapped(
    RegExp(r'\\(?:overparen|wideparen|overgroup)(?![a-zA-Z])'),
    (_) => r'\widehat',
  );

  /// 在最外层的逗号、分号后面加 `\allowbreak`（TeX 自己只会在等号、加减号后面断行）。
  /// 括号、`\left…\right`、花括号里面的不加：坐标 `A(-2, y_1)` 不该从中间断开。
  @visibleForTesting
  static String withBreakPoints(String latex) {
    final out = StringBuffer();
    var depth = 0;
    var i = 0;
    while (i < latex.length) {
      final c = latex[i];
      if (c == r'\') {
        var end = i + 1;
        if (end < latex.length && _letter.hasMatch(latex[end])) {
          while (end < latex.length && _letter.hasMatch(latex[end])) {
            end++;
          }
          final name = latex.substring(i + 1, end);
          if (name == 'left') depth++;
          if (name == 'right' && depth > 0) depth--;
        } else if (end < latex.length) {
          // \{ \} 是显示出来的集合花括号，像括号一样不拆开；\, \% 这类转义连同后面一个字符原样输出
          if (latex[end] == '{') depth++;
          if (latex[end] == '}' && depth > 0) depth--;
          end++;
        }
        out.write(latex.substring(i, end));
        i = end;
        continue;
      }
      out.write(c);
      if ('([{'.contains(c)) depth++;
      if (')]}'.contains(c) && depth > 0) depth--;
      if (depth == 0 && ',;，；、'.contains(c)) out.write(r'\allowbreak ');
      i++;
    }
    return out.toString();
  }

  static final _simpleLatex = RegExp(r'^[0-9A-Za-z.,+\-=()<>% ]+$');
  static final _letter = RegExp('[A-Za-z]');

  /// 简单公式（如 `20\%`、`0.8x`、`AB`）直接按文字排版：和中文一起正常断行，
  /// 不会把句号挤到下一行行首，也比公式组件轻得多。字母按数学习惯用斜体。
  static TextSpan? _plainSpan(String latex, TextStyle base) {
    final text = latex.replaceAll(r'\%', '%').replaceAll(r'\,', ' ').trim();
    if (text.isEmpty || !_simpleLatex.hasMatch(text)) return null;
    final spans = <TextSpan>[];
    final run = StringBuffer();
    bool? italicRun;
    void flush() {
      if (run.isEmpty) return;
      spans.add(
        TextSpan(
          text: run.toString(),
          style: italicRun! ? base.copyWith(fontStyle: FontStyle.italic) : base,
        ),
      );
      run.clear();
    }

    for (final ch in text.replaceAll('-', '−').split('')) {
      final italic = _letter.hasMatch(ch);
      if (italicRun != null && italic != italicRun) flush();
      italicRun = italic;
      run.write(ch);
    }
    flush();
    return TextSpan(children: spans);
  }
}

/// 独立一行的公式；太长时可以横向滚动。
class MathDisplay extends StatelessWidget {
  const MathDisplay(this.latex, {super.key, this.style});

  final String latex;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    // 公式一律用常规字重，标题字重会让整条公式变粗
    final textStyle = (style ?? Theme.of(context).textTheme.titleLarge)
        ?.copyWith(fontWeight: FontWeight.w400);
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Math.tex(
        MathText.compatible(latex),
        textStyle: textStyle,
        onErrorFallback: (error) => Text(latex, style: textStyle),
      ),
    );
  }
}

/// 一行公式（板书里一行一个等式）：整条公式当一个整体排，放不下就整体缩小，不换行也不滚动。
///
/// [MathText] 对超过 14 个字符的公式会在等号、运算符处断成几段，每段单独排，段与段之间的空隙不对
/// （`x=96÷0.8=120` 会变成“x =96÷0.8 =120”）；板上的一行公式一般不长，缩一点就放得下，用这个更整齐。
/// 超过 [wrapAbove] 个字符的才交给 [MathText] 换行，免得缩得太小。
class MathLine extends StatelessWidget {
  const MathLine(this.latex, {super.key, this.style});

  /// LaTeX，不带 `$`。
  final String latex;
  final TextStyle? style;

  static const wrapAbove = 48;

  @override
  Widget build(BuildContext context) {
    if (latex.length > wrapAbove) {
      return MathText('\$\$$latex\$\$', style: style);
    }
    final textStyle = DefaultTextStyle.of(context).style.merge(style);
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: AlignmentDirectional.centerStart,
      child: Math.tex(
        MathText.compatible(latex),
        textStyle: textStyle,
        onErrorFallback: (error) => Text(latex, style: textStyle),
      ),
    );
  }
}
