import 'package:aiclass_pad/app/router/app_routes.dart';
import 'package:aiclass_pad/design_system/design_system.dart';
import 'package:aiclass_pad/features/graph/presentation/graph_selection.dart';
import 'package:aiclass_pad/features/graph/presentation/widgets/skill_map.dart';
import 'package:aiclass_pad/features/learning/learning.dart';
import 'package:aiclass_pad/shared/domain/enums.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/app_harness.dart';
import '../../support/graph_controls.dart';

void main() {
  testWidgets('窄窗口默认选中打开底部详情，关闭后不自动再弹', (tester) async {
    final h = AppHarness(tester);
    await h.start(
      grade: Grade.grade7,
      demoData: false,
      size: const Size(700, 1000),
    );
    h.go(AppRoutes.graph);
    await h.settle(30);
    expect(
      h.container.read(graphSelectionProvider),
      'm7a-rational.positive-negative',
    );
    expect(find.text('练这个细则').hitTestable(), findsOneWidget);
    await clearGraphSelection(h);
    await h.settle(24);
    expect(h.container.read(graphSelectionProvider), isNull);
    expect(find.text('练这个细则'), findsNothing);
    await h.finish();
  });

  testWidgets('首次进入无记录选当前范围第一细则，手动取消后不因重建或新证据抢回', (tester) async {
    final h = AppHarness(tester);
    await h.start(grade: Grade.grade7, demoData: false);
    h.go(AppRoutes.graph);
    await h.settle(24);
    expect(
      h.container.read(graphSelectionProvider),
      'm7a-rational.positive-negative',
    );
    expect(find.text('练这个细则'), findsOneWidget);
    expect(
      tester
          .widgetList<HubGraphOrb>(find.byType(HubGraphOrb))
          .where((w) => w.selected),
      hasLength(1),
    );
    await dismissGraphDetails(tester);
    await h.settle(24);
    await h.practiced({
      'm7a-rational': [PracticeOutcome.independent],
    });
    await h.settle(24);
    expect(h.container.read(graphSelectionProvider), isNull);
    await selectGraphOption(tester, h, '列表');
    expect(h.container.read(graphSelectionProvider), isNull);
    await h.finish();
  });

  testWidgets('最近学习章跨年级时同步筛选并选中，从练习返回替换为对应点', (tester) async {
    final h = AppHarness(tester);
    await h.start(grade: Grade.grade9, demoData: false);
    final repository = h.container.read(learningRepositoryProvider);
    await tester.runAsync(
      () => repository.saveMastery([
        KpMastery(
          kpId: 'm7a-rational',
          theta: 0,
          n: 3,
          lastAt: DateTime(2026, 10, 26),
        ),
      ]),
    );
    h.go(AppRoutes.graph);
    await h.settle(24);
    expect(
      h.container.read(graphSelectionProvider),
      'm7a-rational.positive-negative',
    );
    expect(
      tester.widget<SkillMap>(find.byType(SkillMap)).gradeFilter,
      Grade.grade7,
    );
    h.go(AppRoutes.practice);
    await h.settle(12);
    h.container
        .read(graphReturnFocusProvider.notifier)
        .focus(
          const MasteryChange(
            kpId: 'm9a-quadratic-eq',
            before: .4,
            after: .6,
            statusBefore: KpStatus.learning,
            statusAfter: KpStatus.learning,
          ),
        );
    await h.settle(12);
    expect(find.text('为什么'), findsNothing, reason: '隐藏图谱不弹出详情');
    h.go(AppRoutes.graph);
    await h.settle(24);
    expect(
      h.container.read(graphSelectionProvider),
      'm9a-quadratic-eq.quad-eq-concept',
    );
    expect(
      tester.widget<SkillMap>(find.byType(SkillMap)).gradeFilter,
      Grade.grade9,
    );
    await h.finish();
  });
}
