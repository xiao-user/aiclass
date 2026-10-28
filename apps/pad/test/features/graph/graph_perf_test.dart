import 'dart:math' as math;

import 'package:aiclass_pad/app/router/app_routes.dart';
import 'package:aiclass_pad/design_system/design_system.dart';
import 'package:aiclass_pad/features/graph/graph.dart'
    show graphReturnFocusProvider;
import 'package:aiclass_pad/features/graph/presentation/widgets/graph_map.dart';
import 'package:aiclass_pad/features/graph/presentation/widgets/skill_map.dart';
import 'package:aiclass_pad/features/learning/learning.dart';
import 'package:aiclass_pad/shared/domain/enums.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/app_harness.dart';
import '../../support/graph_controls.dart';

/// 图谱的性能守卫：不需要设备、证明的是**结构**（谁会重画、建多少、画不画）。
/// 毫秒要在真机上量，见 docs/tech/performance.md 第 5 节。
void main() {
  /// [root] 下面（含自己）所有重绘边界，深度优先。
  Iterable<RenderRepaintBoundary> boundariesUnder(RenderObject root) sync* {
    if (root is RenderRepaintBoundary) yield root;
    final found = <RenderObject>[];
    root.visitChildren(found.add);
    for (final child in found) {
      yield* boundariesUnder(child);
    }
  }

  bool paintsEdges(RenderObject root) {
    if (root is RenderCustomPaint &&
        root.painter.runtimeType.toString() == '_EdgesPainter') {
      return true;
    }
    var found = false;
    root.visitChildren((child) => found = found || paintsEdges(child));
    return found;
  }

  /// 画布的两层：`InteractiveViewer` 里的整张地图，和其中画连线的那一层。
  ({RenderRepaintBoundary map, RenderRepaintBoundary edges}) layers(
    WidgetTester tester,
  ) {
    final viewer = tester.renderObject(find.byType(InteractiveViewer));
    final all = boundariesUnder(viewer).toList();
    final map = all.first;
    final edges = all.skip(1).firstWhere(paintsEdges);
    return (map: map, edges: edges);
  }

  /// 这一层自己录的图片层（不含里面嵌套的重绘边界，它们是别的层）：这一层重画一次就换一批新的，
  /// 不重画就还是同一批。
  List<Layer> pictures(RenderRepaintBoundary boundary) => [
    for (
      Layer? layer = boundary.debugLayer?.firstChild;
      layer != null;
      layer = layer.nextSibling
    )
      if (layer is PictureLayer) layer,
  ];

  bool same(List<Layer> a, List<Layer> b) =>
      a.length == b.length &&
      [for (var i = 0; i < a.length; i++) identical(a[i], b[i])]
          .every((e) => e);

  Future<void> openGraph(
    WidgetTester tester,
    AppHarness h, {
    Grade grade = Grade.grade7,
  }) async {
    await h.start(grade: grade);
    h.go(AppRoutes.graph);
    await h.settle(24);
    await clearGraphSelection(h);
  }

  group('平移与反馈动画不重画整张图', () {
    testWidgets('局部细则图：平移 / 缩放时整张地图和连线两层都不重画', (tester) async {
      final h = AppHarness(tester);
      await openGraph(tester, h);
      final (:map, :edges) = layers(tester);
      final mapBefore = pictures(map);
      final edgesBefore = pictures(edges);
      expect(mapBefore, isNotEmpty, reason: '地图那一层自己录了东西（章区、名称）');
      expect(edgesBefore, isNotEmpty, reason: '连线那一层画着线');

      final viewer = find.byType(InteractiveViewer);
      for (var i = 0; i < 4; i++) {
        await tester.dragFrom(
          tester.getCenter(viewer),
          Offset(i.isEven ? 60 : -60, i.isEven ? 30 : -30),
        );
        await h.settle(3);
      }
      expect(
        same(pictures(map), mapBefore),
        isTrue,
        reason: '平移只动这一层的变换，里面的 22 个节点和连线不重新录制',
      );
      expect(same(pictures(edges), edgesBefore), isTrue);
      await h.finish();
    });

    testWidgets('选中一个节点：流光和光带演着的时候，整张地图一帧都不重画', (tester) async {
      final h = AppHarness(tester);
      await openGraph(tester, h);
      final map = layers(tester).map;
      await tester.tap(find.text('有理数的实际意义'));
      await h.settle(6);
      final settled = pictures(map);
      // 流光（球边缘 3 圈）和连线光带（2 圈）在这段时间里演
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(tester.binding.hasScheduledFrame, isTrue, reason: '反馈还在演');
      expect(
        same(pictures(map), settled),
        isTrue,
        reason: '球和光带各有自己的重绘边界，演的时候地图那一层不重画',
      );
      await h.finish();
    });

    testWidgets('只有节点变淡（薄弱点筛选）：连线那一层不重画，节点那一层重画', (tester) async {
      final h = AppHarness(tester);
      await openGraph(tester, h);
      final (:map, :edges) = layers(tester);
      final mapBefore = pictures(map);
      final edgesBefore = pictures(edges);
      final name = find.descendant(
        of: find.byType(SkillMap),
        matching: find.text('有理数的实际意义'),
      );
      expect(nodeOpacity(tester, name), 1);
      await tester.tap(find.text('薄弱点'));
      await h.settle(8);
      expect(nodeOpacity(tester, name), lessThan(1), reason: '没学过的节点淡出了');
      expect(
        same(pictures(map), mapBefore),
        isFalse,
        reason: '节点变淡了，节点那一层要重画（说明这次确实重建了）',
      );
      expect(
        same(pictures(edges), edgesBefore),
        isTrue,
        reason: '连线的输入没有变：shouldRepaint 按内容比较，重建不等于重画',
      );
      await h.finish();
    });

    testWidgets('章级图：平移不重画，连线自成一层', (tester) async {
      final h = AppHarness(tester);
      await h.start(grade: Grade.grade9);
      h.go(AppRoutes.graph);
      await h.settle(24);
      await clearGraphSelection(h);
      await tester.tap(find.text('展开细则'));
      await h.settle(24);
      expect(find.byType(GraphMap), findsOneWidget);
      final (:map, :edges) = layers(tester);
      final mapBefore = pictures(map);
      final edgesBefore = pictures(edges);
      await tester.dragFrom(
        tester.getCenter(find.byType(InteractiveViewer)),
        const Offset(-80, -20),
      );
      await h.settle(4);
      expect(same(pictures(map), mapBefore), isTrue);
      expect(same(pictures(edges), edgesBefore), isTrue);

      // 只换了节点的变淡（薄弱点筛选）：连线的输入没变，不重画；节点重画
      // 九年级上学期的几章（年级筛选下本来就亮着）
      final nameOf = h.container.read(kpNameProvider);
      final names = [
        for (final id in [
          'm9a-quadratic-function',
          'm9a-quadratic-eq',
          'm9a-circle',
        ])
          nameOf(id),
      ];
      double lowest() => names
          .map(
            (n) => nodeOpacity(
              tester,
              find.descendant(
                of: find.byType(GraphMap),
                matching: find.text(n),
              ),
            ),
          )
          .reduce(math.min);
      expect(lowest(), 1);
      final mapPan = pictures(map);
      final edgesPan = pictures(edges);
      await tester.tap(find.text('薄弱点'));
      await h.settle(8);
      expect(lowest(), lessThan(1), reason: '没学过的章淡出了');
      expect(same(pictures(map), mapPan), isFalse, reason: '节点变了要重画');
      expect(same(pictures(edges), edgesPan), isTrue, reason: '连线没变，不重画');
      await h.finish();
    });
  });

  group('全目录只建看得见的节点', () {
    Future<void> openCatalog(WidgetTester tester, AppHarness h) async {
      await openGraph(tester, h);
      await selectGraphOption(tester, h, '全部');
      await h.settle(24);
      expect(
        tester.widget<SkillMap>(find.byType(SkillMap)).layout.nodes,
        hasLength(285),
      );
    }

    int orbs() => find.byType(HubGraphOrb).evaluate().length;

    bool hasEdges(WidgetTester tester) =>
        paintsEdges(tester.renderObject(find.byType(InteractiveViewer)));

    TransformationController controllerOf(WidgetTester tester) => tester
        .widget<InteractiveViewer>(find.byType(InteractiveViewer))
        .transformationController!;

    testWidgets('一屏的节点不超过 90 个（共 285 个），平移到别处也一样', (tester) async {
      final h = AppHarness(tester);
      await openCatalog(tester, h);
      final first = orbs();
      expect(first, inInclusiveRange(1, 90), reason: '285 个里只建看得见的和外扩一格');
      final viewer = find.byType(InteractiveViewer);
      for (var i = 0; i < 6; i++) {
        await tester.dragFrom(tester.getCenter(viewer), const Offset(0, -260));
        await h.settle(4);
        expect(orbs(), inInclusiveRange(1, 90), reason: '往下平移第 ${i + 1} 次');
      }
      await h.finish();
    });

    testWidgets('平移到别处，那里的节点建出来，原来那边的撤掉', (tester) async {
      final h = AppHarness(tester);
      await openCatalog(tester, h);
      final catalog = tester.widget<SkillMap>(find.byType(SkillMap));
      final names = {
        for (final skill in catalog.catalog.all) skill.id: skill.name,
      };
      final topLeft = catalog.layout.nodes.entries
          .reduce((a, b) => a.value.top <= b.value.top ? a : b)
          .key;
      final bottom = catalog.layout.nodes.entries
          .reduce((a, b) => a.value.bottom >= b.value.bottom ? a : b)
          .key;
      expect(find.text(names[topLeft]!), findsWidgets, reason: '一开始从最上面看起');
      expect(find.text(names[bottom]!), findsNothing, reason: '最下面那个还没建');
      // 直接把视口挪到最下面（和一路平移过去等价）
      final controller = controllerOf(tester);
      final scale = controller.value.storage[0];
      final target = catalog.layout.nodes[bottom]!;
      controller.value = Matrix4.identity()
        ..translateByDouble(
          -target.left * scale + 40,
          -target.top * scale + 40,
          0,
          1,
        )
        ..scaleByDouble(scale, scale, 1, 1);
      await h.settle(4);
      expect(find.text(names[bottom]!), findsWidgets, reason: '平移到那里就建出来');
      expect(orbs(), inInclusiveRange(1, 90));
      await h.finish();
    });

    testWidgets('缩到 0.45 以下只剩章，不建节点和连线；放大到 0.5 才回来（防抖）', (tester) async {
      final h = AppHarness(tester);
      await openCatalog(tester, h);
      expect(orbs(), greaterThan(0));
      expect(hasEdges(tester), isTrue);
      final controller = controllerOf(tester);
      void zoomTo(double scale) {
        controller.value = Matrix4.identity()
          ..scaleByDouble(scale, scale, 1, 1);
      }

      zoomTo(0.44);
      await h.settle(4);
      expect(orbs(), 0, reason: '缩得很小只画章');
      expect(hasEdges(tester), isFalse);
      expect(
        find.descendant(
          of: find.byType(SkillMap),
          matching: find.textContaining('第'),
        ),
        findsWidgets,
        reason: '章区和章名还在',
      );

      zoomTo(0.47);
      await h.settle(4);
      expect(orbs(), 0, reason: '0.45 到 0.5 之间保持原样，不来回闪');
      zoomTo(0.5);
      await h.settle(4);
      expect(orbs(), inInclusiveRange(1, 90));
      expect(hasEdges(tester), isTrue);

      zoomTo(0.47);
      await h.settle(4);
      expect(orbs(), greaterThan(0), reason: '放大回来之后 0.47 仍然显示');
      await h.finish();
    });

    testWidgets('局部图（一章加它的先学）不裁剪：每个细则都建', (tester) async {
      final h = AppHarness(tester);
      await openGraph(tester, h);
      final map = tester.widget<SkillMap>(find.byType(SkillMap));
      expect(map.local, isTrue);
      final ownOrbs = map.layout.nodes.values
          .where((rect) => !SkillLayout.isForeignRow(rect))
          .length;
      expect(orbs(), ownOrbs);
      // 缩得再小也照常显示（局部图小，不需要语义缩放）
      final controller = controllerOf(tester);
      controller.value = Matrix4.identity()..scaleByDouble(0.4, 0.4, 1, 1);
      await h.settle(4);
      expect(orbs(), ownOrbs);
      await h.finish();
    });
  });

  group('变淡不开离屏层', () {
    testWidgets(
      '选中一个节点，其余变淡：地图里没有 Opacity / AnimatedOpacity / FadeTransition',
      (tester) async {
        final h = AppHarness(tester);
        await openGraph(tester, h);
        await selectGraphOption(tester, h, '全部');
        await h.settle(24);
        await tester.tap(find.text('数轴').first);
        await h.settle(24);
        final map = find.byType(SkillMap);
        for (final type in [Opacity, AnimatedOpacity, FadeTransition]) {
          expect(
            find.descendant(
              of: map,
              matching: find.byWidgetPredicate((w) => w.runtimeType == type),
            ),
            findsNothing,
            reason: '$type 每个变淡的节点一个离屏层',
          );
        }
        // 被淡出的节点确实淡了：名称字的透明度小于 1
        final dimmed = find
            .descendant(of: map, matching: find.byType(Text))
            .evaluate()
            .map((e) => (e.widget as Text).style?.color)
            .whereType<Color>()
            .where(
              (c) =>
                  c.a < HubPalette.onHub.a && c.a > 0 && c != HubPalette.onHub,
            );
        expect(dimmed, isNotEmpty);
        await h.finish();
      },
    );
  });

  group('盖在后面的图谱页不随数据重建', () {
    testWidgets('翻到别的页之后学情变了：图谱页不重建；翻回来补一次', (tester) async {
      final h = AppHarness(tester);
      await openGraph(tester, h);
      final shown = tester.widget<SkillMap>(find.byType(SkillMap));
      final before = shown.snapshot;
      expect(before, isNotNull);

      h.go(AppRoutes.practice);
      await h.settle(24);
      await h.practiced({
        'm7a-rational': [PracticeOutcome.independent],
      });
      await h.settle(12);
      final fresh = h.container.read(learningSnapshotProvider).value;
      expect(identical(fresh, before), isFalse, reason: '学情确实变了，这个测试才有意义');

      final hidden = tester.widget<SkillMap>(
        find.byType(SkillMap, skipOffstage: false),
      );
      expect(
        identical(hidden.snapshot, before),
        isTrue,
        reason: '盖在后面不重建：地图拿到的还是翻走之前的学情',
      );

      h.go(AppRoutes.graph);
      await h.settle(24);
      final back = tester.widget<SkillMap>(find.byType(SkillMap));
      expect(
        identical(back.snapshot, fresh),
        isTrue,
        reason: '回到前台补一次：拿到最新的学情',
      );
      await h.finish();
    });

    testWidgets('翻走期间练习带回了定位（当时图谱里没选中任何点）：翻回来按它定位', (tester) async {
      final h = AppHarness(tester);
      await openGraph(tester, h, grade: Grade.grade9);
      expect(find.text('二次函数 · 13 个细则'), findsNothing);
      h.go(AppRoutes.practice);
      await h.settle(24);
      // 做完一组，点「看图谱」：先带回定位再跳过来（此时图谱是盖在后面的）
      h.container
          .read(graphReturnFocusProvider.notifier)
          .focus(
            const MasteryChange(
              kpId: 'm9a-quadratic-function',
              before: 0.4,
              after: 0.55,
              statusBefore: KpStatus.learning,
              statusAfter: KpStatus.learning,
            ),
          );
      await h.settle(6);
      h.go(AppRoutes.graph);
      await h.settle(24);
      expect(
        find.text('二次函数 · 13 个细则'),
        findsOneWidget,
        reason: '期间没有选中点、学情也没变，只有定位变了——回到前台也要按它重建',
      );
      await h.finish();
    });

    testWidgets('翻走又翻回来、期间什么都没变：连这一次重建也省了', (tester) async {
      final h = AppHarness(tester);
      await openGraph(tester, h);
      final before = tester.widget<SkillMap>(find.byType(SkillMap));
      h.go(AppRoutes.practice);
      await h.settle(24);
      h.go(AppRoutes.graph);
      await h.settle(24);
      final after = tester.widget<SkillMap>(find.byType(SkillMap));
      expect(
        identical(after, before),
        isTrue,
        reason: '数据没变就沿用同一个地图控件，不重新建 22 个节点',
      );
      await h.finish();
    });
  });
}
