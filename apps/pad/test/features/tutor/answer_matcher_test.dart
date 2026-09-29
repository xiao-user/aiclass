import 'package:aiclass_pad/features/tutor/data/mock/answer_matcher.dart';
import 'package:aiclass_pad/features/tutor/domain/tutor_protocol.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('parseStudentNumber', () {
    test('整数、小数、负数、分数', () {
      expect(parseStudentNumber('120'), 120);
      expect(parseStudentNumber('4.8'), 4.8);
      expect(parseStudentNumber('-1'), -1);
      expect(parseStudentNumber('24/5'), 4.8);
    });

    test('全角字符、数学负号、带单位', () {
      expect(parseStudentNumber('１２０元'), 120);
      expect(parseStudentNumber('−1'), -1);
      expect(parseStudentNumber(' 96 元 '), 96);
    });

    test('无法解析时返回 null', () {
      expect(parseStudentNumber('不知道'), isNull);
      expect(parseStudentNumber('3/0'), isNull);
      expect(parseStudentNumber(''), isNull);
    });
  });

  test('数字答案按容差判断，文字输入也能判断', () {
    const spec = NumberAnswer(4.615, tolerance: 0.01);
    expect(spec.matches(const StudentInput.number(value: '4.62')), isTrue);
    expect(spec.matches(const StudentInput.text(text: '60/13')), isTrue);
    expect(spec.matches(const StudentInput.number(value: '4.7')), isFalse);
    expect(spec.canEvaluate(const StudentInput.text(text: '不会')), isFalse);
  });

  test('选择题忽略大小写', () {
    final spec = AnswerSpec.fromJson({'choice': 'b'});
    expect(spec.matches(const StudentInput.choice(key: 'B')), isTrue);
    expect(spec.matches(const StudentInput.choice(key: 'a')), isFalse);
  });
}
