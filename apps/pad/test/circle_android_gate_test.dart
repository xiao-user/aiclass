import 'package:aiclass_pad/shared/circle/circle_capture.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/app_harness.dart';

/// Android 的窗口快照还没有在真机验证（docs/product/features/circle-ask.md）：
/// 默认不提供圈选入口，用 `--dart-define=CIRCLE_ANDROID_CAPTURE=true` 才打开；iOS 不受影响。
void main() {
  const entry = ValueKey('circle-ask-entry');
  final cases =
      <({String name, TargetPlatform platform, bool verified, bool visible})>[
        (
          name: 'Android, not verified yet',
          platform: TargetPlatform.android,
          verified: false,
          visible: false,
        ),
        (
          name: 'Android, switched on for device verification',
          platform: TargetPlatform.android,
          verified: true,
          visible: true,
        ),
        (
          name: 'iPad is not affected',
          platform: TargetPlatform.iOS,
          verified: false,
          visible: true,
        ),
      ];
  for (final c in cases) {
    testWidgets('capture entry: ${c.name}', (tester) async {
      const channel = MethodChannel('native_ink');
      final calls = <String>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
        call,
      ) async {
        calls.add(call.method);
        return switch (call.method) {
          'isAvailable' => true,
          'canCaptureWindow' => true,
          _ => throw StateError('unexpected ${call.method}'),
        };
      });
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          channel,
          null,
        ),
      );
      debugDefaultTargetPlatformOverride = c.platform;
      final h = AppHarness(tester);
      try {
        await h.start(
          overrides: [
            circleAndroidCaptureProvider.overrideWithValue(c.verified),
          ],
        );
        expect(find.byKey(entry), c.visible ? findsOneWidget : findsNothing);
        // 关着的时候连原生的能力都不用去问，更不会截图
        expect(calls.contains('canCaptureWindow'), c.visible);
        expect(calls, isNot(contains('captureWindow')));
      } finally {
        await h.finish();
        debugDefaultTargetPlatformOverride = null;
      }
    });
  }
}
