import 'package:aiclass_pad/shared/domain/math_plain.dart';
import 'package:flutter_test/flutter_test.dart';

/// 草稿纸识别：网关转写的 LaTeX → 学生键盘上能打的写法（docs/product/features/tutor.md「草稿纸识别」）。
void main() {
  void check(Map<String, String> cases) {
    for (final entry in cases.entries) {
      expect(
        mathToPlain(entry.key),
        entry.value,
        reason: 'mathToPlain(${entry.key})',
      );
    }
  }

  group('定界符', () {
    test('行内、独立、括号式的公式记号都去掉', () {
      check({
        r'$-5$': '-5',
        r'$$x=2$$': 'x=2',
        r'\(a+b\)': 'a+b',
        r'\[a+b\]': 'a+b',
      });
    });

    test('汉字和公式混排：汉字原样，公式化简', () {
      check({r'解：$x=2$': '解：x=2', r'答：$\frac{1}{2}$米': '答：1/2米'});
    });
  });

  group('分式', () {
    test('分子分母是一个整体就直接用斜杠', () {
      check({
        r'$\frac{1}{2}$': '1/2',
        r'$\dfrac{3}{4}$': '3/4',
        r'$\tfrac{x}{y}$': 'x/y',
        r'$\frac{-3}{4}$': '-3/4',
        r'$\frac{\pi}{2}$': 'π/2',
      });
    });

    test('不是整体的加括号', () {
      check({
        r'$\frac{a+b}{2}$': '(a+b)/2',
        r'$\frac{1}{x+1}$': '1/(x+1)',
        r'$\frac{12}{ab}$': '12/(ab)',
      });
    });

    test('嵌套的分式由里向外', () {
      check({
        r'$\frac{\frac{1}{2}}{3}$': '(1/2)/3',
        r'$\frac{1}{\frac{1}{2}}$': '1/(1/2)',
      });
    });
  });

  group('根号', () {
    test('数或字母直接跟在根号后面，别的加括号', () {
      check({
        r'$\sqrt{2}$': '√2',
        r'$2\sqrt{3}$': '2√3',
        r'$\sqrt{x}$': '√x',
        r'$\sqrt{x+1}$': '√(x+1)',
        r'$\sqrt{12}$': '√12',
        r'$\sqrt 5$': '√5',
      });
    });

    test('n 次根号写成分数指数', () {
      check({r'$\sqrt[3]{8}$': '8^(1/3)', r'$\sqrt[3]{x+1}$': '(x+1)^(1/3)'});
    });

    test('根号和分式可以互相套', () {
      check({
        r'$\frac{\sqrt{2}}{2}$': '√2/2',
        r'$\sqrt{\frac{1}{4}}$': '√(1/4)',
        r'$\frac{1}{\sqrt{2}}$': '1/√2',
      });
    });
  });

  group('乘方', () {
    test('平方立方用上标，别的用 ^', () {
      check({
        r'$x^{2}+y^2$': 'x²+y²',
        r'$(-3)^2$': '(-3)²',
        r'$a^{3}$': 'a³',
        r'$2^{10}$': '2^10',
        r'$10^{-2}$': '10^-2',
        r'$a^{n+1}$': 'a^(n+1)',
        r'$x^{\frac{1}{2}}$': 'x^(1/2)',
      });
    });

    test('不带花括号的指数只取一个字符', () {
      expect(mathToPlain(r'$x^2y$'), 'x²y');
    });

    test('度数符号不带指数记号', () {
      check({
        r'$30^\circ$': '30°',
        r'$30^{\circ}$': '30°',
        r'$\angle A = 90^\circ$': '∠A = 90°',
      });
    });
  });

  group('符号', () {
    test('运算和关系符号', () {
      check({
        r'$3\times4\div2$': '3×4÷2',
        r'$2\cdot3$': '2×3',
        r'$a\leq b$': 'a≤b',
        r'$a \geq b$': 'a≥b',
        r'$a\le b$': 'a≤b',
        r'$a\neq b$': 'a≠b',
        r'$a\ne b$': 'a≠b',
        r'$\pm 3$': '±3',
        r'$\pi r^2$': 'πr²',
        r'$50\%$': '50%',
      });
    });

    test('短命令不会吃掉长命令的开头', () {
      // \le 不能把 \left、\leftarrow 吃成「≤ft」；\ne 不能把 \newline 吃成「≠wline」
      expect(mathToPlain(r'\left( x+1 \right)'), '( x+1 )');
      expect(mathToPlain(r'a\newline b'), r'a\newline b');
      expect(mathToPlain(r'a\leftarrow b'), r'a\leftarrow b');
    });

    test(r'\text 只留里面的字', () {
      check({r'$5\text{cm}$': '5cm', r'$3\mathrm{kg}$': '3kg'});
    });

    test('空白命令和换行', () {
      check({r'a=1\\b=2': 'a=1 b=2', r'x\,y': 'x y', r'x\quad y': 'x y'});
    });
  });

  group('原样保留', () {
    test('不认识的命令不丢字', () {
      expect(mathToPlain(r'$\alpha+1$'), r'\alpha+1');
    });

    test('已经是键盘写法的不变', () {
      for (final plain in ['1/2', 'x²+1', '-5', '√2', '(a+b)/2', '30°']) {
        expect(mathToPlain(plain), plain);
      }
    });

    test('空的和只有记号的', () {
      expect(mathToPlain(''), '');
      expect(mathToPlain(r'  $ $ '), '');
    });
  });
}
