import 'package:aiclass_pad/app/router/app_routes.dart';
import 'package:aiclass_pad/design_system/design_system.dart';
import 'package:aiclass_pad/features/graph/presentation/graph_selection.dart';
import 'package:aiclass_pad/features/graph/presentation/widgets/graph_map.dart';
import 'package:aiclass_pad/features/graph/presentation/widgets/graph_stage.dart';
import 'package:aiclass_pad/features/graph/presentation/widgets/skill_map.dart';
import 'package:aiclass_pad/shared/domain/enums.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/app_harness.dart';
import '../../support/graph_controls.dart';

Future<AppHarness> openMap(
  WidgetTester tester, {
  required bool chapters,
  bool all = false,
}) async {
  final h = AppHarness(tester);
  await h.start(grade: Grade.grade7, demoData: false);
  h.go(AppRoutes.graph);
  await h.settle(24);
  await clearGraphSelection(h);
  if (chapters) {
    await tester.tap(find.text('展开细则'));
    await h.settle(24);
  }
  if (all) await selectGraphOption(tester, h, '全部');
  return h;
}

Finder mapOf(bool chapters) => find.byType(chapters ? GraphMap : SkillMap);
Finder nodeName(bool chapters, String name) =>
    find.descendant(of: mapOf(chapters), matching: find.text(name));

void main() {
  for (final scope in [
    (chapters: false, all: false, label: '局部细则'),
    (chapters: false, all: true, label: '全目录细则'),
    (chapters: true, all: false, label: '章级'),
  ]) {
    final chapters = scope.chapters;
    final label = scope.label;
    final first = chapters ? '有理数' : '正数与负数';
    final second = chapters
        ? '有理数的运算'
        : scope.all
        ? '有理数的分类'
        : '有理数的实际意义';

    testWidgets('$label：流光层显隐和快速改选不移交节点动画状态', (tester) async {
      final h = await openMap(tester, chapters: chapters, all: scope.all);
      final orbs = find.descendant(
        of: mapOf(chapters),
        matching: find.byType(HubGraphOrb),
      );
      final initialStates = tester.stateList(orbs).toList();
      await tester.tap(nodeName(chapters, first));
      await tester.pump();
      expect(
        tester.stateList(orbs).toList(),
        initialStates,
        reason: '插入流光层不能改变节点身份',
      );
      await tester.pump(const Duration(milliseconds: 80));
      h.container.read(graphSelectionProvider.notifier).select(null);
      await tester.pump();
      expect(
        tester.stateList(orbs).toList(),
        initialStates,
        reason: '移除流光层不能把选中态移到后一个节点',
      );
      for (var frame = 0; frame < 12; frame++) {
        final transforms = tester
            .widgetList<Transform>(
              find.descendant(
                of: mapOf(chapters),
                matching: find.byKey(HubGraphOrb.scaleKey),
              ),
            )
            .toList();
        for (var i = 1; i < transforms.length; i++) {
          expect(
            transforms[i].transform.storage[0],
            1,
            reason: '非选中节点第 $i 个在第 $frame 帧不能放大',
          );
        }
        await tester.pump(const Duration(milliseconds: 16));
      }
      await h.settle(24);
      expect(
        tester
            .widgetList<Transform>(
              find.descendant(
                of: mapOf(chapters),
                matching: find.byKey(HubGraphOrb.scaleKey),
              ),
            )
            .every((transform) => transform.transform.storage[0] == 1),
        isTrue,
        reason: '取消后原选中节点也回到正常大小',
      );
      await tester.tap(nodeName(chapters, first));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 16));
      await tester.tap(nodeName(chapters, second));
      await tester.pump();
      expect(tester.stateList(orbs).toList(), initialStates);
      final selected = tester
          .widgetList<HubGraphOrb>(orbs)
          .where((orb) => orb.selected);
      expect(selected, hasLength(1), reason: '改选由节点点击处理，不被背景点击吞掉');
      final expectedId = chapters
          ? tester
                .widget<GraphMap>(mapOf(true))
                .points
                .values
                .firstWhere((point) => point.name == second)
                .id
          : tester
                .widget<SkillMap>(mapOf(false))
                .catalog
                .all
                .firstWhere((skill) => skill.name == second)
                .id;
      expect(h.container.read(graphSelectionProvider), expectedId);
      await tester.pump(const Duration(milliseconds: 16));
      await tester.tap(nodeName(chapters, second));
      await tester.pump();
      expect(
        h.container.read(graphSelectionProvider),
        isNull,
        reason: '再次点击当前节点立即取消',
      );
      await h.finish();
    });

    testWidgets('$label：选中后第一下空白点击立即取消，按下停止镜头', (tester) async {
      final h = await openMap(tester, chapters: chapters, all: scope.all);
      final viewer = find.descendant(
        of: mapOf(chapters),
        matching: find.byType(InteractiveViewer),
      );
      for (final delay in [0, 16, 80, 300]) {
        await tester.tap(nodeName(chapters, second));
        await tester.pump();
        // 建立动画的首个时钟帧，随后推进的时间才真正落在镜头移动过程中。
        await tester.pump();
        await tester.pump(Duration(milliseconds: delay));
        expect(h.container.read(graphSelectionProvider), isNotNull);
        final gesture = await tester.startGesture(
          tester.getTopLeft(viewer) + const Offset(40, 40),
        );
        final transform = tester
            .widget<InteractiveViewer>(viewer)
            .transformationController!;
        final atDown = transform.value.clone();
        await tester.pump(const Duration(milliseconds: 80));
        expect(transform.value, atDown, reason: '镜头不能在按下到抬起之间继续移动');
        await gesture.up();
        await tester.pump();
        expect(
          h.container.read(graphSelectionProvider),
          isNull,
          reason: '选中后 $delay ms 的第一次空白点击即生效',
        );
        await h.settle(24);
      }
      await h.finish();
    });
  }

  testWidgets('全目录章区背景可以取消，详情内部点击保留选择', (tester) async {
    final h = await openMap(tester, chapters: true);
    await tester.tap(nodeName(true, '有理数'));
    await h.settle(24);
    final selected = h.container.read(graphSelectionProvider);
    final panel = find.byWidgetPredicate(
      (w) => w is HubPanel && w.style == HubPanelStyle.overlay,
    );
    await tester.tapAt(tester.getTopLeft(panel) + const Offset(80, 40));
    await tester.pump();
    expect(
      h.container.read(graphSelectionProvider),
      selected,
      reason: '详情内部留白不应取消',
    );
    final viewer = find.descendant(
      of: mapOf(true),
      matching: find.byType(InteractiveViewer),
    );
    final map = tester.widget<GraphMap>(mapOf(true));
    final matrix = tester
        .widget<InteractiveViewer>(viewer)
        .transformationController!
        .value;
    final point = map.layout.zones.first.bounds.topCenter + const Offset(0, 4);
    await tester.tapAt(
      tester.getTopLeft(viewer) + MatrixUtils.transformPoint(matrix, point),
    );
    await tester.pump();
    expect(
      h.container.read(graphSelectionProvider),
      isNull,
      reason: '章区背景不能挡住空白点击',
    );
    await h.finish();
  });

  testWidgets('选中时拖动、双指缩放继续工作，不触发取消或主导航翻页', (tester) async {
    final h = await openMap(tester, chapters: false);
    await tester.tap(nodeName(false, '数轴'));
    await h.settle(24);
    final selected = h.container.read(graphSelectionProvider);
    final viewer = find.byType(InteractiveViewer);
    final transform = tester
        .widget<InteractiveViewer>(viewer)
        .transformationController!;
    final before = transform.value.clone();
    final origin = tester.getTopLeft(viewer) + const Offset(100, 100);
    await tester.dragFrom(origin, const Offset(80, 30));
    await tester.pump();
    expect(transform.value, isNot(before), reason: '单指拖动仍能平移');
    expect(h.container.read(graphSelectionProvider), selected);
    final scale = transform.value.storage[0];
    final a = await tester.startGesture(origin, pointer: 1);
    final b = await tester.startGesture(
      origin + const Offset(160, 0),
      pointer: 2,
    );
    await tester.pump();
    for (var i = 1; i <= 4; i++) {
      await a.moveTo(origin - Offset(i * 12.0, 0));
      await b.moveTo(origin + Offset(160 + i * 12.0, 0));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await a.up();
    await b.up();
    await tester.pump();
    expect(transform.value.storage[0], greaterThan(scale));
    expect(h.container.read(graphSelectionProvider), selected);
    expect(h.location, AppRoutes.graph);
    expect(find.byType(GraphNodeArea), findsOneWidget);
    await h.finish();
  });
}
