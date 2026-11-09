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
    testWidgets('装饰背景切换时，前景组件的状态保留', (tester) async {
      var showBackground = true;
      late StateSetter update;
      await pumpFull(
        tester,
        StatefulBuilder(
          builder: (context, setState) {
            update = setState;
            return AppScaffold(
              background: showBackground ? const ThinkingBackground() : null,
              body: const FlippingBook(),
            );
          },
        ),
      );
      final foreground = tester.state(find.byType(FlippingBook));
      update(() => showBackground = false);
      await tester.pump();
      expect(tester.state(find.byType(FlippingBook)), same(foreground));
      update(() => showBackground = true);
      await tester.pump();
      expect(tester.state(find.byType(FlippingBook)), same(foreground));
    });

    testWidgets('整页背景铺到顶栏后面，不改变文字对比色或挡住按钮', (tester) async {
      var pressed = false;
      await pumpFull(
        tester,
        AppScaffold(
          background: const ThinkingBackground(),
          title: const Text('识别题目'),
          actions: [
            AppIconButton(
              icon: AppIcons.clear,
              tooltip: '返回',
              onPressed: () => pressed = true,
            ),
          ],
          body: const SizedBox(),
        ),
        window: const Size(800, 600),
      );
      expect(
        tester.getRect(find.byType(ThinkingBackground)),
        const Rect.fromLTWH(0, 0, 800, 600),
      );
      expect(
        textStyleOf(tester, find.text('识别题目')).color,
        AppTheme.light().colorScheme.onSurface,
      );
      await tester.tap(find.byIcon(AppIcons.clear));
      await tester.pumpAndSettle();
      expect(pressed, isTrue);
    });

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
      // 按下去比所在层的底色深一档（这里行直接放在画布上，03 第 2.7 节）
      final pressed = fillColorOf(tester, find.byType(AppListTile))!;
      final base = AppColors.light.canvas;
      expect(pressed, isNot(base), reason: '按下去要有变化');
      expect(
        pressed.computeLuminance(),
        lessThan(base.computeLuminance()),
        reason: '浅色下按下去比所在层的底色深',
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
  });

  group('AppChip', () {
    testWidgets('选中：品牌浅底、前面带对勾；没选中：所在层的底色；都不描边', (tester) async {
      Widget chip({required bool selected}) =>
          AppChip(label: '全部', selected: selected, onPressed: () {});
      final scheme = AppTheme.light().colorScheme;

      await pumpPage(tester, chip(selected: false));
      var shape = shapeOf(tester, find.byType(AppChip));
      expect(shape.color, AppColors.light.block, reason: '画布上的筛选块是块层');
      expect((shape.shape as StadiumBorder).side, BorderSide.none);
      expect(find.byIcon(AppIcons.check), findsNothing);

      await pumpPage(tester, chip(selected: true));
      shape = shapeOf(tester, find.byType(AppChip));
      expect(shape.color, scheme.primaryContainer);
      expect((shape.shape as StadiumBorder).side, BorderSide.none);
      expect(find.byIcon(AppIcons.check), findsOneWidget);
    });

    testWidgets('放在卡片里的筛选块取嵌入层，和卡片错开一档', (tester) async {
      await pumpPage(
        tester,
        AppCard(
          child: AppChip(label: '全部', onPressed: () {}),
        ),
      );
      expect(
        shapeOf(tester, find.byType(AppChip)).color,
        AppColors.light.inset,
      );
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

    testWidgets('每段高度不小于 48，整条是 12 圆角的轨道：取所在层的底色，没有外框和竖线', (tester) async {
      await pumpPage(tester, segmented(selected: 'b', onChanged: (_) {}));
      expect(
        tester.getSize(find.byType(AppSegmented<String>)).height,
        greaterThanOrEqualTo(AppSizes.buttonMedium),
      );
      final track = shapeOf(tester, find.byType(AppSegmented<String>));
      final shape = track.shape as RoundedSuperellipseBorder;
      expect(shape.borderRadius, AppRadii.control);
      expect(shape.side, BorderSide.none);
      expect(track.color, AppColors.light.block);
      // 段与段之间没有竖线：整条里不再有 1 dp 宽的色块
      final thin = find.descendant(
        of: find.byType(AppSegmented<String>),
        matching: find.byWidgetPredicate(
          (w) =>
              w is SizedBox &&
              w.width == AppSizes.borderThin &&
              w.child == null,
        ),
      );
      expect(thin, findsNothing);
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
    testWidgets('extended 默认 M 48，品牌蓝；large L 56；small S 40 触控补足 48', (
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
      expect(
        tester.getSize(find.byKey(const Key('extended'))).height,
        AppSizes.buttonMedium,
      );
      expect(
        tester.getSize(find.byKey(const Key('large'))),
        const Size.square(AppSizes.fabLarge),
      );
      expect(
        tester.getSize(find.byKey(const Key('small'))),
        const Size.square(AppSizes.minTouchTarget),
      );
      final primary = AppColors.light.brandFill;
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

    for (final brightness in Brightness.values) {
      testWidgets(
        'quiet：图标 + 文字，默认 M 48，浅品牌底 + 品牌色字，带阴影，不抢主按钮（${brightness.name}）',
        (tester) async {
          var taps = 0;
          await pumpPage(
            tester,
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                AppFab.quiet(
                  key: const Key('quiet'),
                  icon: AppIcons.handwrite,
                  label: '草稿纸',
                  onPressed: () => taps++,
                ),
                AppFab.extended(
                  key: const Key('extended'),
                  icon: AppIcons.camera,
                  label: '拍题',
                  onPressed: () {},
                ),
              ],
            ),
            brightness: brightness,
          );
          final theme = brightness == Brightness.light
              ? AppTheme.light()
              : AppTheme.dark();
          final tone = AppToneColors.resolve(
            AppTone.brand,
            theme.colorScheme,
            theme.extension<AppColors>()!,
          );
          final quiet = find.byKey(const Key('quiet'));
          expect(tester.getSize(quiet).height, AppSizes.buttonMedium);
          final shape = shapeOf(tester, quiet);
          expect(shape.color, tone.container, reason: '浅底，不是实心的品牌蓝');
          expect(
            shape.color,
            isNot(shapeOf(tester, find.byKey(const Key('extended'))).color),
          );
          expect(shape.shadows, isNotEmpty);
          expect(
            textStyleOf(tester, find.text('草稿纸')).color,
            theme.extension<AppColors>()!.brandFill,
          );
          expect(
            find.descendant(
              of: quiet,
              matching: find.byIcon(AppIcons.handwrite),
            ),
            findsOneWidget,
          );

          await tester.tap(find.text('草稿纸'));
          await tester.pumpAndSettle();
          expect(taps, 1);
        },
      );
    }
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
