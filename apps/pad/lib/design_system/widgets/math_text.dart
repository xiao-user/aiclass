import 'package:flutter_math_fork/flutter_math.dart';
import 'package:material_ui/material_ui.dart';

import '../motion/grapheme_reveal.dart';
import 'rich_text_parser.dart';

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

  final bool streaming;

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

  static const _breakAbove = 14;

  static InlineSpan _mathSpan(String latex, bool display, TextStyle base) {
    final long = latex.length > _breakAbove;
    final source = compatible(latex);
    final math = Math.tex(
      long ? withBreakPoints(source) : source,
      mathStyle: display ? MathStyle.display : MathStyle.text,
      textStyle: base,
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

  @visibleForTesting
  static String compatible(String latex) => latex.replaceAllMapped(
    RegExp(r'\\(?:overparen|wideparen|overgroup)(?![a-zA-Z])'),
    (_) => r'\widehat',
  );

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

class MathDisplay extends StatelessWidget {
  const MathDisplay(this.latex, {super.key, this.style});

  final String latex;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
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

class MathLine extends StatelessWidget {
  const MathLine(this.latex, {super.key, this.style});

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
