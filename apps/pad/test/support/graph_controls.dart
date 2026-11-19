import 'package:aiclass_pad/design_system/design_system.dart';
import 'package:aiclass_pad/features/graph/presentation/graph_selection.dart';
import 'package:aiclass_pad/features/graph/presentation/widgets/graph_map.dart';
import 'package:aiclass_pad/features/graph/presentation/widgets/graph_mastery_overview.dart';
import 'package:aiclass_pad/features/graph/presentation/widgets/skill_map.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'app_harness.dart';

Future<void> clearGraphSelection(AppHarness h) async {
  final overview = find.byType(GraphMasteryOverview);
  final overlay = find.byWidgetPredicate(
    (w) => w is HubPanel && w.style == HubPanelStyle.overlay,
  );
  if (overview.evaluate().isNotEmpty && overlay.evaluate().isEmpty) {
    Navigator.of(h.tester.element(overview)).pop();
  } else {
    h.container.read(graphSelectionProvider.notifier).select(null);
  }
  await h.settle(16);
}

Future<void> selectGraphOption(
  WidgetTester tester,
  AppHarness harness,
  String option,
) async {
  final view = option == '地图' || option == '列表';
  final trigger = find.byKey(
    ValueKey(view ? 'graph-view-select' : 'graph-grade-select'),
  );
  await tester.ensureVisible(trigger);
  await harness.settle(4);
  await tester.tap(trigger);
  await harness.settle(6);
  await tester.tap(find.text(option).last);
  await harness.settle(12);
}

Future<void> dismissGraphDetails(WidgetTester tester) async {
  final chapters = find.byType(GraphMap);
  if (chapters.evaluate().isNotEmpty) {
    final map = tester.widget<GraphMap>(chapters);
    await tester.tap(
      find
          .descendant(
            of: chapters,
            matching: find.text(map.nameOf(map.selected!)),
          )
          .first,
    );
  } else {
    final skills = find.byType(SkillMap);
    final map = tester.widget<SkillMap>(skills);
    await tester.tap(
      find
          .descendant(
            of: skills,
            matching: find.text(map.catalog.nameOf(map.selected!)),
          )
          .first,
    );
  }
}

double nodeOpacity(WidgetTester tester, Finder name) {
  final color = tester.widget<Text>(name.first).style!.color!;
  return color.a / HubPalette.onHub.a;
}
