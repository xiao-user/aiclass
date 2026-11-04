import 'package:aiclass_pad/app/router/app_routes.dart';
import 'package:aiclass_pad/design_system/design_system.dart';
import 'package:aiclass_pad/features/tutor/data/tutor_providers.dart';
import 'package:aiclass_pad/features/tutor/domain/tutor_block.dart';
import 'package:aiclass_pad/features/tutor/domain/tutor_protocol.dart';
import 'package:aiclass_pad/features/tutor/domain/tutor_session.dart';
import 'package:aiclass_pad/features/tutor/presentation/widgets/session_complete_card.dart';
import 'package:aiclass_pad/features/tutor/presentation/widgets/tutor_completion_overlay.dart';
import 'package:aiclass_pad/shared/data/settings_providers.dart';
import 'package:aiclass_pad/shared/domain/app_preferences.dart';
import 'package:aiclass_pad/shared/domain/problem.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/app_harness.dart';

Future<AppHarness> openCompletedTutor(
  WidgetTester tester, {
  Size size = const Size(1180, 820),
  bool fromPractice = false,
  bool extraLarge = false,
  bool solved = true,
}) async {
  final h = AppHarness(tester);
  await h.start(size: size);
  if (extraLarge) {
    await tester.runAsync(
      () => h.container
          .read(preferencesProvider.notifier)
          .update((p) => p.copyWith(textScale: TextScaleOption.extraLarge)),
    );
  }
  final repository = h.container.read(tutorSessionRepositoryProvider);
  final session = await tester.runAsync(() async {
    final created = await repository.create(
      const Problem(
        id: 'completion-ui',
        stem: r'一个两位数的个位数字是 $b$，十位数字是 $a$，表示这个两位数的式子是什么？',
      ),
    );
    final completed = created.copyWith(
      fromPractice: fromPractice,
      startedAt: DateTime(2026, 10, 28, 9, 18),
      completedAt: DateTime(2026, 10, 28, 9, 33),
      turns: const [
        TutorTurn(
          id: 'complete-turn',
          role: TurnRole.tutor,
          blocks: [
            TutorBlock.feedback(
              id: 'done',
              tone: FeedbackTone.positive,
              markdown: '同类题也做对了！',
            ),
          ],
        ),
      ],
      phase: TutorPhase.completed,
      outcome: SessionOutcome(
        solved: solved,
        hintsUsed: 2,
        maxHintLevel: 1,
        wrongAttempts: solved ? 1 : 5,
        variantCorrect: solved ? true : null,
      ),
    );
    await repository.save(completed);
    return completed;
  });
  h.go(AppRoutes.tutor(session!.id));
  await h.settle(24);
  return h;
}

void main() {
  testWidgets('结束面板：解出来的有里程碑徽章，"今天先到这里"的没有，也不写"讲完啦"', (tester) async {
    final done = await openCompletedTutor(tester);
    expect(find.byType(MilestoneBadge), findsOneWidget);
    expect(find.text('这道题讲完啦！'), findsOneWidget);
    await done.finish();

    final stopped = await openCompletedTutor(tester, solved: false);
    expect(find.byType(MilestoneBadge), findsNothing);
    expect(find.text('今天先到这里'), findsOneWidget);
    expect(find.text('这道题讲完啦！'), findsNothing);
    expect(find.text('这道题先到这里也没关系。过几天再来试试，会比今天顺。'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await stopped.finish();
  });

  for (final size in [
    const Size(1180, 820),
    const Size(834, 1194),
    const Size(390, 844),
  ]) {
    testWidgets('结束面板 $size：整页浮块、原有内容、拖动和折叠，主页面不被挤压', (tester) async {
      final h = await openCompletedTutor(
        tester,
        size: size,
        extraLarge: size.width < 600,
      );
      expect(find.byType(AppTutorResponseDock), findsNothing);
      expect(find.byType(AppTutorCompletionDock), findsOneWidget);
      expect(find.byType(AppBottomPanel), findsNothing);
      expect(find.byType(SessionCompleteCard), findsOneWidget);
      expect(find.text('这道题讲完啦！'), findsOneWidget);
      expect(find.text('用时 15 分钟'), findsOneWidget);
      expect(find.text('用了 2 次提示（最高 L1）'), findsOneWidget);
      expect(find.text('已加入错题本和复习计划'), findsOneWidget);
      expect(find.text('内容由AI生成'), findsOneWidget);
      final dock = find.byType(AppTutorCompletionDock);
      final rect = tester.getRect(dock);
      expect(rect.left, AppSpacing.l);
      expect(rect.right, size.width - AppSpacing.l);
      expect(rect.bottom, size.height - AppSpacing.l);
      expect(
        rect.height,
        lessThanOrEqualTo(size.height * AppSizes.tutorDockDefaultShare),
      );
      final panel = find.descendant(
        of: dock,
        matching: find.byType(AppTutorResponsePanel),
      );
      expect(tester.widget<AppTutorResponsePanel>(panel).floating, isTrue);
      final workspace = tester.getRect(find.byType(AppStudyLayout));
      final handle = find.bySemanticsLabel('拖动调整讲题结束面板高度');
      await tester.tap(handle);
      await h.settle(6);
      expect(tester.getSize(dock).height, AppSizes.minTouchTarget);
      expect(find.text('再拍一道').hitTestable(), findsNothing);
      expect(tester.getRect(find.byType(AppStudyLayout)), workspace);
      expect(
        tester.getRect(find.byType(AppFab)).bottom,
        lessThan(tester.getRect(dock).top),
        reason: '完成态草稿纸入口完整避开收起的结束面板',
      );
      expect(find.byType(AppFab).hitTestable(), findsOneWidget);
      await tester.tap(handle);
      await h.settle(6);
      await tester.drag(handle, const Offset(0, -1000));
      await h.settle(6);
      expect(tester.getSize(dock).height, greaterThanOrEqualTo(rect.height));
      expect(
        tester.getSize(dock).height,
        lessThanOrEqualTo(size.height * AppSizes.tutorDockMaxShare),
      );
      expect(tester.getRect(find.byType(AppStudyLayout)), workspace);
      await tester.ensureVisible(find.text('再拍一道'));
      await h.settle(6);
      expect(find.text('再拍一道').hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('再拍一道'));
      await h.settle(8);
      expect(h.location, AppRoutes.capture);
      await h.finish();
    });
  }

  testWidgets('练习转讲题：原有继续练习入口保留，回首页按钮不出现', (tester) async {
    final h = await openCompletedTutor(tester, fromPractice: true);
    expect(find.text('继续练习'), findsOneWidget);
    expect(find.text('回到首页'), findsNothing);
    expect(find.text('再拍一道'), findsNothing);
    expect(find.byType(AppTutorCompletionDock), findsOneWidget);
    await tester.tap(find.text('继续练习'));
    await h.settle(8);
    expect(find.byType(TutorCompletionOverlay), findsNothing);
    await h.finish();
  });

  testWidgets('减少动态效果：完成内容直接出现，折叠、展开和回首页可用', (tester) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    final h = await openCompletedTutor(tester);
    final handle = find.bySemanticsLabel('拖动调整讲题结束面板高度');
    await tester.tap(handle);
    await h.settle(2);
    expect(
      tester.getSize(find.byType(AppTutorCompletionDock)).height,
      AppSizes.minTouchTarget,
    );
    await tester.tap(handle);
    await h.settle(2);
    await tester.tap(find.text('回到首页'));
    await h.settle(8);
    expect(h.location, AppRoutes.home);
    expect(tester.takeException(), isNull);
    await h.finish();
  });
}
