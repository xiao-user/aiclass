import 'package:aiclass_pad/app/display_metrics_reporter.dart';
import 'package:aiclass_pad/core/analytics/analytics.dart';
import 'package:aiclass_pad/core/platform/display_info.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _RecordingAnalytics implements Analytics {
  final events = <({String name, Map<String, Object?> props})>[];

  @override
  void track(String event, [Map<String, Object?> properties = const {}]) =>
      events.add((name: event, props: properties));
}

class _FakeSource implements DisplayInfoSource {
  _FakeSource(this.info);

  final NativeDisplayInfo? info;
  var reads = 0;

  @override
  Future<NativeDisplayInfo?> read() async {
    reads++;
    return info;
  }
}

/// 华为 BZT3-AL00：出厂 320 dpi，调整到 272 dpi 后像素比 1.7，横屏逻辑尺寸约 1176 × 706。
const _huawei = NativeDisplayInfo(
  model: 'BZT3-AL00',
  xdpi: 224.117,
  ydpi: 224.778,
  stableDensityDpi: 320,
  systemDensityDpi: 320,
  appliedDensityDpi: 272,
  ratio: 0.85,
  reason: 'applied',
);

Future<void> _pump(
  WidgetTester tester, {
  required _RecordingAnalytics analytics,
  required DisplayInfoSource source,
  Widget child = const SizedBox(),
}) async {
  tester.view
    ..physicalSize = const Size(2000, 1200)
    ..devicePixelRatio = 1.7;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        analyticsProvider.overrideWithValue(analytics),
        displayInfoSourceProvider.overrideWithValue(source),
      ],
      child: MaterialApp(home: DisplayMetricsReporter(child: child)),
    ),
  );
  await tester.pump(); // 第一帧之后才上报
  await tester.idle(); // 等 await 之后的代码跑完
}

void main() {
  testWidgets('启动后上报 display_metrics：原生信息 + Flutter 看到的逻辑尺寸', (tester) async {
    final analytics = _RecordingAnalytics();
    await _pump(tester, analytics: analytics, source: _FakeSource(_huawei));

    expect(analytics.events, hasLength(1));
    final event = analytics.events.single;
    expect(event.name, 'display_metrics');
    expect(event.props, {
      'platform': defaultTargetPlatform.name,
      'logical_width': 1176.5,
      'logical_height': 705.9,
      'pixel_ratio': 1.7,
      'window_size': 'expanded',
      'model': 'BZT3-AL00',
      'xdpi': 224.1,
      'ydpi': 224.8,
      'stable_density_dpi': 320,
      'system_density_dpi': 320,
      'applied_density_dpi': 272,
      'density_ratio': 0.85,
      'density_reason': 'applied',
    });
  });

  testWidgets('读不到原生信息（iPad 等）时仍上报 Flutter 这一侧的数据', (tester) async {
    final analytics = _RecordingAnalytics();
    await _pump(tester, analytics: analytics, source: _FakeSource(null));

    expect(analytics.events, hasLength(1));
    final props = analytics.events.single.props;
    expect(props['logical_width'], 1176.5);
    expect(props['window_size'], 'expanded');
    expect(props.containsKey('model'), isFalse);
    expect(props.containsKey('density_reason'), isFalse);
  });

  testWidgets('只上报一次：界面重建、后续帧都不再上报', (tester) async {
    final analytics = _RecordingAnalytics();
    final source = _FakeSource(_huawei);
    await _pump(tester, analytics: analytics, source: source);

    await _pump(
      tester,
      analytics: analytics,
      source: source,
      child: const Text('重建后的界面'),
    );
    await tester.pump(const Duration(seconds: 2));
    await tester.idle();

    expect(source.reads, 1);
    expect(analytics.events, hasLength(1));
  });
}
