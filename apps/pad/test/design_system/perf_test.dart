// 性能基础件：帧耗时监视（升降档与防抖）、环境动画时钟（帧率、停止、相位）、PerfScope。
// 规则见 docs/tech/performance.md。
import 'dart:ui' as ui;

import 'package:aiclass_pad/design_system/design_system.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

const _ok = Duration(milliseconds: 8);
const _slow = Duration(milliseconds: 30);

/// 先喂 [AppPerf.warmupFrames] 个不计的帧。
void _warmUp(FrameBudgetMonitor monitor) {
  for (var i = 0; i < AppPerf.warmupFrames; i++) {
    monitor.record(_slow, _slow);
  }
}

/// 喂 [frames] 帧，其中每 [every] 帧里有 1 帧卡。
void _feed(FrameBudgetMonitor monitor, int frames, {required int every}) {
  for (var i = 0; i < frames; i++) {
    final janky = every > 0 && i % every == 0;
    monitor.record(_ok, janky ? _slow : _ok);
  }
}

void main() {
  group('FrameBudgetMonitor', () {
    test('预热期的帧不计，卡也不降档', () {
      final monitor = FrameBudgetMonitor();
      _warmUp(monitor);
      expect(monitor.tier, PerfTier.full);
      expect(monitor.lastChange, isNull);
    });

    test('最近 90 帧里卡顿帧占 20% 以上就降一档，只通知一次，窗口重新开始', () {
      final monitor = FrameBudgetMonitor();
      var notified = 0;
      monitor.addListener(() => notified++);
      _warmUp(monitor);
      _feed(monitor, AppPerf.windowFrames, every: 4); // 25%
      expect(monitor.tier, PerfTier.balanced);
      expect(notified, 1);
      final change = monitor.lastChange!;
      expect(change.from, PerfTier.full);
      expect(change.to, PerfTier.balanced);
      expect(change.jankyFrames, greaterThanOrEqualTo(18));
      expect(change.toString(), startsWith('perf tier full -> balanced'));
      // 窗口重新开始：新窗口没攒满之前不会再降
      _feed(monitor, AppPerf.windowFrames - 1, every: 1);
      expect(monitor.tier, PerfTier.balanced);
      _feed(monitor, 1, every: 1);
      expect(monitor.tier, PerfTier.lite);
      expect(notified, 2);
    });

    test('卡顿比例不到 20% 不降档', () {
      final monitor = FrameBudgetMonitor();
      _warmUp(monitor);
      _feed(monitor, 600, every: 7); // 约 14%
      expect(monitor.tier, PerfTier.full);
    });

    test('降档的边界：90 帧里正好 18 帧卡（20%）就降，少一帧不降', () {
      final edge = (AppPerf.windowFrames * AppPerf.downgradeShare).round();
      FrameBudgetMonitor afterOneWindow(int janky) {
        final monitor = FrameBudgetMonitor();
        _warmUp(monitor);
        for (var i = 0; i < AppPerf.windowFrames; i++) {
          monitor.record(_ok, i < janky ? _slow : _ok);
        }
        return monitor;
      }

      expect(afterOneWindow(edge - 1).tier, PerfTier.full);
      expect(afterOneWindow(edge).tier, PerfTier.balanced);
    });

    test('build 或 raster 任何一个超过 20 ms 都算卡', () {
      final slowBuild = FrameBudgetMonitor();
      _warmUp(slowBuild);
      for (var i = 0; i < AppPerf.windowFrames; i++) {
        slowBuild.record(_slow, _ok);
      }
      expect(slowBuild.tier, PerfTier.balanced);
      final slowRaster = FrameBudgetMonitor();
      _warmUp(slowRaster);
      for (var i = 0; i < AppPerf.windowFrames; i++) {
        slowRaster.record(_ok, _slow);
      }
      expect(slowRaster.tier, PerfTier.balanced);
    });

    test('最低档不再降', () {
      final monitor = FrameBudgetMonitor(initial: PerfTier.lite);
      _warmUp(monitor);
      _feed(monitor, 500, every: 1);
      expect(monitor.tier, PerfTier.lite);
      expect(monitor.lastChange, isNull);
    });

    test('攒够 1800 帧、卡顿不到 2% 才升一档；少一帧都不升', () {
      final monitor = FrameBudgetMonitor(initial: PerfTier.balanced);
      _warmUp(monitor);
      _feed(monitor, AppPerf.upgradeFrames - 1, every: 0);
      expect(monitor.tier, PerfTier.balanced);
      _feed(monitor, 1, every: 0);
      expect(monitor.tier, PerfTier.full);
      expect(monitor.lastChange!.to, PerfTier.full);
    });

    test('升档的边界：1800 帧里正好 36 帧卡（2%）可以升，多一帧攒够 1800 帧时还不升', () {
      // 每 50 帧卡 1 帧 = 36 帧；每 49 帧卡 1 帧 = 37 帧。卡顿帧均匀分散，任何 90 帧的窗口都不到 20%
      final atEdge = FrameBudgetMonitor(initial: PerfTier.balanced);
      _warmUp(atEdge);
      _feed(atEdge, AppPerf.upgradeFrames, every: 50);
      expect(atEdge.tier, PerfTier.full);

      final over = FrameBudgetMonitor(initial: PerfTier.balanced);
      _warmUp(over);
      _feed(over, AppPerf.upgradeFrames, every: 49);
      expect(over.tier, PerfTier.balanced);
    });

    test('卡顿 3% 的一段不够升档', () {
      final monitor = FrameBudgetMonitor(initial: PerfTier.balanced);
      _warmUp(monitor);
      _feed(monitor, AppPerf.upgradeFrames * 2, every: 33); // 约 3%
      expect(monitor.tier, PerfTier.balanced);
    });

    test('升上去不久又撑不住：之后不再升', () {
      var now = Duration.zero;
      final monitor = FrameBudgetMonitor(
        initial: PerfTier.balanced,
        now: () => now,
      );
      _warmUp(monitor);
      _feed(monitor, AppPerf.upgradeFrames, every: 0);
      expect(monitor.tier, PerfTier.full);
      now += const Duration(seconds: 30);
      _feed(monitor, AppPerf.windowFrames, every: 1);
      expect(monitor.tier, PerfTier.balanced, reason: '一分钟内又降下来');
      _feed(monitor, AppPerf.upgradeFrames * 2, every: 0);
      expect(monitor.tier, PerfTier.balanced, reason: '这次运行不再升');
    });

    test('升上去很久以后再降，还可以再升', () {
      var now = Duration.zero;
      final monitor = FrameBudgetMonitor(
        initial: PerfTier.balanced,
        now: () => now,
      );
      _warmUp(monitor);
      _feed(monitor, AppPerf.upgradeFrames, every: 0);
      expect(monitor.tier, PerfTier.full);
      now += AppPerf.flapWindow + const Duration(seconds: 1);
      _feed(monitor, AppPerf.windowFrames, every: 1);
      expect(monitor.tier, PerfTier.balanced);
      _feed(monitor, AppPerf.upgradeFrames, every: 0);
      expect(monitor.tier, PerfTier.full);
    });

    test('指定了档位（locked）就一直不变', () {
      final monitor = FrameBudgetMonitor(initial: PerfTier.lite, locked: true);
      _warmUp(monitor);
      _feed(monitor, AppPerf.upgradeFrames * 2, every: 0);
      expect(monitor.tier, PerfTier.lite);
      expect(monitor.locked, isTrue);
    });

    test('引擎的帧耗时（FrameTiming）按 build 和 raster 各自算', () {
      final monitor = FrameBudgetMonitor();
      _warmUp(monitor);
      ui.FrameTiming timing(int build, int raster) => ui.FrameTiming(
        vsyncStart: 0,
        buildStart: 0,
        buildFinish: build * 1000,
        rasterStart: build * 1000,
        rasterFinish: (build + raster) * 1000,
        rasterFinishWallTime: (build + raster) * 1000,
      );
      monitor.onTimings([
        for (var i = 0; i < AppPerf.windowFrames; i++) timing(5, 25),
      ]);
      expect(monitor.tier, PerfTier.balanced);
    });
  });

  group('PerfTier', () {
    test('三档只降不乱：full > balanced > lite，装饰随档位减少', () {
      expect(PerfTier.full.lower, PerfTier.balanced);
      expect(PerfTier.balanced.lower, PerfTier.lite);
      expect(PerfTier.lite.lower, PerfTier.lite);
      expect(PerfTier.lite.higher, PerfTier.balanced);
      expect(PerfTier.full.higher, PerfTier.full);
      expect(
        PerfTier.full.ambientFps,
        greaterThan(PerfTier.balanced.ambientFps),
      );
      expect(PerfTier.lite.ambientFps, 0);
      expect(
        PerfTier.full.sweepCycles,
        greaterThan(PerfTier.balanced.sweepCycles),
      );
      expect(PerfTier.lite.sweepCycles, 0);
      expect(PerfTier.lite.flowCycles, 0);
      expect(PerfTier.balanced.panelShadow, isTrue);
      expect(PerfTier.lite.panelShadow, isFalse);
    });

    test('环境动画的帧率能整除星空的 20 秒周期', () {
      for (final tier in [PerfTier.full, PerfTier.balanced]) {
        final ticksPerCycle = AppMotion.graphStars.inSeconds * tier.ambientFps;
        expect(
          Duration.microsecondsPerSecond % tier.ambientFps,
          0,
          reason: '${tier.name} 的节拍间隔要是整数微秒',
        );
        expect(ticksPerCycle, greaterThan(0));
      }
    });
  });

  group('AmbientClock', () {
    Future<void> secondsOf(WidgetTester tester, int seconds) =>
        tester.pump(Duration(seconds: seconds));

    testWidgets('没有订阅者就没有定时器；有订阅者才走', (tester) async {
      final clock = AmbientClock();
      addTearDown(clock.dispose);
      expect(clock.running, isFalse);
      void listener() {}
      clock.addListener(listener);
      expect(clock.running, isTrue);
      clock.removeListener(listener);
      expect(clock.running, isFalse);
      await secondsOf(tester, 5);
      expect(clock.seconds, 0);
    });

    testWidgets('按档位的帧率节拍：full 1 秒 25 次，balanced 10 次，lite 不走', (tester) async {
      for (final entry in {
        PerfTier.full: AppPerf.ambientFpsFull,
        PerfTier.balanced: AppPerf.ambientFpsBalanced,
        PerfTier.lite: 0,
      }.entries) {
        final clock = AmbientClock(tier: entry.key);
        var ticks = 0;
        void listener() => ticks++;
        clock.addListener(listener);
        await secondsOf(tester, 1);
        expect(ticks, entry.value, reason: entry.key.name);
        expect(clock.running, entry.value > 0, reason: entry.key.name);
        clock.removeListener(listener);
        clock.dispose();
      }
    });

    testWidgets('秒数是节拍累加的：20 秒正好一个星空周期，相位回到起点', (tester) async {
      final clock = AmbientClock();
      addTearDown(clock.dispose);
      void listener() {}
      clock.addListener(listener);
      await secondsOf(tester, 5);
      expect(clock.seconds, closeTo(5, 1e-9));
      expect(clock.phase(AppMotion.graphStars), closeTo(.25, 1e-9));
      await secondsOf(tester, 15);
      expect(clock.seconds, closeTo(20, 1e-9));
      expect(clock.phase(AppMotion.graphStars), closeTo(0, 1e-9));
      clock.removeListener(listener);
    });

    testWidgets('取消订阅后秒数冻结，恢复订阅接着走', (tester) async {
      final clock = AmbientClock();
      addTearDown(clock.dispose);
      void listener() {}
      clock.addListener(listener);
      await secondsOf(tester, 2);
      clock.removeListener(listener);
      final frozen = clock.seconds;
      await secondsOf(tester, 10);
      expect(clock.seconds, frozen);
      clock.addListener(listener);
      await secondsOf(tester, 1);
      expect(clock.seconds, closeTo(frozen + 1, 1e-9));
      clock.removeListener(listener);
    });

    testWidgets('30 秒没有触摸就停（不再排帧），触摸后立刻恢复', (tester) async {
      await tester.pumpWidget(const SizedBox());
      final clock = AmbientClock();
      addTearDown(clock.dispose);
      void listener() {}
      clock.addListener(listener);
      await secondsOf(tester, 29);
      expect(clock.running, isTrue);
      await secondsOf(tester, 2);
      expect(clock.running, isFalse);
      expect(clock.idle, isTrue);
      final stopped = clock.seconds;
      await secondsOf(tester, 10);
      expect(clock.seconds, stopped, reason: '停着的时候相位冻结');
      expect(tester.binding.hasScheduledFrame, isFalse);
      await tester.tapAt(const Offset(10, 10));
      expect(clock.idle, isFalse);
      expect(clock.running, isTrue);
      await secondsOf(tester, 1);
      expect(clock.seconds, greaterThan(stopped));
      clock.removeListener(listener);
    });

    testWidgets('触摸会把空闲计时清零', (tester) async {
      await tester.pumpWidget(const SizedBox());
      final clock = AmbientClock();
      addTearDown(clock.dispose);
      void listener() {}
      clock.addListener(listener);
      for (var i = 0; i < 4; i++) {
        await secondsOf(tester, 20);
        await tester.tapAt(const Offset(10, 10));
      }
      expect(clock.running, isTrue, reason: '每 20 秒点一下，80 秒也没停');
      clock.removeListener(listener);
    });

    testWidgets('档位降到 lite 就停，升回来再走；监视器给的档位随时生效', (tester) async {
      final monitor = FrameBudgetMonitor(initial: PerfTier.balanced);
      final clock = AmbientClock(monitor: monitor);
      addTearDown(() {
        clock.dispose();
        monitor.dispose();
      });
      var ticks = 0;
      void listener() => ticks++;
      clock.addListener(listener);
      await secondsOf(tester, 1);
      expect(ticks, AppPerf.ambientFpsBalanced);
      _warmUp(monitor);
      _feed(monitor, AppPerf.windowFrames, every: 1);
      expect(monitor.tier, PerfTier.lite);
      expect(clock.running, isFalse);
      ticks = 0;
      await secondsOf(tester, 3);
      expect(ticks, 0);
      clock.removeListener(listener);
    });

    testWidgets('销毁后没有残留的定时器', (tester) async {
      final clock = AmbientClock();
      clock.addListener(() {});
      clock.dispose();
      expect(clock.running, isFalse);
    });
  });

  group('PerfScope', () {
    testWidgets('没有 PerfScope 时是 full，也没有共用时钟', (tester) async {
      PerfTier? tier;
      AmbientClock? clock;
      await tester.pumpWidget(
        Builder(
          builder: (context) {
            tier = context.perfTier;
            clock = PerfScope.clockOf(context);
            return const SizedBox();
          },
        ),
      );
      expect(tier, PerfTier.full);
      expect(clock, isNull);
    });

    testWidgets('档位变了，读了 perfTier 的 build 会重来', (tester) async {
      final monitor = FrameBudgetMonitor();
      final clock = AmbientClock(monitor: monitor);
      addTearDown(() {
        clock.dispose();
        monitor.dispose();
      });
      final seen = <PerfTier>[];
      await tester.pumpWidget(
        PerfScope(
          monitor: monitor,
          clock: clock,
          child: Builder(
            builder: (context) {
              seen.add(context.perfTier);
              expect(PerfScope.clockOf(context), same(clock));
              return const SizedBox();
            },
          ),
        ),
      );
      _warmUp(monitor);
      _feed(monitor, AppPerf.windowFrames, every: 1);
      await tester.pump();
      expect(seen, [PerfTier.full, PerfTier.balanced]);
    });
  });
}
