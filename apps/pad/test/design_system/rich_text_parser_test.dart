import 'package:aiclass_pad/design_system/widgets/rich_text_parser.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('parseRichText', () {
    test('文字、行内公式、加粗混排', () {
      final segments = parseRichText(r'设 $x$ 为**标价**');
      expect(segments, hasLength(4));
      expect((segments[0] as TextSegment).text, '设 ');
      expect((segments[1] as MathSegment).latex, 'x');
      expect((segments[2] as TextSegment).text, ' 为');
      expect((segments[3] as TextSegment).bold, isTrue);
    });

    test(r'$$...$$ 识别为独立公式', () {
      final segments = parseRichText(r'结果：$$x = 120$$');
      final math = segments.last as MathSegment;
      expect(math.display, isTrue);
      expect(math.latex, 'x = 120');
    });

    test(r'\$ 是普通的美元符号', () {
      final segments = parseRichText(r'价格 \$5');
      expect((segments.single as TextSegment).text, r'价格 $5');
    });

    test('流式输出中未闭合的公式显示为占位符，结束后按原文显示', () {
      expect(
        parseRichText(r'答案是 $0.8', streaming: true).last,
        isA<PendingMathSegment>(),
      );
      final done = parseRichText(r'答案是 $0.8');
      expect((done.single as TextSegment).text, r'答案是 $0.8');
    });
  });
}
