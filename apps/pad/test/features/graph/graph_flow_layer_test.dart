import 'package:aiclass_pad/features/graph/presentation/widgets/graph_flow_layer.dart';
import 'package:aiclass_pad/features/learning/learning.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../design_system/design_harness.dart';

void main() {
  const curves = [
    GraphFlowCurve(
      '1',
      '2',
      EdgeCurve(Offset(0, 20), Offset(30, 20), Offset(60, 20), Offset(90, 20)),
    ),
    GraphFlowCurve(
      '2',
      '3',
      EdgeCurve(
        Offset(100, 20),
        Offset(130, 20),
        Offset(160, 20),
        Offset(190, 20),
      ),
    ),
  ];
  testWidgets('流光仅在有前置路径的选中态循环，隐藏/取消/减少动态效果停止', (tester) async {
    Future<void> render({
      Set<String> targets = const {'3'},
      bool visible = true,
    }) => tester.pumpWidget(
      designApp(
        TickerMode(
          enabled: visible,
          child: SizedBox(
            width: 200,
            height: 60,
            child: GraphFlowLayer(curves: curves, targets: targets),
          ),
        ),
      ),
    );
    await render();
    await tester.pump(const Duration(seconds: 3));
    expect(tester.binding.hasScheduledFrame, isTrue);
    await render(visible: false);
    await tester.pump();
    expect(tester.binding.hasScheduledFrame, isFalse);
    await render();
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.binding.hasScheduledFrame, isTrue);
    await render(targets: const {'1'});
    await tester.pump();
    expect(tester.binding.hasScheduledFrame, isFalse);
    await render();
    disableAnimationsFor(tester);
    await tester.pumpAndSettle();
    expect(tester.binding.hasScheduledFrame, isFalse);
    expect(tester.takeException(), isNull);
  });
}
