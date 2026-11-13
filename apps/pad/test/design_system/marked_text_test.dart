import 'dart:math' as math;

import 'package:aiclass_pad/design_system/design_system.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'design_harness.dart';

const _source = r'某商店将进价为 80 元的商品按标价的八折出售，仍可获利 $20\%$。';

TextRange _range(String quote) {
  final at = _source.indexOf(quote);
  return TextRange(start: at, end: at + quote.length);
}

// allRenderObjects 里同一个渲染对象会出现多次（组件元素也报它下面的渲染对象）
RenderMarkedParagraph _render(WidgetTester tester) =>
    tester.allRenderObjects.whereType<RenderMarkedParagraph>().toSet().single;

List<Rect> _rects(WidgetTester tester) => _render(tester).paintedRects;

double _width(List<Rect> rects) =>
    rects.fold<double>(0, (sum, r) => sum + r.width);

/// 这段原文在排好的段落里的字形框总宽（不含标注的外扩）。
double _glyphWidth(WidgetTester tester, int start, int end) {
  final paragraph = tester.allRenderObjects.whereType<RenderParagraph>().first;
  return paragraph
      .getBoxesForSelection(TextSelection(baseOffset: start, extentOffset: end))
      .fold<double>(0, (sum, b) => sum + b.right - b.left);
}

Future<void> _pump(
  WidgetTester tester,
  List<TextRange> marks, {
  Brightness brightness = Brightness.light,
}) => pumpDesign(
  tester,
  AppMarkedText(_source, marks: marks),
  brightness: brightness,
  width: 480,
);

double _linear(double c) =>
    c <= 0.03928 ? c / 12.92 : math.pow((c + 0.055) / 1.055, 2.4).toDouble();

double _luminance(Color c) =>
    0.2126 * _linear(c.r) + 0.7152 * _linear(c.g) + 0.0722 * _linear(c.b);

double _contrast(Color a, Color b) {
  final la = _luminance(a);
  final lb = _luminance(b);
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}

void main() {
  testWidgets('没有标注时和 MathText 排得一样，什么也不画', (tester) async {
    await _pump(tester, const []);
    expect(_rects(tester), isEmpty);
    expect(
      find.textContaining('按标价的八折出售', findRichText: true),
      findsOneWidget,
    );
  });

  testWidgets('一开始就在的标注直接画全：马克笔底盖住那几个字', (tester) async {
    final mark = _range('按标价的八折出售');
    await _pump(tester, [mark]);
    final rects = _rects(tester);
    expect(rects, isNotEmpty);
    final glyphs = _glyphWidth(tester, mark.start, mark.end);
    // 每个框左右各外扩半个 xs
    expect(_width(rects), closeTo(glyphs + rects.length * AppSpacing.xs, 0.5));
  });

  testWidgets('新出现的标注从左往右划过去（AppMotion.slow），划完就停', (tester) async {
    await _pump(tester, const []);
    final mark = _range('进价为 80 元');
    await _pump(tester, [mark]);
    expect(_rects(tester), isEmpty); // 刚出现：还没开始划
    await tester.pump(AppMotion.slow ~/ 2);
    final half = _width(_rects(tester));
    expect(half, greaterThan(0));
    await tester.pump(AppMotion.slow);
    final full = _width(_rects(tester));
    expect(full, greaterThan(half));
    expect(full, closeTo(_glyphWidth(tester, mark.start, mark.end) + AppSpacing.xs, 0.5));
    expect(tester.binding.hasScheduledFrame, isFalse); // 不白占帧
  });

  testWidgets('去掉的标注淡出（AppMotion.fast），淡完就不画了', (tester) async {
    final mark = _range('进价为 80 元');
    await _pump(tester, [mark]);
    await _pump(tester, const []);
    expect(_rects(tester), isNotEmpty); // 还在淡
    await tester.pump(AppMotion.fast + const Duration(milliseconds: 20));
    await tester.pump();
    expect(_rects(tester), isEmpty);
  });

  testWidgets('标注碰到公式：整个公式一起亮', (tester) async {
    final quote = _range(r'$20\%$');
    // 只标公式里的一个字：也要扩到整个公式
    await _pump(tester, [TextRange(start: quote.start + 1, end: quote.start + 2)]);
    final partial = _width(_rects(tester));
    await _pump(tester, [quote]);
    await tester.pump(AppMotion.slow * 2);
    expect(partial, closeTo(_width(_rects(tester)), 0.5));
  });

  testWidgets('减少动态效果：直接出现、直接消失', (tester) async {
    disableAnimationsFor(tester);
    await _pump(tester, const []);
    final mark = _range('进价为 80 元');
    await _pump(tester, [mark]);
    expect(
      _width(_rects(tester)),
      closeTo(_glyphWidth(tester, mark.start, mark.end) + AppSpacing.xs, 0.5),
    );
    await _pump(tester, const []);
    expect(_rects(tester), isEmpty);
  });

  testWidgets('标注变了只重画，不重排', (tester) async {
    await _pump(tester, const []);
    final paragraph = tester.allRenderObjects.whereType<RenderParagraph>().first;
    final size = paragraph.size;
    await _pump(tester, [_range('进价为 80 元')]);
    await tester.pump(AppMotion.slow);
    expect(identical(paragraph, tester.allRenderObjects.whereType<RenderParagraph>().first), isTrue);
    expect(paragraph.size, size);
  });

  for (final brightness in Brightness.values) {
    testWidgets('马克笔底上的字对比度 ≥ 4.5（${brightness.name}，纸面上）', (tester) async {
      late Color paper;
      late Color marker;
      late Color ink;
      await pumpDesign(
        tester,
        Builder(
          builder: (context) {
            paper = context.appColors.block;
            marker = context
                .tone(AppTone.hint)
                .marker
                .withValues(
                  alpha: AppBoardLine.highlightAlphaFor(brightness),
                );
            ink = context.colors.onSurface;
            return const SizedBox();
          },
        ),
        brightness: brightness,
      );
      final behind = Color.alphaBlend(marker, paper);
      expect(_contrast(ink, behind), greaterThanOrEqualTo(4.5));
    });
  }
}
