import 'package:aiclass_pad/features/tutor/domain/explain_speech.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('公式怎么念（latexToSpeech）', () {
    final cases = {
      r'80\times0.8=64': '80乘0.8等于64',
      r'80\times(1+20\%)=96': '80乘1加百分之20等于96',
      r'x=96\div0.8=120': 'x等于96除以0.8等于120',
      r'\frac{3}{4}': '4分之3',
      r'\dfrac{1}{x+1}': 'x加1分之1',
      r'\sqrt{2}': '根号2',
      r'\sqrt[3]{8}': '3次根号8',
      r'y = x^2 - 4x + 3': 'y等于x的平方减4x加3',
      r'a^3': 'a的立方',
      r'2^{n}': '2的n次方',
      r'\angle C = 90^\circ': '角C等于90度',
      r"137^{\circ}39'": '137度39分',
      r'\triangle ABC': '三角形ABC',
      r'-5': '负5',
      r'3-(-2)': '3减负2',
      r'|-5|=5': '负5的绝对值等于5',
      r'x_1+x_2': 'x1加x2',
      r'a \neq b': 'a不等于b',
      r'x \geq 2': 'x大于等于2',
      r'\pi r^2': '派r的平方',
      r'\text{元}': '元',
      r'\left(x\right)': 'x',
      r'\unknown x': 'x',
    };
    for (final MapEntry(key: latex, value: spoken) in cases.entries) {
      test(latex, () => expect(latexToSpeech(latex), spoken));
    }
  });

  group('一拍的话念出来的样子（SpokenText）', () {
    test('公式外照念，公式换成读法，加粗去掉', () {
      final spoken = SpokenText.of(r'先算 $80\times0.8$，**这是售价**。');
      expect(spoken.text, '先算 80乘0.8，这是售价。');
    });

    test('念到的字对回字幕的第几个字（按码点）', () {
      const say = r'先算 $80\times0.8$，就是售价。';
      final spoken = SpokenText.of(say);
      final runes = say.runes.length;
      // 公式前的字一一对应
      expect(spoken.sourceAt(0), 0);
      expect(spoken.sourceAt(2), 2);
      // 公式念的字都落在公式的源码里（含两边的 $）
      final formulaStart = say.indexOf(r'$');
      final formulaEnd = say.lastIndexOf(r'$') + 1;
      final inside = spoken.text.indexOf('乘');
      expect(
        spoken.sourceAt(inside),
        inInclusiveRange(formulaStart, formulaEnd - 1),
      );
      // 公式后面接着对
      expect(spoken.sourceAt(spoken.text.indexOf('就')), say.indexOf('就'));
      // 念完了就是整句的字数
      expect(spoken.sourceAt(spoken.text.length), runes);
    });

    test('从第几个字开始念：找到念的文字里的位置', () {
      const say = '进价是八十元，按八折卖。';
      final spoken = SpokenText.of(say);
      expect(spoken.indexOf(0), 0);
      expect(spoken.indexOf(7), 7);
      expect(spoken.indexOf(99), spoken.text.length);
    });

    test('码点：一个字占两个 UTF-16 单元也对得上', () {
      const say = '𠀋是一个字，然后';
      final spoken = SpokenText.of(say);
      expect(spoken.sourceAt(2), 1); // 第一个字占了 0、1 两个单元
      expect(spoken.sourceAt(spoken.text.length), say.runes.length);
    });

    test('没关上的公式一直到句末，不丢最后一个字', () {
      final spoken = SpokenText.of(r'结果是 $x=3');
      expect(spoken.text, '结果是 x等于3');
    });

    test('公式外的数学符号也念出来', () {
      expect(SpokenText.of('80×0.8≈64').text, '80乘0.8约等于64');
    });
  });

  group('字幕讲到哪（explainSpokenSplit）', () {
    const say = r'先算 $80\times0.8$，就是售价。';

    test('按码点切；开头是 0，过了句末是整句', () {
      expect(explainSpokenSplit(say, 0), 0);
      expect(explainSpokenSplit(say, 2), 2);
      expect(explainSpokenSplit(say, 999), say.length);
    });

    test('讲到公式的开头还不算，过了开头整个公式都算讲到', () {
      final start = say.indexOf(r'$');
      final end = say.lastIndexOf(r'$') + 1;
      expect(explainSpokenSplit(say, start), start);
      expect(explainSpokenSplit(say, start + 1), end);
      expect(explainSpokenSplit(say, end - 1), end);
    });

    test('码点换成 UTF-16 下标', () {
      expect(explainSpokenSplit('𠀋𠀋字', 1), 2);
    });
  });

  group('暂停后从哪接着念（explainResumeFrom）', () {
    test('最近的逗号、句号之后', () {
      const say = '进价是八十元，按八折卖，还能获利。';
      expect(explainResumeFrom(say, 9), say.indexOf('按'));
      expect(explainResumeFrom(say, 12), say.indexOf('还'));
    });

    test('前面没有标点：从头念', () {
      expect(explainResumeFrom('先设标价是x元', 5), 0);
    });

    test('公式里的逗号不算', () {
      const say = r'坐标是 $A(1,2)$ 这个点';
      expect(explainResumeFrom(say, say.length - 1), 0);
    });
  });

  group('进来开不开语音（explainVoiceOnEntry）', () {
    bool entry({
      bool parent = true,
      bool remembered = true,
      bool quiet = false,
      bool reader = false,
    }) => explainVoiceOnEntry(
      parentAllows: parent,
      remembered: remembered,
      quietHours: quiet,
      screenReader: reader,
    );

    test('默认开', () => expect(entry(), isTrue));
    test('家长关了声音：不开', () => expect(entry(parent: false), isFalse));
    test('学生上次静音了：不开', () => expect(entry(remembered: false), isFalse));
    test('安静时段：不开', () => expect(entry(quiet: true), isFalse));
    test('读屏开着：不开', () => expect(entry(reader: true), isFalse));
  });

  test('公式的位置：含两边的 \$，转义的不算，没关上的到句末', () {
    expect(formulaRanges(r'a $x$ b $$y$$'.runes.toList()), [(2, 5), (8, 13)]);
    expect(formulaRanges(r'价 \$5'.runes.toList()), isEmpty);
    expect(formulaRanges(r'x $y'.runes.toList()), [(2, 4)]);
  });
}
