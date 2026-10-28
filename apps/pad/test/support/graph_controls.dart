import 'package:aiclass_pad/design_system/design_system.dart';
import 'package:aiclass_pad/features/graph/presentation/graph_selection.dart';
import 'package:aiclass_pad/features/graph/presentation/widgets/graph_map.dart';
import 'package:aiclass_pad/features/graph/presentation/widgets/graph_mastery_overview.dart';
import 'package:aiclass_pad/features/graph/presentation/widgets/skill_map.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'app_harness.dart';

/// 手动节点交互的测试先关闭已验证的默认详情，再执行各自的点击场景。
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

/// 通过真实下拉菜单切换年级或显示方式，不绕过页面的交互。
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

/// 再点当前选中的节点收起详情，浮层不再单独提供关闭按钮。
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

/// 地图上一个节点的不透明度。变淡在绘制时乘进颜色（球的 `opacity`、名称字的透明度），不再有
/// `AnimatedOpacity` 这样的离屏层，所以用名称字的颜色透明度换算（没变淡就是 1）。
/// [name] 是节点名称的 `Finder`（取第一个）。
double nodeOpacity(WidgetTester tester, Finder name) {
  final color = tester.widget<Text>(name.first).style!.color!;
  return color.a / HubPalette.onHub.a;
}
