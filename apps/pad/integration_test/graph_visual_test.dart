import 'dart:io';

import 'package:aiclass_pad/app/app.dart';
import 'package:aiclass_pad/app/demo_seeder.dart';
import 'package:aiclass_pad/app/router/app_router.dart';
import 'package:aiclass_pad/app/router/app_routes.dart';
import 'package:aiclass_pad/core/config/app_config.dart';
import 'package:aiclass_pad/core/storage/app_database.dart';
import 'package:aiclass_pad/core/storage/secure_store.dart';
import 'package:aiclass_pad/core/utils/clock.dart';
import 'package:aiclass_pad/design_system/design_system.dart';
import 'package:aiclass_pad/features/graph/presentation/widgets/graph_detail_panel.dart';
import 'package:aiclass_pad/features/graph/presentation/widgets/graph_legend.dart';
import 'package:aiclass_pad/features/graph/presentation/widgets/graph_map.dart';
import 'package:aiclass_pad/features/graph/presentation/widgets/skill_detail_panel.dart';
import 'package:aiclass_pad/features/graph/presentation/widgets/skill_map.dart';
import 'package:aiclass_pad/features/learning/data/local_learning_repository.dart';
import 'package:aiclass_pad/features/learning/learning.dart';
import 'package:aiclass_pad/shared/data/profile_repository.dart';
import 'package:aiclass_pad/shared/domain/enums.dart';
import 'package:aiclass_pad/shared/domain/student_profile.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:native_ink/native_ink.dart';

import '../test/support/graph_mastery_fixture.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('graph orbs, branch layout and selected detail remain usable', (
    tester,
  ) async {
    final db = await AppDatabase.inMemory();
    await DemoSeeder(db).seed();
    await LocalLearningRepository(db).saveMastery(graphMasteryFixture());
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          clockProvider.overrideWithValue(const GraphFixtureClock()),
          appDatabaseProvider.overrideWithValue(db),
          secureStoreProvider.overrideWithValue(InMemorySecureStore()),
          appConfigProvider.overrideWithValue(
            const AppConfig(
              environment: AppEnvironment.dev,
              apiBaseUrl: 'http://127.0.0.1:8787',
              useMockServices: true,
              seedDemoData: false,
              appVersion: 'graph-visual-qa',
              nativeInk: true,
            ),
          ),
          initialProfileProvider.overrideWithValue(
            StudentProfile(
              id: 'graph-visual',
              nickname: '图谱验收',
              grade: Grade.grade7,
              textbook: TextbookEdition.pep,
              createdAt: DateTime(2026, 10, 22),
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
    router.go(AppRoutes.graph);
    Future<void> settle() async {
      for (var i = 0; i < 25; i++) {
        await tester.pump(const Duration(milliseconds: 80));
      }
    }

    await settle();
    final folder = Directory('${Directory.systemTemp.path}/graph-visual-qa')
      ..createSync(recursive: true);
    Future<void> capture(String name) async {
      final png = await NativeInkView.captureWindow();
      expect(png, isNotNull);
      await File('${folder.path}/$name.png').writeAsBytes(png!);
      debugPrint('GRAPH_VISUAL $name=${folder.path}/$name.png');
    }

    final map = tester.widget<SkillMap>(find.byType(SkillMap));
    expect(map.layout.nodes, hasLength(7));
    final orbs = find.byType(HubGraphOrb);
    expect(orbs, findsNWidgets(7));
    expect(
      tester.widgetList<HubGraphOrb>(orbs).every((orb) => !orb.showProgress),
      isTrue,
    );
    await capture('local');
    Future<void> dismissDetails(Finder panel) async {
      if (panel.evaluate().isEmpty) return;
      final page = tester.element(panel);
      if (ModalRoute.of(page) is PopupRoute) {
        await tester.tapAt(const Offset(20, 20));
      } else {
        await tester.tap(
          find.descendant(of: panel, matching: find.byIcon(AppIcons.close)),
        );
      }
      await settle();
    }

    Finder node(Type mapType, String title) => find
        .descendant(of: find.byType(mapType), matching: find.text(title))
        .hitTestable();
    await dismissDetails(find.byType(GraphDetailPanel));
    await dismissDetails(find.byType(SkillDetailPanel));
    await tester.tap(node(SkillMap, '正数与负数'));
    await settle();
    expect(find.text('练这个细则'), findsOneWidget);
    expect(
      tester.widgetList<HubGraphOrb>(orbs).where((orb) => orb.selected),
      hasLength(1),
    );
    await capture('selected');
    await dismissDetails(find.byType(SkillDetailPanel));
    await tester.tap(find.text('展开细则'));
    await settle();
    expect(
      tester.widgetList<HubGraphOrb>(orbs).every((orb) => orb.showProgress),
      isTrue,
    );
    final states = container.read(learningSnapshotProvider).requireValue;
    expect(states.statusOf('m7a-rational'), KpStatus.learning);
    expect(states.statusOf('m7a-rational-ops'), KpStatus.stuck);
    expect(states.statusOf('m7a-algebraic-expr'), KpStatus.solid);
    expect(states.statusOf('m7a-linear-eq'), KpStatus.mastered);
    expect(states.statusOf('m7a-linear-eq-app'), KpStatus.dueReview);
    expect(states.statusOf('m7a-geometry-basic'), KpStatus.notStarted);
    final legend = find.byType(GraphLegend);
    final legendScroll = find.ancestor(
      of: legend,
      matching: find.byType(Scrollable),
    );
    if (legendScroll.evaluate().isNotEmpty) {
      await tester.dragUntilVisible(
        legend,
        legendScroll.first,
        const Offset(0, -250),
      );
    }
    await capture('chapters');
    await tester.tap(node(GraphMap, '有理数的运算'));
    await settle();
    expect(
      tester
          .widgetList<HubGraphOrb>(orbs)
          .singleWhere((orb) => orb.selected)
          .hue,
      HubHue.red,
    );
    await capture('selected-coral');
    expect(tester.takeException(), isNull);
    if (const bool.fromEnvironment('GRAPH_VISUAL_HOLD')) {
      await Future<void>.delayed(const Duration(seconds: 45));
    }
    await tester.pumpWidget(const SizedBox.shrink());
    await db.db.close();
  });
}
