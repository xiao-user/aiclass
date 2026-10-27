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

/// 展开细则的局部图：一章的细则 + 别的章的先学（左边的「先要会」）、跳转后的「返回」、「学完之后」。
void main() {
  /// 练习返回图谱：局部图换到这一章（年级、学期也跟着换）。
  Future<void> focusChapter(AppHarness h, String kpId) async {
    h.container
        .read(graphReturnFocusProvider.notifier)
        .focus(
          MasteryChange(
            kpId: kpId,
            before: 0.4,
            after: 0.55,
            statusBefore: KpStatus.learning,
            statusAfter: KpStatus.learning,
          ),
        );
    await h.settle(24);
  }

  Future<AppHarness> open(
    WidgetTester tester, {
    Grade grade = Grade.grade9,
    Size size = const Size(1180, 820),
    Map<String, List<PracticeOutcome>>? practiced,
  }) async {
    final h = AppHarness(tester);
    await h.start(grade: grade, size: size, demoData: false);
    if (practiced != null) await h.practiced(practiced, difficulty: 3);
    h.go(AppRoutes.graph);
    await h.settle(24);
    await clearGraphSelection(h);
    return h;
  }

  SkillMap skillMap(WidgetTester tester) =>
      tester.widget<SkillMap>(find.byType(SkillMap));

  Finder inMap(String text) =>
      find.descendant(of: find.byType(SkillMap), matching: find.text(text));

  double opacityOf(WidgetTester tester, String name) => tester
      .widget<AnimatedOpacity>(
        find
            .ancestor(of: inMap(name), matching: find.byType(AnimatedOpacity))
            .first,
      )
      .opacity;

  /// 标题那一行里的某个按钮（上一章 / 下一章）。
  AppIconButton arrow(WidgetTester tester, String tooltip) =>
      tester.widget<AppIconButton>(
        find.byWidgetPredicate(
          (w) => w is AppIconButton && w.tooltip == tooltip,
        ),
      );

  HubEdgeFade fade(WidgetTester tester) =>
      tester.widget<HubEdgeFade>(find.byType(HubEdgeFade));

  Rect screenRectOf(WidgetTester tester, Rect layoutRect) {
    final viewer = find.byType(InteractiveViewer);
    final matrix = tester
        .widget<InteractiveViewer>(viewer)
        .transformationController!
        .value;
    return MatrixUtils.transformRect(
      matrix,
      layoutRect,
    ).shift(tester.getTopLeft(viewer));
  }

  testWidgets('先要会：别的章的先学放在左边，一行一个细则，按章分组、带章名和状态，装得进可视区域，不被年级压暗', (
    tester,
  ) async {
    final h = await open(
      tester,
      practiced: {'m8a-polynomial-mult': List.filled(3, PracticeOutcome.wrong)},
    );
    await focusChapter(h, 'm9a-quadratic-eq');
    await clearGraphSelection(h);
    final handle = tester.ensureSemantics();
    expect(find.text('一元二次方程 · 9 个细则'), findsOneWidget);
    expect(find.text('先要会'), findsOneWidget);

    // 五章、七个细则
    for (final chapter in ['一元一次方程', '一元一次方程的应用', '实数', '整式的乘法与因式分解', '二次根式']) {
      expect(inMap(chapter), findsOneWidget, reason: chapter);
    }
    for (final name in [
      '一元一次方程的概念',
      '审题设元列方程',
      '利用开方解方程',
      '多项式乘多项式',
      '完全平方公式',
      '公式法分解因式',
      '最简二次根式',
    ]) {
      expect(inMap(name).hitTestable(), findsOneWidget, reason: name);
    }

    // 章名读出状态；细则读出所在章
    expect(find.bySemanticsLabel('一元一次方程，未学'), findsOneWidget);
    expect(
      find.bySemanticsLabel(RegExp(r'^整式的乘法与因式分解，(卡点|学习中)$')),
      findsOneWidget,
    );
    expect(
      find.bySemanticsLabel('多项式乘多项式，暂无独立作答证据，所在章：整式的乘法与因式分解'),
      findsOneWidget,
    );
    handle.dispose();

    // 球形节点只有本章的九个细则；别章的先学是紧凑的行，没有球
    expect(
      find.descendant(
        of: find.byType(SkillMap),
        matching: find.byType(HubGraphOrb),
      ),
      findsNWidgets(9),
    );

    // 「先要会」在本章细则的左边；七年级、八年级的先学不因为年级筛选是九年级而压暗
    expect(
      tester.getRect(inMap('一元一次方程的概念')).right,
      lessThan(tester.getRect(inMap('一元二次方程的概念')).left),
    );
    for (final name in ['多项式乘多项式', '最简二次根式', '一元二次方程的概念', '直接开平方法']) {
      expect(opacityOf(tester, name), 1, reason: name);
    }

    // 整块「先要会」都在可视区域里：不需要拖，四边也没有渐隐
    final zone = skillMap(tester).layout.zones.single;
    final viewer = tester.getRect(find.byType(InteractiveViewer));
    final shown = screenRectOf(tester, zone.bounds);
    expect(viewer.inflate(1).contains(shown.topLeft), isTrue, reason: '$shown');
    expect(
      viewer.inflate(1).contains(shown.bottomRight),
      isTrue,
      reason: '$shown / $viewer',
    );
    final edges = fade(tester);
    expect(
      [edges.left, edges.top, edges.right, edges.bottom],
      [false, false, false, false],
    );
    await h.finish();
  });

  testWidgets('选中一个细则：它的先学（含别的章的）、后学照常亮，无关的淡出；取消选中全部恢复', (tester) async {
    final h = await open(tester);
    expect(opacityOf(tester, '最简二次根式'), 1);
    expect(opacityOf(tester, '直接开平方法'), 1);

    // 直接开平方法：先学是「一元二次方程的概念」和「利用开方解方程」（别的章），再往前是别的章的先学
    await tester.tap(inMap('直接开平方法'));
    await h.settle(30);
    for (final name in [
      '直接开平方法', // 它自己
      '一元二次方程的概念',
      '利用开方解方程',
      '一元一次方程的概念', // 先学的先学
      '多项式乘多项式',
      '配方法', // 后学（一直往后）
      '公式法',
      '根的判别式',
      '一元二次方程的应用',
    ]) {
      expect(opacityOf(tester, name), 1, reason: name);
    }
    // 别的分支：因式分解法、最简二次根式、审题设元列方程既不是它的先学也不是后学
    for (final name in ['最简二次根式', '因式分解法', '审题设元列方程']) {
      expect(opacityOf(tester, name), lessThan(1), reason: name);
    }

    await dismissGraphDetails(tester);
    await h.settle(30);
    expect(opacityOf(tester, '最简二次根式'), 1);
    expect(opacityOf(tester, '因式分解法'), 1);
    await h.finish();
  });

  testWidgets('点「先要会」里的细则：局部图换到它所在的章，标题旁出现「返回」，点它回来；上一章、下一章照常能点', (
    tester,
  ) async {
    final h = await open(tester);
    expect(find.text('返回 一元二次方程'), findsNothing);
    expect(arrow(tester, '上一个知识点').onPressed, isNull, reason: '本学期的第一章');

    await tester.tap(inMap('多项式乘多项式'));
    await h.settle(30);
    expect(find.text('整式的乘法与因式分解 · 12 个细则'), findsOneWidget);
    expect(find.text('返回 一元二次方程').hitTestable(), findsOneWidget);
    expect(
      h.container.read(graphSelectionProvider),
      'm8a-polynomial-mult.poly-multiply',
      reason: '选中的细则就在新的局部图里',
    );
    expect(find.text('练这个细则'), findsOneWidget);
    // 八年级的章不在九年级上学期的筛选范围里：上一章、下一章按全部目录的顺序走
    expect(arrow(tester, '上一个知识点').onPressed, isNotNull);
    expect(arrow(tester, '下一个知识点').onPressed, isNotNull);

    await tester.tap(find.text('返回 一元二次方程'));
    await h.settle(30);
    expect(find.text('一元二次方程 · 9 个细则'), findsOneWidget);
    expect(find.text('返回 一元二次方程'), findsNothing);
    expect(h.container.read(graphSelectionProvider), isNull);
    expect(find.text('练这个细则'), findsNothing);
    expect(arrow(tester, '上一个知识点').onPressed, isNull);
    await h.finish();
  });

  testWidgets('跳到别的章之后关掉详情，「返回」还在；用上一章、下一章换章就不再有「返回」', (tester) async {
    final h = await open(tester);
    await tester.tap(inMap('多项式乘多项式'));
    await h.settle(30);
    // 在新的章里再点本章的细则：还是从一元二次方程来的
    await tester.tap(inMap('单项式乘多项式'));
    await h.settle(30);
    expect(find.text('返回 一元二次方程'), findsOneWidget);
    await dismissGraphDetails(tester);
    await h.settle(30);
    expect(find.text('练这个细则'), findsNothing);
    expect(find.text('返回 一元二次方程'), findsOneWidget, reason: '关详情不结束这趟跳转');

    // 目录里整式的乘法与因式分解的下一章是分式
    await tester.tap(
      find.byWidgetPredicate(
        (w) => w is AppIconButton && w.tooltip == '下一个知识点',
      ),
    );
    await h.settle(30);
    expect(find.text('分式 · 12 个细则'), findsOneWidget);
    expect(find.text('返回 一元二次方程'), findsNothing);
    await h.finish();
  });

  testWidgets('详情面板：先学、后学排在说明下面、易错和例子上面；别的章的写上章名，点了换到那一章', (tester) async {
    final h = await open(tester, grade: Grade.grade7);
    await focusChapter(h, 'm7b-parallel-lines');
    expect(find.text('相交线与平行线 · 10 个细则'), findsOneWidget);

    await tester.tap(inMap('点到直线的距离'));
    await h.settle(30);
    final titles = [
      for (final title in ['先学', '学了它之后能学', '常见易错', '例子'])
        tester.getTopLeft(find.text(title)).dy,
    ];
    expect(titles, [...titles]..sort(), reason: '先学 → 后学 → 易错 → 例子');
    expect(titles.toSet(), hasLength(4));
    // 后学里别的章的细则写上章名
    expect(find.text('角平分线的性质与判定 · 全等三角形'), findsOneWidget);
    expect(find.text('直线与圆的位置关系 · 圆'), findsOneWidget);

    await tester.ensureVisible(find.text('直线与圆的位置关系 · 圆'));
    await tester.tap(find.text('直线与圆的位置关系 · 圆'));
    await h.settle(30);
    expect(find.text('圆 · 15 个细则'), findsOneWidget);
    expect(find.text('返回 相交线与平行线'), findsOneWidget);
    expect(
      h.container.read(graphSelectionProvider),
      'm9a-circle.line-circle-position',
    );
    await h.finish();
  });

  testWidgets('学完之后：全部后置章节单行横向滚动；点章节和返回仍可用', (tester) async {
    final h = await open(tester, grade: Grade.grade7);
    await focusChapter(h, 'm7b-parallel-lines');
    expect(find.text('学完之后'), findsOneWidget);
    // 全部后置章节在同一行，超出横向滚动，不再换行或收成 +N。
    final afterY = tester.getCenter(find.text('学完之后')).dy;
    for (final chapter in ['平面直角坐标系', '三角形', '全等三角形', '平行四边形', '圆', '相似']) {
      expect(find.text(chapter), findsOneWidget, reason: chapter);
      expect(tester.getCenter(find.text(chapter)).dy, closeTo(afterY, 0.1));
    }
    expect(find.text('+2'), findsNothing);
    await tester.ensureVisible(find.text('相似'));
    await h.settle(12);
    expect(find.text('相似').hitTestable(), findsOneWidget);

    // 后学入口已移到工具栏，详情面板打开时仍可操作，不占画布高度。
    final toolbar = find.byKey(const ValueKey('graph-filters'));
    expect(
      find.descendant(of: toolbar, matching: find.text('三角形')),
      findsOneWidget,
    );
    await tester.tap(inMap('点到直线的距离'));
    await h.settle(30);
    await tester.ensureVisible(find.text('三角形'));
    await h.settle(12);
    expect(find.text('三角形').hitTestable(), findsOneWidget);
    await tester.tap(find.text('三角形'));
    await h.settle(30);
    expect(find.text('三角形 · 10 个细则'), findsOneWidget);
    expect(find.text('返回 相交线与平行线'), findsOneWidget);
    expect(h.container.read(graphSelectionProvider), isNull);
    expect(arrow(tester, '上一个知识点').onPressed, isNotNull);
    expect(arrow(tester, '下一个知识点').onPressed, isNotNull);

    await tester.ensureVisible(find.text('返回 相交线与平行线'));
    await h.settle(12);
    await tester.tap(find.text('返回 相交线与平行线'));
    await h.settle(30);
    expect(find.text('相交线与平行线 · 10 个细则'), findsOneWidget);
    expect(find.text('返回 相交线与平行线'), findsNothing);
    await h.finish();
  });

  testWidgets('学完之后：没有别的章在它之后的章，不显示这一行', (tester) async {
    final h = await open(tester);
    await focusChapter(h, 'm9b-projection');
    expect(find.text('投影与视图 · 5 个细则'), findsOneWidget);
    expect(find.text('学完之后'), findsNothing);
    expect(find.text('返回 一元二次方程'), findsNothing);
    await h.finish();
  });

  testWidgets('窗口窄、图比窗口宽时：右边渐隐，往左拖之后左边也渐隐，拖到头右边就没了', (tester) async {
    final h = await open(tester, size: const Size(820, 1180));
    expect(find.text('一元二次方程 · 9 个细则'), findsOneWidget);
    var edges = fade(tester);
    expect(edges.right, isTrue, reason: '右边还有内容');
    expect(edges.left, isFalse);
    expect(edges.top, isFalse, reason: '高度装得下');
    expect(edges.bottom, isFalse);

    final center = tester.getCenter(find.byType(InteractiveViewer));
    await tester.dragFrom(center, const Offset(-120, 0));
    await h.settle(10);
    edges = fade(tester);
    expect(edges.left, isTrue, reason: '往右看了一点，左边也有内容');
    expect(edges.right, isTrue);

    for (var i = 0; i < 6; i++) {
      await tester.dragFrom(center, const Offset(-240, 0));
      await h.settle(4);
    }
    edges = fade(tester);
    expect(edges.right, isFalse, reason: '拖到最右边，右边没有内容了');
    expect(edges.left, isTrue);
    await h.finish();
  });

  testWidgets('局部图装不下时，还有内容的那一边渐隐；拖过去渐隐跟着换；装得下的图四边都不渐隐', (tester) async {
    final h = await open(
      tester,
      grade: Grade.grade7,
      size: const Size(1176, 706),
    );
    // 七个细则、没有先学：装得下
    var edges = fade(tester);
    expect(
      [edges.left, edges.top, edges.right, edges.bottom],
      [false, false, false, false],
    );

    // 圆：七个别章的先学加十五个细则，比可视区域高
    await focusChapter(h, 'm9a-circle');
    expect(find.text('圆 · 15 个细则'), findsOneWidget);
    edges = fade(tester);
    expect(edges.bottom, isTrue, reason: '下面还有内容');
    expect(edges.top, isFalse, reason: '一开始从最上面看起');

    final viewer = find.byType(InteractiveViewer);
    // 画布回收了标题和底部条带的高度，先用 1 倍显示制造足够的纵向溢出，
    // 再验证两端渐隐随拖动切换，不依赖默认适配恰好剩多少像素。
    tester.widget<InteractiveViewer>(viewer).transformationController!.value =
        Matrix4.identity();
    await h.settle(8);
    final center = tester.getCenter(viewer);
    await tester.dragFrom(center, const Offset(0, -120));
    await h.settle(10);
    edges = fade(tester);
    expect(edges.top, isTrue, reason: '往下看了一点，上面也有内容');
    expect(edges.bottom, isTrue);

    for (var i = 0; i < 12; i++) {
      await tester.dragFrom(center, const Offset(0, -240));
      await h.settle(4);
    }
    edges = fade(tester);
    expect(edges.bottom, isFalse, reason: '拖到最下面，下面没有内容了');
    expect(edges.top, isTrue);
    await h.finish();
  });
}
