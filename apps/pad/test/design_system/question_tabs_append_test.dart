import 'package:aiclass_pad/design_system/design_system.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'design_harness.dart';

void main() {
  for (final reduced in [false, true]) {
    testWidgets('追加不移动滚动位置，首次与切换仍揭示选中题 reduced=$reduced', (tester) async {
      if (reduced) disableAnimationsFor(tester);
      var count = 30;
      var selected = 20;
      late StateSetter update;
      await tester.pumpWidget(
        designApp(
          Align(
            alignment: Alignment.topLeft,
            child: SizedBox(
              width: 320,
              child: StatefulBuilder(
                builder: (context, setState) {
                  update = setState;
                  return AppQuestionTabs(
                    tabs: [
                      for (var i = 0; i < count; i++)
                        QuestionTab(
                          label: '${i + 1}',
                          selectedLabel: '第 ${i + 1} 题',
                          semanticsLabel: '第 ${i + 1} 题',
                        ),
                    ],
                    selected: selected,
                    onSelected: (_) {},
                  );
                },
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        tester.getCenter(find.text('第 21 题')).dx,
        inInclusiveRange(0, 320),
      );
      final scroll = tester.state<ScrollableState>(
        find.descendant(
          of: find.byType(AppQuestionTabs),
          matching: find.byType(Scrollable),
        ),
      );
      await tester.drag(find.byType(AppQuestionTabs), const Offset(-2000, 0));
      await tester.pumpAndSettle();
      final position = scroll.position.pixels;
      expect(position, greaterThan(0));
      update(() => count++);
      await tester.pumpAndSettle();
      expect(scroll.position.pixels, position);
      update(() => selected = 0);
      await tester.pumpAndSettle();
      expect(tester.getCenter(find.text('第 1 题')).dx, inInclusiveRange(0, 320));
      expect(tester.takeException(), isNull);
    });
  }
}
