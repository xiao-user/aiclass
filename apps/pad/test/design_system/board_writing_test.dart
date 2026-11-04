import 'package:aiclass_pad/design_system/design_system.dart';
import 'package:aiclass_pad/design_system/widgets/board_writing.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'design_harness.dart';

RenderBoardWriting writing(WidgetTester tester) =>
    tester.renderObject(find.byType(BoardWriting));

void main() {
  testWidgets('笔尖在最后一个字之后，换行后落在末行而非整段右侧', (tester) async {
    const text = '补角定义：若两角和为180°，则两角互为补角；余角定义：若两角和为90°，则两角互为余角';
    await pumpDesign(
      tester,
      const AppBoardLine(
        content: text,
        quiet: true,
        manuscript: true,
        showPen: true,
      ),
      width: 280,
    );
    await tester.pumpAndSettle();
    final paragraph = tester.renderObject<RenderParagraph>(
      find.descendant(
        of: find.byType(MathText),
        matching: find.byType(RichText),
      ),
    );
    final last = paragraph
        .getBoxesForSelection(
          const TextSelection(
            baseOffset: text.length - 1,
            extentOffset: text.length,
          ),
        )
        .last;
    final pen = writing(tester).cursorOffset;
    expect(pen.dx, closeTo(last.right, 0.1));
    expect(pen.dy, inInclusiveRange(last.top, last.bottom));
    expect(pen.dy, greaterThan(paragraph.size.height / 2));
    expect(pen.dx, lessThan(paragraph.size.width - 1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('逐字推进时笔跟随、完整排版不跳动，进度不变时不自行前进', (tester) async {
    Future<void> show(double progress) async {
      await pumpDesign(
        tester,
        AppBoardLine(
          content: '先看补角定义，再求角的度数，最后求余角。',
          quiet: true,
          manuscript: true,
          writingProgress: progress,
          showPen: true,
        ),
        width: 280,
      );
      await tester.pumpAndSettle();
    }

    await show(0.15);
    final first = writing(tester).cursorOffset;
    final size = writing(tester).size;
    await show(0.9);
    final later = writing(tester).cursorOffset;
    expect(later.dy, greaterThan(first.dy));
    expect(writing(tester).size, size);
    await tester.pump(const Duration(seconds: 3));
    expect(writing(tester).cursorOffset, later);
    await show(0.15);
    expect(writing(tester).cursorOffset, first, reason: '重看由播放位置决定');
    expect(tester.takeException(), isNull);
  });

  testWidgets('行内分式和缩放的独立公式都使用实际排版宽度', (tester) async {
    await pumpDesign(
      tester,
      const AppBoardLine(
        content: r'所以 $\frac{1}{2}+\frac{1}{3}=\frac{5}{6}$',
        manuscript: true,
        quiet: true,
        showPen: true,
      ),
      width: 210,
      textScaler: const TextScaler.linear(1.3),
    );
    await tester.pumpAndSettle();
    expect(writing(tester).cursorOffset.dx, lessThanOrEqualTo(210));
    expect(tester.takeException(), isNull);
    Future<Offset> formula(double progress) async {
      await pumpDesign(
        tester,
        AppBoardLine(
          content: r'80\times(1+20\%)=96',
          formula: true,
          manuscript: true,
          quiet: true,
          showPen: true,
          writingProgress: progress,
        ),
        width: 210,
        textScaler: const TextScaler.linear(1.3),
      );
      await tester.pumpAndSettle();
      return writing(tester).cursorOffset;
    }

    final half = await formula(0.5);
    final full = await formula(1);
    expect(half.dx, closeTo(full.dx / 2, 0.1));
    expect(full.dx, lessThanOrEqualTo(210 - AppSpacing.xl));
    expect(tester.takeException(), isNull);
  });

  testWidgets('减少动态效果时直接显示全部板书', (tester) async {
    disableAnimationsFor(tester);
    await pumpDesign(
      tester,
      const AppBoardLine(
        content: '补角定义',
        manuscript: true,
        writingProgress: 0.2,
      ),
    );
    expect(tester.widget<BoardWriting>(find.byType(BoardWriting)).progress, 1);
    expect(tester.takeException(), isNull);
  });
}
