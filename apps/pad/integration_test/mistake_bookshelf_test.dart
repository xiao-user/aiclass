import 'dart:convert';
import 'dart:ui';

import 'package:aiclass_pad/app/app.dart';
import 'package:aiclass_pad/app/demo_seeder.dart';
import 'package:aiclass_pad/app/router/app_router.dart';
import 'package:aiclass_pad/app/router/app_routes.dart';
import 'package:aiclass_pad/core/config/app_config.dart';
import 'package:aiclass_pad/core/storage/app_database.dart';
import 'package:aiclass_pad/core/storage/secure_store.dart';
import 'package:aiclass_pad/design_system/design_system.dart';
import 'package:aiclass_pad/design_system/motion/book_motion.dart';
import 'package:aiclass_pad/features/mistakes/presentation/mistake_book_page.dart';
import 'package:aiclass_pad/shared/data/profile_repository.dart';
import 'package:aiclass_pad/shared/domain/enums.dart';
import 'package:aiclass_pad/shared/domain/student_profile.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

/// Physical-device profile of the production screen, isolated in-memory data.
/// Run with flutter drive --profile --target=integration_test/mistake_bookshelf_test.dart
/// --driver=test_driver/mistake_bookshelf_test.dart -d DEVICE_ID.
void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  // 帧按真实时间连续出。默认策略下只有 pump 才出帧，每次滑动只量到约 35 个、每 50 ms 一帧的
  // 稀疏帧，量不到滑动时真实的帧率和掉帧。
  binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;
  testWidgets('subject shelf swipes and direct entry on device', (
    tester,
  ) async {
    final db = await AppDatabase.inMemory();
    await DemoSeeder(db).seed();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          secureStoreProvider.overrideWithValue(InMemorySecureStore()),
          appConfigProvider.overrideWithValue(
            const AppConfig(
              environment: AppEnvironment.dev,
              apiBaseUrl: 'http://127.0.0.1:8787',
              useMockServices: true,
              seedDemoData: false,
              appVersion: 'bookshelf-profile',
              nativeInk: false,
            ),
          ),
          initialProfileProvider.overrideWithValue(
            StudentProfile(
              id: 'bookshelf-profile',
              nickname: '书列验收',
              grade: Grade.grade8,
              textbook: TextbookEdition.pep,
              createdAt: DateTime(2026, 10, 26),
            ),
          ),
        ],
        child: const AiClassApp(),
      ),
    );
    final container = ProviderScope.containerOf(
      tester.element(find.byType(AiClassApp)),
      listen: false,
    );
    final router = container.read(appRouterProvider);
    router.go(AppRoutes.mistakeSubjects);
    Future<void> settle() async {
      for (
        var i = 0;
        i < AppBookMotion.duration.inMilliseconds ~/ 50 + 6;
        i++
      ) {
        await tester.pump(const Duration(milliseconds: 50));
      }
    }

    await settle();
    final page = find.byType(PageView);
    expect(find.byType(AppBookShelf), findsOneWidget);
    // Warm the same visible surfaces before measuring.
    await tester.fling(page, const Offset(-270, 0), 900);
    await settle();
    await tester.fling(page, const Offset(270, 0), 900);
    await settle();
    final frames = <FrameTiming>[];
    void timings(List<FrameTiming> values) => frames.addAll(values);
    await Future<void>.delayed(const Duration(seconds: 2));
    binding.addTimingsCallback(timings);
    for (var pass = 0; pass < 3; pass++) {
      for (var i = 0; i < 4; i++) {
        await tester.fling(page, const Offset(-270, 0), 900);
        await settle();
      }
      for (var i = 0; i < 4; i++) {
        await tester.fling(page, const Offset(270, 0), 900);
        await settle();
      }
    }
    await Future<void>.delayed(const Duration(seconds: 2));
    binding.removeTimingsCallback(timings);
    expect(frames, isNotEmpty);
    List<double> milliseconds(Duration Function(FrameTiming) read) =>
        frames.map((f) => read(f).inMicroseconds / 1000).toList()..sort();
    final ui = milliseconds((f) => f.buildDuration);
    final raster = milliseconds((f) => f.rasterDuration);
    double p95(List<double> values) =>
        values[((values.length - 1) * .95).ceil()];
    final report = {
      'source': 'physical-device automated gestures; production screen; isolated fixture data',
      'build_mode': kProfileMode
          ? 'profile'
          : kReleaseMode
          ? 'release'
          : 'debug',
      'swipes': 24,
      'frames': frames.length,
      // 1.5 s 的回弹按 60 Hz 应有约 90 帧；远低于这个数说明帧还是被 pump 稀疏了
      'frames_per_swipe': (frames.length / 24).round(),
      'logical_size':
          '${tester.view.physicalSize / tester.view.devicePixelRatio}',
      'ui_p95_ms': p95(ui),
      'raster_p95_ms': p95(raster),
      'ui_over_16_7_ms': ui.where((v) => v > 16.7).length,
      'raster_over_16_7_ms': raster.where((v) => v > 16.7).length,
    };
    binding.reportData = {
      'bookshelf': report,
      'frame_timings_us': [
        for (final f in frames)
          {
            'build': f.buildDuration.inMicroseconds,
            'raster': f.rasterDuration.inMicroseconds,
          },
      ],
    };
    debugPrint('BOOKSHELF_PROFILE ${jsonEncode(report)}');
    // Focus the neighboring book, then tap again to enter.
    await tester.tap(find.byKey(const ValueKey('shelf-book-chinese')));
    await settle();
    await tester.tap(find.byKey(const ValueKey('shelf-book-chinese')));
    await settle();
    expect(
      tester.widget<MistakeBookPage>(find.byType(MistakeBookPage)).subject,
      Subject.chinese,
    );
    router.pop();
    await settle();
    final center = tester.getCenter(
      find.byKey(const ValueKey('shelf-book-chinese')),
    );
    expect(
      center.dx,
      closeTo(
        tester.view.physicalSize.width / tester.view.devicePixelRatio / 2,
        2,
      ),
    );
    await tester.pumpWidget(const SizedBox.shrink());
    await db.db.close();
  });
}
