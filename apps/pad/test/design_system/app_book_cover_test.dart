import 'package:aiclass_pad/design_system/design_system.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'design_harness.dart';

void main() {
  const size = Size(220, 220 / AppBookMetrics.aspectRatio);

  Future<void> pumpCover(WidgetTester tester, {String? note}) =>
      tester.pumpWidget(
        designApp(
          Center(
            child: SizedBox.fromSize(
              size: size,
              child: AppBookCover(
                title: '数学',
                subtitle: '3 道错题',
                note: note,
                color: AppBookColor.green,
              ),
            ),
          ),
        ),
      );

  testWidgets('封面纤维纹理一次提交，不是每条线一次绘制', (tester) async {
    await pumpCover(tester);
    final painter = tester
        .widget<CustomPaint>(
          find.descendant(
            of: find.byType(AppBookCover),
            matching: find.byType(CustomPaint),
          ),
        )
        .painter!;
    void draw(Canvas canvas) => painter.paint(canvas, size);
    expect(draw, paintsExactlyCountTimes(#drawRawPoints, 1));
    expect(draw, paintsExactlyCountTimes(#drawLine, 0));
  });

  testWidgets('小字只在有内容时显示，有没有它标题和题数的位置都一样', (tester) async {
    await pumpCover(tester);
    expect(find.text('2 道待复习'), findsNothing);
    final title = tester.getTopLeft(find.text('数学'));
    final subtitle = tester.getTopLeft(find.text('3 道错题'));

    await pumpCover(tester, note: '2 道待复习');
    expect(find.text('2 道待复习'), findsOneWidget);
    expect(tester.getTopLeft(find.text('数学')), title);
    expect(tester.getTopLeft(find.text('3 道错题')), subtitle);
    expect(
      tester.getTopLeft(find.text('2 道待复习')).dy,
      greaterThan(subtitle.dy),
      reason: '小字在题数下面',
    );
    expect(
      tester.getRect(find.text('2 道待复习')).bottom,
      lessThan(tester.getRect(find.byType(AppBookCover)).bottom),
      reason: '不会冲出封面',
    );
  });
}
