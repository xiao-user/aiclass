import 'package:aiclass_pad/design_system/design_system.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_math_fork/flutter_math.dart';
import 'package:flutter_test/flutter_test.dart';

import 'design_harness.dart';

/// 子树里所有渲染框的最右边（相对于 [root]）。比容器宽，就是内容冲出去了。
double _rightmost(RenderBox root) {
  var right = 0.0;
  void visit(RenderObject o) {
    if (o is RenderBox && o.hasSize) {
      final edge = o.localToGlobal(Offset(o.size.width, 0), ancestor: root).dx;
      if (edge > right) right = edge;
    }
    o.visitChildren(visit);
  }

  visit(root);
  return right;
}

void main() {
  group('公式源码的预处理', () {
    test(r'圆弧 \overparen 换成公式组件认识的 \widehat', () {
      expect(
        MathText.compatible(r'\overparen{AC}=\overparen{C B}'),
        r'\widehat{AC}=\widehat{C B}',
      );
      // 只换命令本身，别的照旧；不认识的命令名里碰巧带这几个字也不动
      expect(
        MathText.compatible(r'\angle A=\frac{1}{2}'),
        r'\angle A=\frac{1}{2}',
      );
      expect(MathText.compatible(r'\overparenx'), r'\overparenx');
      expect(
        Math.tex(MathText.compatible(r'\overparen{AB}')).parseError,
        isNull,
      );
      expect(Math.tex(r'\overparen{AB}').parseError, isNotNull); // 不换就解析失败
    });

    test(r'最外层的逗号、分号后面可以断行，括号、\left…\right、花括号里面不行', () {
      expect(
        MathText.withBreakPoints(r'A(-2, y_{1}), B(0, y_{2}); C'),
        r'A(-2, y_{1}),\allowbreak  B(0, y_{2});\allowbreak  C',
      );
      expect(
        MathText.withBreakPoints(r'\left(a, b\right), c'),
        r'\left(a, b\right),\allowbreak  c',
      );
      expect(
        MathText.withBreakPoints(r'\{1, 2\}, 3'),
        r'\{1, 2\},\allowbreak  3',
      );
      expect(MathText.withBreakPoints('x^{a,b}'), 'x^{a,b}');
      expect(
        MathText.withBreakPoints(r'a，b、c'),
        r'a，\allowbreak b、\allowbreak c',
      );
    });
  });

  group('排版', () {
    Future<RenderBox> pump(
      WidgetTester tester,
      String source, {
      double width = 300,
      double scale = 1,
    }) async {
      final key = GlobalKey();
      await tester.pumpWidget(
        designApp(
          Align(
            alignment: Alignment.topLeft,
            child: SizedBox(key: key, width: width, child: MathText(source)),
          ),
          textScaler: TextScaler.linear(scale),
        ),
      );
      return key.currentContext!.findRenderObject()! as RenderBox;
    }

    testWidgets('比一行长的公式在逗号、等号处换行，不冲出容器', (tester) async {
      final box = await pump(
        tester,
        r'已知 $A\left(-2, y_{1}\right), B\left(0, y_{2}\right), C\left(3, y_{3}\right), D\left(5, y_{4}\right)$ 四点，求解',
      );
      expect(tester.takeException(), isNull);
      expect(_rightmost(box), lessThanOrEqualTo(300.5));
      expect(box.size.height, greaterThan(40)); // 换成了几行
    });

    testWidgets('一整块放不下的公式整体缩小，而不是溢出', (tester) async {
      final box = await pump(
        tester,
        r'$\frac{x_{1}+x_{2}+x_{3}+x_{4}+x_{5}+x_{6}+x_{7}+x_{8}}{y_{1}y_{2}y_{3}y_{4}y_{5}y_{6}y_{7}y_{8}}$',
        width: 120,
      );
      expect(tester.takeException(), isNull);
      expect(_rightmost(box), lessThanOrEqualTo(120.5));
    });

    testWidgets(r'圆弧 \overparen 显示成公式，不是一长串源码', (tester) async {
      final box = await pump(tester, r'则 $\overparen{AC}=\overparen{CB}$ 成立');
      expect(tester.takeException(), isNull);
      expect(_rightmost(box), lessThanOrEqualTo(300.5));
      expect(find.textContaining('overparen'), findsNothing);
    });

    testWidgets('字号放大 130%：公式只放大一次，和旁边的文字一样大', (tester) async {
      // Flutter 会按系统字号放大嵌在文字里的组件；公式组件如果再放大一次，会比文字大 1.3 倍
      Future<double> lineHeight(double scale) async {
        // 分式比一行文字高，整段的高度由公式决定
        await pump(tester, r'$\frac{3}{4}+x$', width: 400, scale: scale);
        return tester.getSize(find.byType(RichText).first).height;
      }

      final normal = await lineHeight(1);
      final large = await lineHeight(1.3);
      expect(large / normal, closeTo(1.3, 0.05));
    });

    testWidgets('公式写错了：退回显示源码，不白屏', (tester) async {
      await pump(tester, r'算 $\notacommand{x}$ 看看');
      expect(tester.takeException(), isNull);
      expect(find.textContaining('notacommand'), findsOneWidget);
    });
  });
}
