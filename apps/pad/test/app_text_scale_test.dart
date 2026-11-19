import 'package:aiclass_pad/app/app.dart';
import 'package:aiclass_pad/app/demo_seeder.dart';
import 'package:aiclass_pad/app/router/app_router.dart';
import 'package:aiclass_pad/app/router/app_routes.dart';
import 'package:aiclass_pad/core/connectivity/connectivity.dart';
import 'package:aiclass_pad/core/storage/app_database.dart';
import 'package:aiclass_pad/core/storage/secure_store.dart';
import 'package:aiclass_pad/features/ask/domain/ask_models.dart';
import 'package:aiclass_pad/features/mistakes/mistakes.dart';
import 'package:aiclass_pad/features/onboarding/presentation/onboarding_page.dart';
import 'package:aiclass_pad/features/parent/presentation/parent_gate_controller.dart';
import 'package:aiclass_pad/features/tutor/tutor.dart';
import 'package:aiclass_pad/shared/data/profile_repository.dart';
import 'package:aiclass_pad/shared/data/settings_providers.dart';
import 'package:aiclass_pad/shared/domain/app_preferences.dart';
import 'package:aiclass_pad/shared/domain/enums.dart';
import 'package:aiclass_pad/shared/domain/student_profile.dart';
import 'package:aiclass_pad/shared/history/conversation_entry.dart';
import 'package:aiclass_pad/shared/history/conversation_store.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';

Future<ProviderContainer> pumpApp(
  WidgetTester tester, {
  required Size size,
  required TextScaleOption scale,
  bool withProfile = true,
}) async {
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

  final database = (await tester.runAsync(AppDatabase.inMemory))!;
  await tester.runAsync(() => DemoSeeder(database).seed());
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        appDatabaseProvider.overrideWithValue(database),
        secureStoreProvider.overrideWithValue(InMemorySecureStore()),
        connectivityProvider.overrideWith((ref) => Stream.value(true)),
        initialProfileProvider.overrideWithValue(
          withProfile
              ? StudentProfile(
                  id: 'u1',
                  nickname: '小明',
                  grade: Grade.grade8,
                  textbook: TextbookEdition.pep,
                  createdAt: DateTime(2026, 9),
                )
              : null,
        ),
      ],
      retry: (_, _) => null,
      child: const AiClassApp(),
    ),
  );
  final container = ProviderScope.containerOf(
    tester.element(find.byType(AiClassApp)),
  );
  await tester.runAsync(
    () => container
        .read(preferencesProvider.notifier)
        .update((p) => p.copyWith(textScale: scale)),
  );
  await settle(tester);
  return container;
}

Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 60));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 3)),
    );
  }
}

List<String> routePatterns(GoRouter router) {
  final patterns = <String>[];
  void walk(Iterable<RouteBase> routes, String parent) {
    for (final route in routes) {
      var path = parent;
      if (route is GoRoute) {
        path = route.path.startsWith('/')
            ? route.path
            : '$parent/${route.path}';
        patterns.add(path);
      }
      walk(route.routes, path);
    }
  }

  walk(router.configuration.routes, '');
  return patterns;
}

final _pathParamFixtures =
    <String, Future<String> Function(ProviderContainer container)>{
      '/home/tutor/:sessionId': (container) async {
        final problem = loadDemoContent().problems.first.problem;
        final session = await container
            .read(tutorSessionRepositoryProvider)
            .create(problem);
        return AppRoutes.tutor(session.id);
      },
      '/me/conversations/:sessionId': (container) async {
        final session = await container
            .read(tutorSessionRepositoryProvider)
            .create(loadDemoContent().problems.first.problem);
        return AppRoutes.conversation(session.id);
      },
      '/home/explain/:sessionId': (container) async {
        final session = await container
            .read(tutorSessionRepositoryProvider)
            .create(loadDemoContent().problems.first.problem);
        return AppRoutes.explain(session.id);
      },
      '/home/ask-session/:sessionId': (container) async {
        const id = 'text-scale-ask';
        final session = TutorSession(
          id: id,
          problem: loadDemoContent().problems.first.problem,
          startedAt: DateTime(2026),
        );
        final store = container.read(conversationStoreProvider);
        await store.save(
          ConversationEntry(
            id: id,
            kind: ConversationKind.ask,
            title: '为什么要通分？',
            startedAt: session.startedAt,
            updatedAt: session.startedAt,
            payload: session.toJson(),
            context: const AskContext(
              grade: Grade.grade8,
              textbook: TextbookEdition.pep,
            ).toJson(),
            binding: store.binding,
          ),
          epoch: store.database.learningEpoch,
        );
        return AppRoutes.askHistory(id);
      },
      '/mistakes/:id': (container) async {
        final mistakes = await container
            .read(mistakeRepositoryProvider)
            .getAll();
        return AppRoutes.mistake(mistakes.first.id);
      },
      '/practice/kp/:id': (container) async =>
          AppRoutes.practiceKp('m7a-linear-eq'),
    };

const _exempt = <String, String>{
  '/onboarding': '有学生档案时守卫会跳回首页；在下面"没有档案"的测试里单独检查',
};

void main() {
  const sizes = {
    'compact（分屏窄窗）': Size(420, 860),
    'medium（竖屏）': Size(834, 1210),
    'large（横屏）': Size(1376, 1032),
    'expanded（安卓平板，调整后）': Size(1176, 706),
    'expanded（安卓平板，未调整）': Size(1000, 600),
  };

  for (final entry in sizes.entries) {
    testWidgets('特大字号 · ${entry.key}：所有页面不溢出', (tester) async {
      final container = await pumpApp(
        tester,
        size: entry.value,
        scale: TextScaleOption.extraLarge,
      );
      final router = container.read(appRouterProvider);
      final patterns = routePatterns(router);
      expect(patterns, isNotEmpty);

      for (final key in [..._pathParamFixtures.keys, ..._exempt.keys]) {
        expect(patterns, contains(key), reason: '路由表里没有 $key，请同步更新本测试');
      }
      for (final reason in _exempt.values) {
        expect(reason, isNotEmpty);
      }

      final locations = <String>[];
      await tester.runAsync(() async {
        await container
            .read(parentGateProvider.notifier)
            .setPinAndUnlock('1234');
        for (final pattern in patterns) {
          if (_exempt.containsKey(pattern)) continue;
          if (!pattern.contains(':')) {
            locations.add(pattern);
            continue;
          }
          final fixture = _pathParamFixtures[pattern];
          if (fixture == null) {
            fail(
              '新增了带路径参数的页面 $pattern：请在 _pathParamFixtures 里补一行'
              '（怎么造出一个有效的地址），或在 _exempt 里写明原因',
            );
          }
          locations.add(await fixture(container));
        }
      });

      for (final location in locations) {
        router.go(location);
        await settle(tester);
        expect(tester.takeException(), isNull, reason: location);
        expect(
          router.routerDelegate.currentConfiguration.uri.path,
          Uri.parse(location).path,
          reason: '$location 被重定向了',
        );
      }

      router.go(AppRoutes.home);
      await settle(tester);
      await tester.runAsync(
        () => container
            .read(preferencesProvider.notifier)
            .update((p) => p.copyWith(textScale: TextScaleOption.standard)),
      );
      await settle(tester);
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 2));
    });
  }

  for (final entry in sizes.entries) {
    testWidgets('特大字号 · ${entry.key}：引导页不溢出', (tester) async {
      await pumpApp(
        tester,
        size: entry.value,
        scale: TextScaleOption.extraLarge,
        withProfile: false,
      );

      expect(find.byType(OnboardingPage), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 2));
    });
  }
}
