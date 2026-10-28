import 'package:aiclass_pad/design_system/design_system.dart';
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
  Future<void> render(
    WidgetTester tester, {
    Set<String> targets = const {'3'},
    bool visible = true,
    PerfTier? tier,
  }) {
    Widget layer = SizedBox(
      width: 200,
      height: 60,
      child: GraphFlowLayer(curves: curves, targets: targets),
    );
    if (tier != null) {
      final monitor = FrameBudgetMonitor(initial: tier, locked: true);
      final clock = AmbientClock(monitor: monitor);
      addTearDown(() {
        clock.dispose();
        monitor.dispose();
      });
      layer = PerfScope(monitor: monitor, clock: clock, child: layer);
    }
    return tester.pumpWidget(
      designApp(TickerMode(enabled: visible, child: layer)),
    );
  }

  testWidgets('光带只在有前置路径的选中态演，演完圈数就停；隐藏/取消/减少动态效果停止', (tester) async {
    await render(tester);
    await tester.pump(const Duration(seconds: 1));
    expect(tester.binding.hasScheduledFrame, isTrue, reason: '第一圈演着');
    await tester.pump(const Duration(seconds: 10));
    expect(tester.binding.hasScheduledFrame, isFalse, reason: '2 圈演完不再排帧');
    // 隐藏又显示：一次性的，不重播
    await render(tester, visible: false);
    await tester.pump();
    await render(tester);
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.binding.hasScheduledFrame, isFalse);
    // 换了选中的点，路径变了，重新演一次
    await render(tester, targets: const {'2'});
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.binding.hasScheduledFrame, isTrue);
    // 没有前置路径的点没有光带
    await render(tester, targets: const {'1'});
    await tester.pump();
    expect(tester.binding.hasScheduledFrame, isFalse);
    // 演到一半被隐藏：停下
    await render(tester);
    await tester.pump(const Duration(milliseconds: 300));
    await render(tester, visible: false);
    await tester.pump();
    expect(tester.binding.hasScheduledFrame, isFalse);
    await render(tester, targets: const {'2'});
    disableAnimationsFor(tester);
    await tester.pumpAndSettle();
    expect(tester.binding.hasScheduledFrame, isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets('圈数随档位：balanced 比 full 少一圈，lite 不演', (tester) async {
    Future<int> framesUntilStill(PerfTier tier) async {
      await render(tester, tier: tier, targets: const {'0'});
      await render(tester, tier: tier);
      var elapsed = 0;
      while (tester.binding.hasScheduledFrame || elapsed == 0) {
        await tester.pump(const Duration(milliseconds: 100));
        elapsed += 100;
        if (elapsed > 20000) fail('${tier.name}: 光带一直在演');
      }
      return elapsed;
    }

    final full = await framesUntilStill(PerfTier.full);
    final balanced = await framesUntilStill(PerfTier.balanced);
    final lite = await framesUntilStill(PerfTier.lite);
    expect(balanced, lessThan(full));
    expect(full - balanced, inInclusiveRange(1000, 2500), reason: '少一圈约 1.6 秒');
    expect(lite, 100, reason: 'lite 不演：第一次 pump 之后就没有排帧');
  });
}
