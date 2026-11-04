// 悬浮面板（草稿纸弹层）：半透明的纸色底、超椭圆圆角、细边框画在内容上面、不带遮罩。
import 'package:aiclass_pad/design_system/design_system.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'design_harness.dart';

void main() {
  const panel = SizedBox(
    width: 300,
    height: 200,
    child: AppFloatingPanel(
      child: ColoredBox(color: Color(0xFFFF0000), child: SizedBox.expand()),
    ),
  );

  for (final brightness in Brightness.values) {
    testWidgets('底是 scratchPaper：半透明，超椭圆圆角，带轻阴影（${brightness.name}）', (
      tester,
    ) async {
      await pumpDesign(tester, panel, brightness: brightness);
      final colors = brightness == Brightness.light
          ? AppColors.light
          : AppColors.dark;
      final shape = shapeOf(tester, find.byType(AppFloatingPanel));
      expect(shape.color, colors.scratchPaper);
      expect(shape.color!.a, lessThan(1));
      expect(shape.shape, isA<RoundedSuperellipseBorder>());
      expect(shape.shadows, isNotEmpty);
      expect(
        tester.getSize(find.byType(AppFloatingPanel)),
        const Size(300, 200),
      );
    });
  }

  testWidgets('内容按圆角裁切（满铺的内容盖不住圆角）；不描边，靠底色和阴影与背景分开', (tester) async {
    await pumpDesign(tester, panel);
    expect(
      find.descendant(
        of: find.byType(AppFloatingPanel),
        matching: find.byType(ClipRSuperellipse),
      ),
      findsWidgets,
    );
    // 底和前景都没有描边
    final base = shapeOf(tester, find.byType(AppFloatingPanel));
    expect((base.shape as RoundedSuperellipseBorder).side, BorderSide.none);
    expect(
      find.descendant(
        of: find.byType(AppFloatingPanel),
        matching: find.byWidgetPredicate(
          (w) =>
              w is DecoratedBox &&
              w.position == DecorationPosition.foreground &&
              w.decoration is ShapeDecoration,
        ),
      ),
      findsNothing,
      reason: '悬浮面板不画描边（03 第 2.7 节）',
    );
  });

  testWidgets('不带遮罩：不压暗、不模糊下面的内容，也不拦住面板外的点击', (tester) async {
    var taps = 0;
    await tester.pumpWidget(
      designApp(
        Stack(
          children: [
            Positioned(
              left: 0,
              top: 0,
              width: 40,
              height: 40,
              child: GestureDetector(
                key: const Key('under'),
                behavior: HitTestBehavior.opaque,
                onTap: () => taps++,
              ),
            ),
            const Positioned(
              left: 100,
              top: 100,
              width: 300,
              height: 200,
              child: AppFloatingPanel(child: SizedBox.expand()),
            ),
          ],
        ),
      ),
    );
    expect(find.byType(BackdropFilter), findsNothing);
    expect(
      find.descendant(
        of: find.byType(AppFloatingPanel),
        matching: find.byType(ModalBarrier),
      ),
      findsNothing,
    );
    await tester.tap(find.byKey(const Key('under')));
    expect(taps, 1);
  });
}
