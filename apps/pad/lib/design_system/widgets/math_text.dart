import 'package:flutter_math_fork/flutter_math.dart';
import 'package:material_ui/material_ui.dart';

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
  });

  final String source;
  final TextStyle? style;
  final TextAlign? textAlign;
  final int? maxLines;

  /// 正在流式输出时，未闭合的公式显示为占位符，而不是一闪而过的源码。
  final bool streaming;

  @override
  Widget build(BuildContext context) {
    final base = DefaultTextStyle.of(context).style.merge(style);
    final segments = parseRichText(source, streaming: streaming);
    return Text.rich(
      TextSpan(children: [for (final s in segments) _span(s, base)]),
      textAlign: textAlign,
      maxLines: maxLines,
      overflow: maxLines == null ? null : TextOverflow.ellipsis,
    );
  }

  InlineSpan _span(RichSegment segment, TextStyle base) {
    return switch (segment) {
      TextSegment(:final text, :final bold) => TextSpan(
        text: text,
        style: bold ? base.copyWith(fontWeight: FontWeight.w700) : base,
      ),
      MathSegment(:final latex, :final display) =>
        (display ? null : _plainSpan(latex, base)) ??
            WidgetSpan(
              alignment: PlaceholderAlignment.middle,
              child: Math.tex(
                latex,
                mathStyle: display ? MathStyle.display : MathStyle.text,
                textStyle: base,
                onErrorFallback: (error) => Text(latex, style: base),
              ),
            ),
      PendingMathSegment() => TextSpan(
        text: ' … ',
        style: base.copyWith(color: base.color?.withValues(alpha: 0.5)),
      ),
    };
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
        latex,
        textStyle: textStyle,
        onErrorFallback: (error) => Text(latex, style: textStyle),
      ),
    );
  }
}
