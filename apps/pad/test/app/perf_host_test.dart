import 'dart:ui' as ui;

import 'package:aiclass_pad/app/perf_host.dart';
import 'package:aiclass_pad/design_system/design_system.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// `PerfHost`：把帧耗时监视和环境时钟交给整棵树。规则见 docs/tech/performance.md 第 3 节。
void main() {
  ui.FrameTiming timing(int build, int raster) => ui.FrameTiming(
    vsyncStart: 0,
    buildStart: 0,
    buildFinish: build * 1000,
    rasterStart: build * 1000,
    rasterFinish: (build + raster) * 1000,
    rasterFinishWallTime: (build + raster) * 1000,
  );

  /// 引擎一次报来的一批帧耗时（和真机上 `SchedulerBinding` 收到的是同一条路）。
  void report(WidgetTester tester, int frames, {required int raster}) {
    tester.binding.platformDispatcher.onReportTimings!([
      for (var i = 0; i < frames; i++) timing(4, raster),
    ]);
  }

  Widget probe(List<PerfTier> seen, [List<AmbientClock?>? clocks]) => Builder(
    builder: (context) {
      seen.add(context.perfTier);
      clocks?.add(PerfScope.clockOf(context));
      return const SizedBox();
    },
  );

  testWidgets('默认从 full 起，整棵树拿得到档位和共用的环境时钟', (tester) async {
    final seen = <PerfTier>[];
    final clocks = <AmbientClock?>[];
    await tester.pumpWidget(PerfHost(child: probe(seen, clocks)));
    expect(seen, [PerfTier.full]);
    expect(clocks.single, isNotNull);
    expect(clocks.single!.tier, PerfTier.full);
  });

  testWidgets('指定了档位就固定，帧耗时再差也不变', (tester) async {
    final seen = <PerfTier>[];
    await tester.pumpWidget(
      PerfHost(tier: PerfTier.balanced, observe: true, child: probe(seen)),
    );
    expect(seen.last, PerfTier.balanced);
    report(tester, 400, raster: 40);
    await tester.pump();
    expect(seen.last, PerfTier.balanced);
  });

  testWidgets('听帧耗时：前 120 帧不算，之后太卡就降一档，读档位的界面跟着重建', (tester) async {
    final seen = <PerfTier>[];
    await tester.pumpWidget(PerfHost(observe: true, child: probe(seen)));
    expect(seen, [PerfTier.full]);
    report(tester, AppPerf.warmupFrames, raster: 40);
    await tester.pump();
    expect(seen, [PerfTier.full], reason: '预热期的帧不计');
    report(tester, AppPerf.windowFrames, raster: 40);
    await tester.pump();
    expect(seen.last, PerfTier.balanced);
    report(tester, AppPerf.windowFrames, raster: 40);
    await tester.pump();
    expect(seen.last, PerfTier.lite);
  });

  testWidgets('不听帧耗时（debug 包、测试）：档位一直是 full', (tester) async {
    final seen = <PerfTier>[];
    await tester.pumpWidget(PerfHost(child: probe(seen)));
    // 没有人注册，引擎的回调也没有被占用
    final callback = tester.binding.platformDispatcher.onReportTimings;
    if (callback != null) {
      callback([for (var i = 0; i < 400; i++) timing(4, 40)]);
    }
    await tester.pump();
    expect(seen.last, PerfTier.full);
  });

  testWidgets('销毁时撤掉监听，也不留定时器；没有监听过的销毁不报错', (tester) async {
    await tester.pumpWidget(const PerfHost(observe: true, child: SizedBox()));
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(const PerfHost(child: SizedBox()));
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(
      const PerfHost(tier: PerfTier.lite, observe: true, child: SizedBox()),
    );
    await tester.pumpWidget(const SizedBox());
    expect(tester.takeException(), isNull);
  });
}
