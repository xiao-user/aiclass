// 整个 App 的 widget 测试外壳：真实的路由和页面 + 内存数据库 + 演示数据，
// 页面里的"模拟服务"（USE_MOCK）照常工作，所以练习、图谱等流程可以从头点到尾。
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

  /// 声音和触感不真的播放，只记下来，测试里可以断言。
  final feedback = RecordingFeedback();
  late ProviderContainer container;
  late AppDatabase database;
  Directory? _documents;

  Future<void> start({
    Size size = const Size(1180, 820),
    Grade grade = Grade.grade8,
    bool demoData = true,

    /// false 就是新装的 App：没有学生档案，路由守卫把所有地址导向首次引导。
    bool withProfile = true,

    /// 学生档案里选的教材版本。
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

    // 测试环境没有相机插件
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

    // rootBundle 会缓存读过的资源：缓存里的 Future 是上一个测试的（已经结束的）假时钟里创建的，
    // 到了下一个测试里会一直等不到结果（页面永远在"加载中"）。每个测试开始前清掉
    for (final asset in [
      'assets/data/knowledge_points.json',
      'assets/data/skill_graph.json',
      // 别的八科的目录（知识点和细则都从这里读）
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

  /// 当前最上面的页面的地址（`push` 进去的页面也算：`routerDelegate.currentConfiguration.uri` 只反映 `go`）。
  String get location => container
      .read(appRouterProvider)
      .routerDelegate
      .currentConfiguration
      .last
      .matchedLocation;

  /// 等页面稳定：推进动画，同时让异步任务（数据库、模拟网关）真的跑起来。
  Future<void> settle([int rounds = 14]) async {
    for (var i = 0; i < rounds; i++) {
      await tester.pump(const Duration(milliseconds: 60));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 4)),
      );
    }
  }

  /// 往学情里记几次作答，让这些知识点有了掌握度。
  ///
  /// 作答时间都落在"今天"、一题隔一秒：复习按自然日算（第二天 0 点到期），要是写成"现在往前推
  /// 几个小时"，凌晨跑测试时记录会落到昨天，"有把握"的点就成了"该复习"，测试结果看几点钟跑。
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

  /// 收尾：卸载页面，让计时器（护眼计时等）跑完，免得测试因为"还有没结束的计时器"失败。
  Future<void> finish() async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 2));
  }
}
