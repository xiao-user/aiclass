import 'package:aiclass_pad/design_system/design_system.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'design_harness.dart';

void main() {
  testWidgets('各色未选中书本都有中性灰短阴影，不被页块遮住', (tester) async {
    const size = Size(220, 220 / AppBookMetrics.aspectRatio);
    for (final color in AppBookColor.values) {
      await tester.pumpWidget(
        designApp(
          Center(
            child: AppBookObject(
              width: size.width,
              height: size.height,
              color: color,
              distance: 1,
              child: const SizedBox.expand(),
            ),
          ),
        ),
      );
      final painter = tester
          .widget<CustomPaint>(
            find.descendant(
              of: find.byType(AppBookObject),
              matching: find.byType(CustomPaint),
            ),
          )
          .painter!;
      void draw(Canvas canvas) => painter.paint(canvas, size);
      expect(
        draw,
        paints..path(
          color: AppBookMetrics.shadow.withValues(
            alpha: AppBookMetrics.restingShadowAlpha,
          ),
          hasMaskFilter: true,
          includes: [Offset(110, size.height + 3)],
        ),
      );
      expect(draw, paintsExactlyCountTimes(#drawShadow, 0));
    }
  });

  testWidgets('中央只画一层右下短阴影，不画侧面也不叠加环境影', (tester) async {
    const size = Size(220, 220 / AppBookMetrics.aspectRatio);
    await tester.pumpWidget(
      designApp(
        const Center(
          child: AppBookObject(
            width: 220,
            height: 220 / AppBookMetrics.aspectRatio,
            color: AppBookColor.blue,
            distance: 0,
            child: SizedBox.expand(),
          ),
        ),
      ),
    );
    final paint = tester
        .widget<CustomPaint>(
          find.descendant(
            of: find.byType(AppBookObject),
            matching: find.byType(CustomPaint),
          ),
        )
        .painter!;
    void draw(Canvas canvas) => paint.paint(canvas, size);
    expect(draw, paintsExactlyCountTimes(#drawPath, 1));
    expect(draw, paintsExactlyCountTimes(#drawShadow, 0));
    expect(
      draw,
      paints..path(
        hasMaskFilter: true,
        color: AppBookMetrics.selectedShadow.withValues(
          alpha: AppBookMetrics.liftedShadowAlpha,
        ),
        includes: [Offset(110, size.height + 24)],
        excludes: [const Offset(1, 150), Offset(110, size.height + 30)],
      ),
    );
  });
}
