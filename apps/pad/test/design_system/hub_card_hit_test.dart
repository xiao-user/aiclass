import 'package:aiclass_pad/design_system/design_system.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'design_harness.dart';

void main() {
  testWidgets('外层组合卡留白进入默认页面，内部独立入口只触发一次', (tester) async {
    var outer = 0;
    var inner = 0;
    await tester.pumpWidget(
      designApp(
        Center(
          child: SizedBox(
            width: 360,
            height: 320,
            child: AppDarkScope(
              child: HubSummaryPanel(
                onTap: () => outer++,
                builder: (context, _) => Column(
                  children: [
                    HubSummaryRow(title: '独立筛选', onTap: () => inner++),
                    const Spacer(),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tapAt(
      tester.getBottomRight(find.byType(HubSummaryPanel)) -
          const Offset(24, 24),
    );
    await tester.pumpAndSettle();
    expect(outer, 1);
    expect(inner, 0);
    await tester.tap(find.text('独立筛选'));
    await tester.pumpAndSettle();
    expect(outer, 1);
    expect(inner, 1);
  });
}
