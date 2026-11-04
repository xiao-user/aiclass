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

/// 各种窗口尺寸 × "特大"字号：路由表里的**每一个页面**都不能溢出。
///
/// "系统字体放大到 130% 时界面不错乱"（docs/product/02-pad-experience.md 第 10 节）。App 内"特大"
/// 字号是 1.3 倍；再叠加系统字体放大，最坏情况更大。出现 RenderFlex / RenderLine 溢出，测试就会失败。
/// 教训：卡片、图表里按文字量写死的宽高（例如首页"最近的错题"卡片）要用 `context.scaled`。
///
/// **新增页面不需要在这里登记**：页面清单是从路由表里自动遍历出来的，新页面默认就会被检查。
/// 只有两种情况要补一行：页面带路径参数（补 [_pathParamFixtures]，说明怎么造出一个有效的地址），
/// 或者页面确实无法在测试里打开（补 [_exempt]，必须写原因）。
/// 需要前置状态的页面（拍题流程中的框题、确认）在这里只检查没有前置状态时的样子。
///
/// 窗口尺寸里后两种是安卓平板的横屏（华为 BZT3-AL00）：密度归一生效后约 1176 × 706；ppi 不可信、
/// 没有调整时仍是 1000 × 600，高度更矮，页面也要撑得住（docs/product/02-pad-experience.md 第 3.3 节）。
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

  // 测试环境没有相机插件：对相机的调用一律回答"没有相机"，相机页会显示无相机时的样子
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

/// 遍历路由表，返回所有页面的完整路径（带路径参数的保留 `:name`）。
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

/// 带路径参数的页面：怎么造出一个有效的地址。新增这类页面时在这里补一行。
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

/// 在这个测试里打不开的页面。必须写明原因，并有别的测试或手段覆盖。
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

      // 清单里不能有已经不存在的页面：改了路由路径要同步改这里
      for (final key in [..._pathParamFixtures.keys, ..._exempt.keys]) {
        expect(patterns, contains(key), reason: '路由表里没有 $key，请同步更新本测试');
      }
      for (final reason in _exempt.values) {
        expect(reason, isNotEmpty);
      }

      // 先把要访问的地址都准备好。造数据会写数据库，而讲题页这类页面开着的时候，
      // 测试里的数据库写入会和它互相等待，所以必须在打开任何页面之前做完
      final locations = <String>[];
      await tester.runAsync(() async {
        // 家长模式页面要先通过 PIN 验证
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
        // 真的停在了这个页面：没有被守卫悄悄跳到别处，否则"没有溢出"就没有意义
        expect(
          router.routerDelegate.currentConfiguration.uri.path,
          Uri.parse(location).path,
          reason: '$location 被重定向了',
        );
      }

      // 先回到首页、让其他页面都关掉，再换回标准字号走一遍首页：两档字号下布局都正常，
      // 也验证字号切换会实时生效
      router.go(AppRoutes.home);
      await settle(tester);
      await tester.runAsync(
        () => container
            .read(preferencesProvider.notifier)
            .update((p) => p.copyWith(textScale: TextScaleOption.standard)),
      );
      await settle(tester);
      expect(tester.takeException(), isNull);

      // 卸载页面并让计时器（护眼计时等）跑完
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

      // 没有学生档案时，守卫把所有地址都导向引导页
      expect(find.byType(OnboardingPage), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 2));
    });
  }
}
