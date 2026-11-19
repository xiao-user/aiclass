import 'dart:io';

import 'package:aiclass_pad/app/app.dart';
import 'package:aiclass_pad/app/demo_seeder.dart';
import 'package:aiclass_pad/app/router/app_router.dart';
import 'package:aiclass_pad/core/connectivity/connectivity.dart';
import 'package:aiclass_pad/core/storage/app_database.dart';
import 'package:aiclass_pad/core/storage/secure_store.dart';
import 'package:aiclass_pad/features/learning/learning.dart';
import 'package:aiclass_pad/shared/data/knowledge_catalog.dart';
import 'package:aiclass_pad/shared/data/problem_image_store.dart';
import 'package:aiclass_pad/shared/data/profile_repository.dart';
import 'package:aiclass_pad/shared/domain/enums.dart';
import 'package:aiclass_pad/shared/domain/student_profile.dart';
import 'package:aiclass_pad/shared/feedback/feedback_providers.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

import 'recording_feedback.dart';

class AppHarness {
  AppHarness(this.tester);

  final WidgetTester tester;

  final feedback = RecordingFeedback();
  late ProviderContainer container;
  late AppDatabase database;
  Directory? _documents;

  Future<void> start({
    Size size = const Size(1180, 820),
    Grade grade = Grade.grade8,
    bool demoData = true,

    bool withProfile = true,

    TextbookEdition textbook = TextbookEdition.pep,
    List<Override> overrides = const [],
  }) async {
    addTearDown(() {
      final folder = _documents;
      if (folder != null && folder.existsSync()) {
        folder.deleteSync(recursive: true);
      }
    });
    tester.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    const cameraChannel = MethodChannel('plugins.flutter.io/camera');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      cameraChannel,
      (call) async => call.method == 'availableCameras' ? <Object?>[] : null,
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        cameraChannel,
        null,
      ),
    );

    for (final asset in [
      'assets/data/knowledge_points.json',
      'assets/data/skill_graph.json',
      for (final subject in KnowledgeCatalog.importedSubjects)
        KnowledgeCatalog.subjectAssetPath(subject),
      'assets/data/textbooks/pep-legacy.json',
      'assets/data/textbooks/pep-2024.json',
      'assets/data/demo_tutor_scripts.json',
    ]) {
      rootBundle.evict(asset);
    }

    database = (await tester.runAsync(AppDatabase.inMemory))!;
    if (demoData && withProfile) {
      await tester.runAsync(() => DemoSeeder(database).seed());
    }
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(database),
          if (!overrides.any(
            (override) => override.origin == documentsDirectoryProvider,
          ))
            documentsDirectoryProvider.overrideWith(
              (ref) async => _documents ??= Directory.systemTemp.createTempSync(
                'aiclass-widget-',
              ),
            ),
          appFeedbackProvider.overrideWithValue(feedback.feedback),
          ...overrides,
          secureStoreProvider.overrideWithValue(InMemorySecureStore()),
          connectivityProvider.overrideWith((ref) => Stream.value(true)),
          if (withProfile)
            initialProfileProvider.overrideWithValue(
              StudentProfile(
                id: 'u1',
                nickname: '小明',
                grade: grade,
                textbook: textbook,
                createdAt: DateTime(2026, 9),
              ),
            ),
        ],
        retry: (_, _) => null,
        child: const AiClassApp(),
      ),
    );
    container = ProviderScope.containerOf(
      tester.element(find.byType(AiClassApp)),
    );
    await settle();
  }

  void go(String location) => container.read(appRouterProvider).go(location);

  String get location => container
      .read(appRouterProvider)
      .routerDelegate
      .currentConfiguration
      .last
      .matchedLocation;

  Future<void> settle([int rounds = 14]) async {
    for (var i = 0; i < rounds; i++) {
      await tester.pump(const Duration(milliseconds: 60));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 4)),
      );
    }
  }

  Future<void> practiced(
    Map<String, List<PracticeOutcome>> outcomes, {
    int difficulty = 2,
  }) => tester.runAsync(() async {
    final service = await container.read(learningServiceProvider.future);
    final today = DateTime.now();
    final startOfDay = DateTime(today.year, today.month, today.day);
    var n = 0;
    for (final entry in outcomes.entries) {
      for (final outcome in entry.value) {
        await service.record(
          PracticeRecord(
            id: 'seed-${n++}',
            problemId: 'seed-problem-${entry.key}-$n',
            kpIds: [entry.key],
            outcome: outcome,
            difficulty: difficulty,
            type: ProblemType.fill,
            source: PracticeSource.recommend,
            at: startOfDay.add(Duration(seconds: n)),
          ),
        );
      }
    }
  });

  Future<void> finish() async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 2));
  }
}
