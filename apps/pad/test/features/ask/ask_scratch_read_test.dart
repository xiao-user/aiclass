import 'package:aiclass_pad/app/router/app_routes.dart';
import 'package:aiclass_pad/design_system/design_system.dart';
import 'package:aiclass_pad/shared/ink/ink_controller.dart';
import 'package:aiclass_pad/shared/ink/ink_models.dart';
import 'package:aiclass_pad/shared/ink/ink_reading.dart';
import 'package:aiclass_pad/shared/ink/scratchpad_layer.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/app_harness.dart';
import '../../support/fake_ink_reader.dart';

/// 答疑页里的草稿纸识别（docs/product/features/ask.md、tutor.md「草稿纸识别」）：
/// 对话开始后，识别出来的字放进底部输入框，学生看过再发。
void main() {
  testWidgets('对话里：「识别」把草稿放进底部输入框；点发送才发出去', (tester) async {
    final reader = FakeInkReader(text: '\$x^{2}=4\$\n\$x=\\pm 2\$');
    final h = AppHarness(tester);
    await h.start(overrides: [inkReaderProvider.overrideWithValue(reader)]);
    h.go(AppRoutes.ask);
    await h.settle(12);
    // 开头的提问框没有草稿纸，也就没有「识别」
    expect(find.byType(ScratchpadLayer), findsNothing);
    await tester.enterText(find.byType(EditableText), '怎么解这个方程？');
    await tester.testTextInput.receiveAction(TextInputAction.send);
    await h.settle(30);

    await tester.tap(find.byType(AppFab));
    await h.settle(10);
    tester
        .widget<ScratchpadLayer>(find.byType(ScratchpadLayer))
        .controller!
        .commitStroke('s1', const [
          InkPoint(10, 10, 0.5),
          InkPoint(90, 10, 0.5),
        ]);
    await tester.pump();
    await tester.tap(find.widgetWithText(AppButton, '识别'));
    await h.settle(10);

    expect(reader.requests, hasLength(1));
    expect(find.byType(AppFloatingPanel), findsNothing);
    final input = tester.widget<EditableText>(find.byType(EditableText).last);
    expect(input.controller.text, 'x²=4；x=±2');
    expect(find.text('已写进输入框，核对后再发送'), findsOneWidget);
    // 没有替学生发出去：还是只有一个学生问题
    expect(find.text('怎么解这个方程？'), findsOneWidget);
    expect(find.text('x²=4；x=±2'), findsOneWidget, reason: '只在输入框里');
    await h.finish();
  });

  testWidgets('读不出来：输入框不动', (tester) async {
    final reader = FakeInkReader(text: null);
    final h = AppHarness(tester);
    await h.start(overrides: [inkReaderProvider.overrideWithValue(reader)]);
    h.go(AppRoutes.ask);
    await h.settle(12);
    await tester.enterText(find.byType(EditableText), '怎么解这个方程？');
    await tester.testTextInput.receiveAction(TextInputAction.send);
    await h.settle(30);

    await tester.tap(find.byType(AppFab));
    await h.settle(10);
    final pad =
        tester.widget<ScratchpadLayer>(find.byType(ScratchpadLayer)).controller
            as InkController;
    pad.commitStroke('s1', const [
      InkPoint(10, 10, 0.5),
      InkPoint(90, 10, 0.5),
    ]);
    await tester.pump();
    await tester.tap(find.widgetWithText(AppButton, '识别'));
    await h.settle(10);

    expect(find.text('没认出来，字写大一点、清楚一点再试一次'), findsOneWidget);
    expect(find.byType(AppFloatingPanel), findsOneWidget);
    await h.finish();
  });
}
