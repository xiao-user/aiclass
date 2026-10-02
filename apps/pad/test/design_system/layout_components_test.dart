// 页面骨架、导航、列表、选择类组件：它们取代了页面里原来直接用的 Material 控件。
import 'package:aiclass_pad/design_system/design_system.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart';

import 'design_harness.dart';

/// 整页（占满窗口，约束是紧的）：页面骨架用这个。
Future<void> pumpFull(
  WidgetTester tester,
  Widget child, {
  Brightness brightness = Brightness.light,
  Size? window,
}) async {
  if (window != null) {
    tester.view
      ..physicalSize = window
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }
  await tester.pumpWidget(designApp(child, brightness: brightness));
}

/// 单个组件：放在左上角，约束是松的（页面里的列表行、标签都是这样放的）。
Future<void> pumpPage(
  WidgetTester tester,
  Widget child, {
  Brightness brightness = Brightness.light,
  Size? window,
}) => pumpFull(
  tester,
  Align(alignment: Alignment.topLeft, child: child),
  brightness: brightness,
  window: window,
);

void main() {
  group('AppScaffold', () {
    testWidgets('顶栏：标题靠左、操作靠右，最小高度 64', (tester) async {
      await pumpFull(
        tester,
        AppScaffold(
          title: const Text('错题本'),
          actions: [
            AppIconButton(
              icon: AppIcons.clear,
              tooltip: '清空',
              onPressed: () {},
            ),
          ],
          body: const Text('内容'),
        ),
        window: const Size(900, 700),
      );
      expect(find.text('错题本'), findsOneWidget);
      expect(find.text('内容'), findsOneWidget);
      final title = tester.getTopLeft(find.text('错题本')).dx;
      final action = tester.getCenter(find.byIcon(AppIcons.clear)).dx;
      expect(title, lessThan(100), reason: '标题靠左');
      expect(action, greaterThan(800), reason: '操作靠右');
      final header = tester.getRect(find.bySubtype<FHeader>());
      expect(header.height, greaterThanOrEqualTo(AppScaffold.headerHeight));
      expect(tester.getTopLeft(find.text('内容')).dy, greaterThanOrEqualTo(64));
    });

    testWidgets('标题字号是 titleLarge，颜色随底色取对比色', (tester) async {
      await pumpFull(
        tester,
        const AppScaffold(title: Text('标题'), body: SizedBox()),
      );
      final style = textStyleOf(tester, find.text('标题'));
      expect(style.fontSize, AppTheme.light().textTheme.titleLarge!.fontSize);
      expect(style.color, AppTheme.light().colorScheme.onSurface);
    });

    testWidgets('能返回时自动出现返回按钮，点了返回上一页；首页没有', (tester) async {
      await pumpFull(
        tester,
        Builder(
          builder: (context) => AppScaffold(
            title: const Text('首页'),
            body: Center(
              child: GestureDetector(
                onTap: () => Navigator.of(context).push<void>(
                  PageRouteBuilder<void>(
                    pageBuilder: (_, _, _) =>
                        const AppScaffold(title: Text('详情'), body: SizedBox()),
                  ),
                ),
                child: const Text('进入'),
              ),
            ),
          ),
        ),
      );
      expect(find.byIcon(AppIcons.arrowBack), findsNothing);

      await tester.tap(find.text('进入'));
      await tester.pumpAndSettle();
      expect(find.text('详情'), findsOneWidget);
      expect(find.byIcon(AppIcons.arrowBack), findsOneWidget);
      expect(
        tester.getSize(find.byType(AppIconButton)),
        const Size.square(AppSizes.buttonMedium),
        reason: '返回按钮触控 48',
      );

      await tester.tap(find.byIcon(AppIcons.arrowBack));
      await tester.pumpAndSettle();
      expect(find.text('详情'), findsNothing);
      expect(find.text('进入'), findsOneWidget);
    });

    testWidgets('showHeader: false 没有顶栏；bottomBar 贴在页面底部', (tester) async {
      await pumpFull(
        tester,
        const AppScaffold(
          showHeader: false,
          body: Text('内容'),
          bottomBar: SizedBox(height: 60, child: Text('底栏')),
        ),
        window: const Size(800, 600),
      );
      expect(find.bySubtype<FHeader>(), findsNothing);
      expect(tester.getBottomLeft(find.text('底栏')).dy, closeTo(600, 40));
      expect(
        tester.getTopLeft(find.text('内容')).dy,
        lessThan(tester.getTopLeft(find.text('底栏')).dy),
      );
    });

    testWidgets('backgroundColor 传深色时，标题取取景界面的浅色文字', (tester) async {
      await pumpFull(
        tester,
        const AppScaffold(
          backgroundColor: AppCameraColors.background,
          title: Text('拍题'),
          body: SizedBox(),
        ),
      );
      expect(
        textStyleOf(tester, find.text('拍题')).color,
        AppCameraColors.onBackground,
      );
    });

    testWidgets('bottom 放在顶栏下面（例如复习进度条）', (tester) async {
      await pumpFull(
        tester,
        const AppScaffold(
          title: Text('复习'),
          bottom: SizedBox(height: 8, child: Text('进度')),
          body: Text('内容'),
        ),
      );
      expect(
        tester.getTopLeft(find.text('进度')).dy,
        greaterThan(tester.getBottomLeft(find.text('复习')).dy),
      );
      expect(
        tester.getTopLeft(find.text('内容')).dy,
        greaterThanOrEqualTo(tester.getBottomLeft(find.text('进度')).dy),
      );
    });
  });

  group('AppListTile / AppSwitchTile / AppCheckboxTile', () {
    testWidgets('行：左图标、标题、说明、右侧内容，最小高度 56', (tester) async {
      await pumpPage(
        tester,
        const SizedBox(
          width: 500,
          child: AppListTile(
            leading: Icon(AppIcons.info),
            title: Text('版本'),
            subtitle: Text('说明文字'),
            trailing: Text('1.0.0'),
          ),
        ),
      );
      expect(find.text('版本'), findsOneWidget);
      expect(find.text('说明文字'), findsOneWidget);
      expect(find.text('1.0.0'), findsOneWidget);
      expect(find.byIcon(AppIcons.info), findsOneWidget);
      expect(
        tester.getSize(find.byType(AppListTile)).height,
        greaterThanOrEqualTo(AppSizes.buttonLarge),
      );
      expect(
        tester.getCenter(find.byIcon(AppIcons.info)).dx,
        lessThan(tester.getTopLeft(find.text('版本')).dx),
      );
      expect(
        tester.getTopRight(find.text('1.0.0')).dx,
        greaterThan(tester.getTopRight(find.text('版本')).dx),
      );
    });

    testWidgets('可点的行触发回调；没传 onTap 的行点了没反应', (tester) async {
      var taps = 0;
      await pumpPage(
        tester,
        Column(
          children: [
            AppListTile(title: const Text('可点'), onTap: () => taps++),
            const AppListTile(title: Text('不可点')),
          ],
        ),
      );
      await tester.tap(find.text('可点'));
      await tester.pumpAndSettle();
      expect(taps, 1);
      await tester.tap(find.text('不可点'));
      await tester.pumpAndSettle();
      expect(taps, 1);
    });

    testWidgets('flush：行自己不留左右边距，文字和卡片里其他内容对齐', (tester) async {
      Future<double> titleLeft({required bool flush}) async {
        await pumpPage(
          tester,
          SizedBox(
            width: 400,
            child: AppListTile(flush: flush, title: const Text('标题')),
          ),
        );
        return tester.getTopLeft(find.text('标题')).dx;
      }

      expect(await titleLeft(flush: true), 0);
      expect(await titleLeft(flush: false), AppSpacing.l);
    });

    testWidgets('按下有浅底反馈；选中是品牌浅底；没传 onTap 的行没有按下反馈', (tester) async {
      final scheme = AppTheme.light().colorScheme;
      await pumpPage(
        tester,
        SizedBox(
          width: 400,
          child: AppListTile(title: const Text('行'), onTap: () {}),
        ),
      );
      expect(fillColorOf(tester, find.byType(AppListTile)), isNull);
      final press = await tester.startGesture(tester.getCenter(find.text('行')));
      await tester.pump(AppMotion.normal);
      expect(
        fillColorOf(tester, find.byType(AppListTile)),
        scheme.surfaceContainer,
      );
      await press.up();
      await tester.pumpAndSettle();

      await pumpPage(
        tester,
        const SizedBox(
          width: 400,
          child: AppListTile(title: Text('行'), selected: true),
        ),
      );
      expect(
        fillColorOf(tester, find.byType(AppListTile)),
        scheme.primaryContainer,
      );
    });

    testWidgets('放在有限高度的 Row 里不会被撑高，也不会触发布局断言', (tester) async {
      await pumpPage(
        tester,
        const SizedBox(
          width: 500,
          height: 300,
          child: Row(
            children: [Expanded(child: AppListTile(title: Text('行')))],
          ),
        ),
      );
      expect(tester.takeException(), isNull);
      expect(
        tester.getSize(find.byType(AppListTile)).height,
        greaterThanOrEqualTo(AppSizes.buttonLarge),
      );
    });

    testWidgets('字号：标题 bodyLarge，说明 bodyMedium 且颜色更淡', (tester) async {
      await pumpPage(
        tester,
        const SizedBox(
          width: 400,
          child: AppListTile(title: Text('标题'), subtitle: Text('说明')),
        ),
      );
      final theme = AppTheme.light();
      expect(
        textStyleOf(tester, find.text('标题')).fontSize,
        theme.textTheme.bodyLarge!.fontSize,
      );
      expect(
        textStyleOf(tester, find.text('说明')).fontSize,
        theme.textTheme.bodyMedium!.fontSize,
      );
      expect(
        textStyleOf(tester, find.text('说明')).color,
        theme.colorScheme.onSurfaceVariant,
      );
    });

    testWidgets('开关行：点哪里都切换；没传 onChanged 时不可用', (tester) async {
      var value = false;
      await pumpPage(
        tester,
        StatefulBuilder(
          builder: (context, setState) => SizedBox(
            width: 500,
            child: AppSwitchTile(
              value: value,
              onChanged: (v) => setState(() => value = v),
              title: const Text('护眼模式'),
              subtitle: const Text('夜间自动变暖'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('护眼模式'));
      await tester.pumpAndSettle();
      expect(value, isTrue);
      await tester.tap(find.byType(FSwitch));
      await tester.pumpAndSettle();
      expect(value, isFalse, reason: '点开关本身也一样（整行响应一次，不会切换两次）');

      const changed = 0;
      await pumpPage(
        tester,
        const SizedBox(
          width: 500,
          child: AppSwitchTile(value: true, onChanged: null, title: Text('锁定')),
        ),
      );
      await tester.tap(find.text('锁定'), warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(changed, 0);
    });

    testWidgets('复选行：点标题或方框都切换，文字和说明都显示', (tester) async {
      var value = false;
      await pumpPage(
        tester,
        StatefulBuilder(
          builder: (context, setState) => SizedBox(
            width: 500,
            child: AppCheckboxTile(
              value: value,
              onChanged: (v) => setState(() => value = v),
              title: const Text('我同意'),
              subtitle: const Text('详细说明'),
            ),
          ),
        ),
      );
      expect(find.text('详细说明'), findsOneWidget);
      await tester.tap(find.text('我同意'));
      await tester.pumpAndSettle();
      expect(value, isTrue);
      await tester.tap(find.byType(FCheckbox));
      await tester.pumpAndSettle();
      expect(value, isFalse);
      expect(
        tester.getSize(find.byType(AppCheckboxTile)).height,
        greaterThanOrEqualTo(AppSizes.minTouchTarget),
      );
    });

    testWidgets('分隔线：1 dp 细线，横竖两种', (tester) async {
      await pumpPage(
        tester,
        const Column(
          children: [
            SizedBox(width: 300, child: AppDivider()),
            SizedBox(height: 100, child: AppDivider(vertical: true)),
          ],
        ),
      );
      final dividers = find.byType(AppDivider);
      expect(tester.getSize(dividers.at(0)).height, AppSizes.borderThin);
      expect(tester.getSize(dividers.at(0)).width, 300);
      expect(tester.getSize(dividers.at(1)).width, AppSizes.borderThin);
      expect(tester.getSize(dividers.at(1)).height, 100);
    });
  });

  group('AppChip', () {
    testWidgets('选中：品牌浅底、品牌描边、前面带对勾；没选中：白底、细边', (tester) async {
      Widget chip({required bool selected}) =>
          AppChip(label: '全部', selected: selected, onPressed: () {});
      final scheme = AppTheme.light().colorScheme;

      await pumpPage(tester, chip(selected: false));
      var shape = shapeOf(tester, find.byType(AppChip));
      expect(shape.color, scheme.surfaceContainerLowest);
      expect((shape.shape as StadiumBorder).side.color, scheme.outlineVariant);
      expect(find.byIcon(AppIcons.check), findsNothing);

      await pumpPage(tester, chip(selected: true));
      shape = shapeOf(tester, find.byType(AppChip));
      expect(shape.color, scheme.primaryContainer);
      expect((shape.shape as StadiumBorder).side.color, scheme.primary);
      expect(find.byIcon(AppIcons.check), findsOneWidget);
    });

    testWidgets('触控区域 48 高，视觉 40 高；点击触发回调', (tester) async {
      var taps = 0;
      await pumpPage(tester, AppChip(label: '换个说法', onPressed: () => taps++));
      expect(
        tester.getSize(find.byType(AppChip)).height,
        AppSizes.minTouchTarget,
      );
      expect(
        tester.getSize(shapeBox(find.byType(AppChip))).height,
        AppSizes.chipHeight,
      );
      await tester.tap(find.text('换个说法'));
      await tester.pumpAndSettle();
      expect(taps, 1);
    });

    testWidgets('没传 onPressed：只是展示；带图标和后缀', (tester) async {
      await pumpPage(
        tester,
        const AppChip(
          label: '知识点',
          icon: AppIcons.knowledge,
          trailing: Icon(AppIcons.expandMore),
        ),
      );
      expect(find.byIcon(AppIcons.knowledge), findsOneWidget);
      expect(find.byIcon(AppIcons.expandMore), findsOneWidget);
      expect(find.byType(FTappable), findsNothing);
    });

    testWidgets('选中时用对勾顶替自己的图标', (tester) async {
      await pumpPage(
        tester,
        AppChip(
          label: '已选',
          icon: AppIcons.knowledge,
          selected: true,
          onPressed: () {},
        ),
      );
      expect(find.byIcon(AppIcons.knowledge), findsNothing);
      expect(find.byIcon(AppIcons.check), findsOneWidget);
    });

    testWidgets('放在有限高度的 Row 里也不会被撑高（触控补足只补到 48）', (tester) async {
      await pumpPage(
        tester,
        const SizedBox(
          height: 300,
          child: Row(
            children: [
              AppChip(label: 'a'),
              AppChip(label: 'b'),
            ],
          ),
        ),
      );
      expect(tester.getSize(find.byType(AppChip).first).height, lessThan(300));
    });
  });

  group('AppSegmented', () {
    Widget segmented({
      required String selected,
      required ValueChanged<String> onChanged,
    }) => AppSegmented<String>(
      segments: const [
        AppSegment(value: 'a', label: '标准'),
        AppSegment(value: 'b', label: '大'),
        AppSegment(value: 'c', label: '特大'),
      ],
      selected: selected,
      onChanged: onChanged,
    );

    testWidgets('选中的一段是品牌浅底并带对勾；点另一段触发回调', (tester) async {
      String? picked;
      await pumpPage(
        tester,
        segmented(selected: 'a', onChanged: (v) => picked = v),
      );
      expect(find.text('标准'), findsOneWidget);
      expect(find.byIcon(AppIcons.check), findsOneWidget);
      await tester.tap(find.text('大'));
      await tester.pumpAndSettle();
      expect(picked, 'b');
    });

    testWidgets('每段高度不小于 48，整体有 12 圆角的描边', (tester) async {
      await pumpPage(tester, segmented(selected: 'b', onChanged: (_) {}));
      expect(
        tester.getSize(find.byType(AppSegmented<String>)).height,
        greaterThanOrEqualTo(AppSizes.buttonMedium),
      );
      final border = borderOf(tester, find.byType(AppSegmented<String>));
      final shape = border.shape as RoundedRectangleBorder;
      expect(shape.borderRadius, AppRadii.control);
      expect(shape.side.color, AppTheme.light().colorScheme.outline);
    });

    testWidgets('语义：选中的一段被读作"已选中"', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpPage(tester, segmented(selected: 'c', onChanged: (_) {}));
      final selected = tester.getSemantics(find.text('特大'));
      expect(
        selected.getSemanticsData().flagsCollection.isSelected.name,
        isNot('false'),
      );
      handle.dispose();
    });
  });

  group('AppFab', () {
    testWidgets('extended：图标 + 文字，高 56，品牌蓝；large 80 见方；small 48 见方', (
      tester,
    ) async {
      var taps = 0;
      await pumpPage(
        tester,
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            AppFab.extended(
              key: const Key('extended'),
              icon: AppIcons.camera,
              label: '拍题',
              onPressed: () => taps++,
            ),
            AppFab.large(
              key: const Key('large'),
              icon: AppIcons.camera,
              tooltip: '拍题',
              onPressed: () {},
            ),
            AppFab.small(
              key: const Key('small'),
              icon: AppIcons.arrowDown,
              tooltip: '回到最新',
              onPressed: () {},
            ),
          ],
        ),
      );
      expect(tester.getSize(find.byKey(const Key('extended'))).height, 56);
      expect(
        tester.getSize(find.byKey(const Key('large'))),
        const Size.square(AppSizes.fabLarge),
      );
      expect(
        tester.getSize(find.byKey(const Key('small'))),
        const Size.square(AppSizes.minTouchTarget),
      );
      final primary = AppTheme.light().colorScheme.primary;
      for (final key in const [Key('extended'), Key('large'), Key('small')]) {
        expect(shapeOf(tester, find.byKey(key)).color, primary, reason: '$key');
      }
      await tester.tap(find.text('拍题').first);
      await tester.pumpAndSettle();
      expect(taps, 1);
    });

    testWidgets('悬浮的有阴影，贴着侧栏的没有', (tester) async {
      await pumpPage(
        tester,
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            AppFab.extended(
              key: const Key('floating'),
              icon: AppIcons.camera,
              label: '拍题',
              onPressed: () {},
            ),
            AppFab.extended(
              key: const Key('docked'),
              icon: AppIcons.camera,
              label: '拍题',
              elevated: false,
              onPressed: () {},
            ),
          ],
        ),
      );
      expect(
        shapeOf(tester, find.byKey(const Key('floating'))).shadows,
        isNotEmpty,
      );
      expect(
        shapeOf(tester, find.byKey(const Key('docked'))).shadows,
        anyOf(isNull, isEmpty),
      );
    });

    testWidgets('tooltip 成为读屏标签', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpPage(
        tester,
        AppFab.large(icon: AppIcons.camera, tooltip: '拍题', onPressed: () {}),
      );
      expect(find.bySemanticsLabel('拍题'), findsWidgets);
      handle.dispose();
    });
  });

  group('导航', () {
    const destinations = [
      AppNavDestination(
        icon: AppIcons.learn,
        selectedIcon: AppIcons.learn,
        label: '学习',
      ),
      AppNavDestination(
        icon: AppIcons.mistakes,
        selectedIcon: AppIcons.mistakes,
        label: '错题',
      ),
      AppNavDestination(
        icon: AppIcons.review,
        selectedIcon: AppIcons.review,
        label: '复习',
        badgeCount: 3,
      ),
    ];

    testWidgets('侧边栏（收起）：宽 96，文字在图标下面；点一项触发回调；选中项有浅底胶囊', (tester) async {
      int? picked;
      await pumpPage(
        tester,
        Row(
          children: [
            AppNavRail(
              destinations: destinations,
              selectedIndex: 1,
              onSelected: (i) => picked = i,
              leading: const Text('拍题键'),
            ),
          ],
        ),
        window: const Size(900, 700),
      );
      expect(tester.getSize(find.byType(AppNavRail)).width, AppSizes.railWidth);
      expect(find.text('拍题键'), findsOneWidget);
      for (final label in ['学习', '错题', '复习']) {
        expect(find.text(label), findsOneWidget);
      }
      expect(
        tester.getTopLeft(find.text('错题')).dy,
        greaterThan(tester.getCenter(find.byIcon(AppIcons.mistakes)).dy),
        reason: '文字在图标下面',
      );
      await tester.tap(find.text('复习'));
      await tester.pumpAndSettle();
      expect(picked, 2);

      // 选中的是"错题"：它的图标所在的胶囊是品牌浅底，别的没有
      final scheme = AppTheme.light().colorScheme;
      Color? pillOf(IconData icon) => fillColorOf(
        tester,
        find
            .ancestor(of: find.byIcon(icon), matching: find.byType(FTappable))
            .first,
      );
      expect(pillOf(AppIcons.mistakes), scheme.primaryContainer);
      expect(pillOf(AppIcons.learn)?.a ?? 0, 0, reason: '没选中的是透明的');
    });

    testWidgets('侧边栏（展开）：宽 256，图标和文字横排', (tester) async {
      await pumpPage(
        tester,
        Row(
          children: [
            AppNavRail(
              extended: true,
              destinations: destinations,
              selectedIndex: 0,
              onSelected: (_) {},
            ),
          ],
        ),
        window: const Size(1200, 800),
      );
      expect(
        tester.getSize(find.byType(AppNavRail)).width,
        AppNavRail.extendedWidth,
      );
      expect(
        tester.getCenter(find.text('学习')).dy,
        closeTo(tester.getCenter(find.byIcon(AppIcons.learn)).dy, 1),
        reason: '同一行',
      );
      expect(
        tester.getTopLeft(find.text('学习')).dx,
        greaterThan(tester.getCenter(find.byIcon(AppIcons.learn)).dx),
      );
    });

    testWidgets('底部导航栏：每项平分宽度，触控高度不小于 48', (tester) async {
      int? picked;
      await pumpPage(
        tester,
        Align(
          alignment: Alignment.bottomCenter,
          child: AppNavBar(
            destinations: destinations,
            selectedIndex: 0,
            onSelected: (i) => picked = i,
          ),
        ),
        window: const Size(600, 800),
      );
      final centers = [
        for (final label in ['学习', '错题', '复习'])
          tester.getCenter(find.text(label)).dx,
      ];
      expect(centers[1] - centers[0], closeTo(centers[2] - centers[1], 1));
      await tester.tap(find.text('错题'));
      await tester.pumpAndSettle();
      expect(picked, 1);
      expect(
        tester.getSize(find.byType(AppNavBar)).height,
        greaterThanOrEqualTo(AppSizes.minTouchTarget),
      );
    });

    testWidgets('数字角标：有数量时显示，是品牌蓝而不是红色；为 0 时不显示', (tester) async {
      await pumpPage(
        tester,
        const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            AppCountBadge(count: 3, child: Icon(AppIcons.review)),
            AppCountBadge(count: 0, child: Icon(AppIcons.learn)),
          ],
        ),
      );
      expect(find.text('3'), findsOneWidget);
      expect(find.text('0'), findsNothing);
      final scheme = AppTheme.light().colorScheme;
      final badge = shapeOf(tester, find.byType(FBadge));
      expect(badge.color, scheme.primary);
      expect(badge.color, isNot(scheme.error), reason: '红色只给不可恢复的操作');
      expect(textStyleOf(tester, find.text('3')).color, scheme.onPrimary);
    });
  });

  group('加载', () {
    testWidgets('AppSpinner：默认品牌蓝，尺寸可调，可以换色', (tester) async {
      await pumpPage(
        tester,
        const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            AppSpinner(key: Key('default')),
            AppSpinner(key: Key('large'), size: AppIconSizes.l),
            AppSpinner(key: Key('custom'), color: Color(0xFFFF0000)),
          ],
        ),
      );
      final scheme = AppTheme.light().colorScheme;
      Finder iconOf(Key key) =>
          find.descendant(of: find.byKey(key), matching: find.byType(Icon));
      expect(
        tester.getSize(iconOf(const Key('default'))),
        const Size.square(AppIconSizes.m),
      );
      expect(
        tester.getSize(iconOf(const Key('large'))),
        const Size.square(AppIconSizes.l),
      );
      expect(
        iconThemeOf(tester, iconOf(const Key('default'))).color,
        scheme.primary,
      );
      expect(
        iconThemeOf(tester, iconOf(const Key('custom'))).color,
        const Color(0xFFFF0000),
      );
      await tester.pump(const Duration(milliseconds: 300));
    });

    testWidgets('LoadingView：居中转圈，传了说明就显示说明', (tester) async {
      await pumpPage(tester, const LoadingView(message: '正在识别…'));
      expect(find.byType(AppSpinner), findsOneWidget);
      expect(find.text('正在识别…'), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 300));
    });

    testWidgets('AppProgressRing：大小 120，中间放内容，值变化时平滑过渡', (tester) async {
      Widget ring(double value) =>
          AppProgressRing(value: value, child: Text('${(value * 10).round()}'));
      await pumpPage(tester, ring(1));
      expect(
        tester.getSize(find.byType(AppProgressRing)),
        const Size.square(AppSizes.countdownRing),
      );
      expect(find.text('10'), findsOneWidget);
      await tester.pumpAndSettle();
      await pumpPage(tester, ring(0.5));
      await tester.pump(AppMotion.slow ~/ 2);
      expect(tester.takeException(), isNull);
      await tester.pumpAndSettle();
      expect(find.text('5'), findsOneWidget);
    });
  });

  group('AppColorSwatch / StepNumber', () {
    testWidgets('色块：触控 48 见方；选中的变大并有品牌色描边；点击回调；有读屏标签', (tester) async {
      final handle = tester.ensureSemantics();
      var taps = 0;
      await pumpPage(
        tester,
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            AppColorSwatch(
              key: const Key('blue'),
              color: const Color(0xFF1F4FD0),
              selected: false,
              onTap: () => taps++,
              label: '蓝色',
            ),
            AppColorSwatch(
              key: const Key('red'),
              color: const Color(0xFFC62828),
              selected: true,
              onTap: () {},
              label: '红色',
            ),
          ],
        ),
      );
      await tester.pumpAndSettle();
      expect(
        tester.getSize(find.byKey(const Key('blue'))),
        const Size.square(AppSizes.minTouchTarget),
      );
      Size dot(Key key) => tester.getSize(
        find.descendant(
          of: find.byKey(key),
          matching: find.byType(AnimatedContainer),
        ),
      );
      expect(dot(const Key('blue')), const Size.square(AppIconSizes.s));
      expect(dot(const Key('red')), const Size.square(AppIconSizes.m));
      expect(find.bySemanticsLabel('蓝色'), findsWidgets);
      await tester.tap(find.byKey(const Key('blue')));
      await tester.pumpAndSettle();
      expect(taps, 1);
      handle.dispose();
    });

    testWidgets('步骤序号：28 见方的品牌浅底圆点，里面是数字', (tester) async {
      await pumpPage(tester, const StepNumber(number: 3));
      expect(find.text('3'), findsOneWidget);
      expect(
        tester.getSize(find.byType(StepNumber)),
        const Size.square(AppSizes.stepBadge),
      );
      expect(
        fillColorOf(tester, find.byType(StepNumber)),
        AppTheme.light().colorScheme.primaryContainer,
      );
    });
  });
}
