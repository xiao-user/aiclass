import 'dart:ui' show SemanticsAction;

import 'package:aiclass_pad/design_system/design_system.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart';

import 'design_harness.dart';

void main() {
  group('AppButton 种类和尺寸', () {
    testWidgets('六种写法都能渲染文字和图标', (tester) async {
      const buttons = <Widget>[
        AppButton.primary(label: '主', onPressed: _noop, icon: AppIcons.check),
        AppButton.secondary(label: '次', onPressed: _noop, icon: AppIcons.check),
        AppButton.outline(label: '描边', onPressed: _noop, icon: AppIcons.check),
        AppButton.text(label: '文字', onPressed: _noop, icon: AppIcons.check),
        AppButton.danger(label: '删除', onPressed: _noop, icon: AppIcons.check),
        AppButton.tonal(
          label: '提示',
          tone: AppTone.hint,
          onPressed: _noop,
          icon: AppIcons.check,
        ),
      ];
      await pumpDesign(tester, const Column(children: buttons));
      for (final label in ['主', '次', '描边', '文字', '删除', '提示']) {
        expect(find.text(label), findsOneWidget, reason: label);
      }
      expect(find.byIcon(AppIcons.check), findsNWidgets(buttons.length));
      expect(find.byType(FButton), findsNWidgets(buttons.length));
    });

    testWidgets('高度：大 56、中 48、小的触控区域补足到 48；文字按钮默认 48；实心和浅底多一条底边', (
      tester,
    ) async {
      Future<(double, double)> heightsOf(Widget button) async {
        await pumpDesign(tester, button);
        return (
          tester.getSize(find.byType(FButton)).height,
          tester.getSize(find.byType(AppButton)).height,
        );
      }

      expect(
        await heightsOf(const AppButton.primary(label: '主', onPressed: _noop)),
        (AppSizes.buttonLarge, AppSizes.buttonLarge + AppSizes.pressDepth),
      );
      expect(
        await heightsOf(
          const AppButton.primary(
            label: '主',
            onPressed: _noop,
            size: AppButtonSize.medium,
          ),
        ),
        (AppSizes.buttonMedium, AppSizes.buttonMedium + AppSizes.pressDepth),
      );
      expect(
        await heightsOf(
          const AppButton.primary(
            label: '主',
            onPressed: _noop,
            size: AppButtonSize.small,
          ),
        ),
        (AppSizes.buttonSmall, AppSizes.minTouchTarget + AppSizes.pressDepth),
        reason: '小按钮视觉 40，触控区域补足到 48（再加底边）',
      );
      expect(
        await heightsOf(const AppButton.text(label: '文字', onPressed: _noop)),
        (AppSizes.buttonMedium, AppSizes.buttonMedium),
      );
    });

    testWidgets('圆角是 control（12）', (tester) async {
      await pumpDesign(
        tester,
        const AppButton.primary(label: '主', onPressed: _noop),
      );
      final shape =
          shapeOf(tester, find.byType(AppButton)).shape
              as RoundedRectangleBorder;
      expect(shape.borderRadius, AppRadii.control);
    });

    testWidgets('小按钮外面补的那一圈也能点', (tester) async {
      var taps = 0;
      await pumpDesign(
        tester,
        AppButton.primary(
          label: '小',
          size: AppButtonSize.small,
          onPressed: () => taps++,
        ),
      );
      final box = tester.getRect(find.byType(AppButton));
      // 视觉按钮 40 高，上下各补 4：点在补出来的那一圈里
      await tester.tapAt(Offset(box.center.dx, box.top + 2));
      await tester.pumpAndSettle();
      expect(taps, 1);
    });

    testWidgets('expand 撑满可用宽度', (tester) async {
      await pumpDesign(
        tester,
        const AppButton.primary(label: '主', onPressed: _noop, expand: true),
        width: 400,
      );
      expect(tester.getSize(find.byType(AppButton)).width, 400);
      expect(tester.getSize(find.byType(FButton)).width, 400);
    });

    testWidgets('label 和 child 二选一；实心按钮只能是 brand 或 danger', (tester) async {
      expect(
        () => AppButton(onPressed: () {}),
        throwsAssertionError,
        reason: '什么内容都没有',
      );
      expect(
        () => AppButton(label: 'a', child: const Text('b'), onPressed: () {}),
        throwsAssertionError,
        reason: '两个内容',
      );
      expect(
        () => AppButton(label: 'a', tone: AppTone.success, onPressed: () {}),
        throwsAssertionError,
        reason: '成功语气的实心白字对比度不够',
      );
    });

    testWidgets('可以放自定义内容（公式、两行文字）', (tester) async {
      await pumpDesign(
        tester,
        const AppButton.outline(
          onPressed: _noop,
          child: Column(children: [Text('第一行'), Text('第二行')]),
        ),
      );
      expect(find.text('第一行'), findsOneWidget);
      expect(find.text('第二行'), findsOneWidget);
    });

    testWidgets('文字按钮的字不比主按钮小得离谱：主按钮用 titleMedium，其余用 labelLarge', (
      tester,
    ) async {
      await pumpDesign(
        tester,
        const Column(
          children: [
            AppButton.primary(label: '主', onPressed: _noop),
            AppButton.text(label: '文字', onPressed: _noop),
          ],
        ),
      );
      final theme = AppTheme.light();
      expect(
        textStyleOf(tester, find.text('主')).fontSize,
        theme.textTheme.titleMedium!.fontSize,
      );
      expect(
        textStyleOf(tester, find.text('文字')).fontSize,
        theme.textTheme.labelLarge!.fontSize,
      );
    });
  });

  group('AppButton 状态', () {
    testWidgets('禁用：点了没反应，并且外观和启用时不同', (tester) async {
      for (final kind in AppButtonKind.values) {
        var taps = 0;
        await pumpDesign(
          tester,
          AppButton(label: '按钮', kind: kind, onPressed: null),
        );
        await tester.tap(find.text('按钮'), warnIfMissed: false);
        await tester.pumpAndSettle();
        expect(taps, 0);
        final disabledText = textStyleOf(tester, find.text('按钮')).color;
        final disabledFill = shapeOf(tester, find.byType(AppButton)).color;

        await pumpDesign(
          tester,
          AppButton(label: '按钮', kind: kind, onPressed: () => taps++),
        );
        await tester.tap(find.text('按钮'));
        await tester.pumpAndSettle();
        expect(taps, 1, reason: '$kind 启用时能点');
        expect(
          textStyleOf(tester, find.text('按钮')).color,
          isNot(disabledText),
          reason: '$kind 的禁用文字色应该变灰',
        );
        if (kind == AppButtonKind.filled || kind == AppButtonKind.tonal) {
          expect(
            shapeOf(tester, find.byType(AppButton)).color,
            isNot(disabledFill),
            reason: '$kind 的禁用底色应该变灰',
          );
        }
      }
    });

    testWidgets('点击会触发回调', (tester) async {
      var taps = 0;
      await pumpDesign(
        tester,
        AppButton.primary(label: '点我', onPressed: () => taps++),
      );
      await tester.tap(find.text('点我'));
      await tester.pumpAndSettle();
      expect(taps, 1);
    });

    testWidgets('加载中：显示进度圈、宽度不变、不能再点，外观仍是"可点击"', (tester) async {
      var taps = 0;
      await pumpDesign(
        tester,
        AppButton.primary(
          label: '开始讲题',
          icon: AppIcons.learn,
          onPressed: () => taps++,
        ),
      );
      final normalWidth = tester.getSize(find.byType(FButton)).width;
      expect(find.byType(FCircularProgress), findsNothing);

      await pumpDesign(
        tester,
        AppButton.primary(
          label: '开始讲题',
          icon: AppIcons.learn,
          onPressed: () => taps++,
          loading: true,
        ),
      );
      expect(find.byType(FCircularProgress), findsOneWidget);
      expect(tester.getSize(find.byType(FButton)).width, normalWidth);

      await tester.tap(find.byType(FButton), warnIfMissed: false);
      // 进度圈一直在转，不能 pumpAndSettle
      await tester.pump(const Duration(milliseconds: 300));
      expect(taps, 0);
      // 加载中不变灰：按钮的 onPress 仍不为空，所以主题里的"可点击"颜色照常生效
      expect(tester.widget<FButton>(find.byType(FButton)).onPress, isNotNull);
      expect(
        shapeOf(tester, find.byType(AppButton)).color,
        AppTheme.light().colorScheme.primary,
      );
    });

    testWidgets('本来就禁用的按钮，加载中依然是禁用外观', (tester) async {
      await pumpDesign(
        tester,
        const AppButton.primary(label: '识别', onPressed: null, loading: true),
      );
      expect(tester.widget<FButton>(find.byType(FButton)).onPress, isNull);
    });
  });

  group('AppButton 配色', () {
    for (final brightness in Brightness.values) {
      testWidgets('主按钮用品牌蓝实心、危险按钮用红色实心（${brightness.name}）', (tester) async {
        await pumpDesign(
          tester,
          const Column(
            children: [
              AppButton.primary(label: '主', onPressed: _noop),
              AppButton.danger(label: '删除', onPressed: _noop),
            ],
          ),
          brightness: brightness,
        );
        final theme = brightness == Brightness.light
            ? AppTheme.light()
            : AppTheme.dark();
        final buttons = find.byType(AppButton);
        expect(shapeOf(tester, buttons.at(0)).color, theme.colorScheme.primary);
        expect(shapeOf(tester, buttons.at(1)).color, theme.colorScheme.error);
      });
    }

    testWidgets('复习自评三个按钮：成功 / 提示 / 纠正三种浅底，做错了不是红色', (tester) async {
      await pumpDesign(
        tester,
        Column(
          children: [
            for (final tone in [
              AppTone.success,
              AppTone.hint,
              AppTone.corrective,
            ])
              AppButton.tonal(
                label: tone.name,
                tone: tone,
                icon: tone.icon,
                onPressed: () {},
              ),
          ],
        ),
      );
      final theme = AppTheme.light();
      final colors = theme.extension<AppColors>()!;
      final buttons = find.byType(AppButton);
      final backgrounds = [
        for (var i = 0; i < 3; i++) shapeOf(tester, buttons.at(i)).color,
      ];
      expect(backgrounds, [
        colors.successContainer,
        colors.hintContainer,
        colors.correctiveContainer,
      ]);
      expect(backgrounds, isNot(contains(theme.colorScheme.errorContainer)));
    });

    testWidgets('描边按钮有 1 dp 描边、没有底色；文字按钮两者都没有', (tester) async {
      await pumpDesign(
        tester,
        const Column(
          children: [
            AppButton.outline(label: '描边', onPressed: _noop),
            AppButton.text(label: '文字', onPressed: _noop),
          ],
        ),
      );
      final buttons = find.byType(AppButton);
      final outline = shapeOf(tester, buttons.at(0));
      expect(outline.color, isNull);
      expect(
        (outline.shape as RoundedRectangleBorder).side.width,
        AppSizes.borderThin,
      );
      final text = shapeOf(tester, buttons.at(1));
      expect(text.color, isNull);
      expect((text.shape as RoundedRectangleBorder).side, BorderSide.none);
    });
  });

  group('AppIconButton', () {
    testWidgets('尺寸：48 / 56；图标 24', (tester) async {
      await pumpDesign(
        tester,
        const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            AppIconButton(
              key: Key('regular'),
              icon: AppIcons.close,
              tooltip: '关闭',
              onPressed: _noop,
            ),
            AppIconButton(
              key: Key('large'),
              icon: AppIcons.close,
              tooltip: '关闭',
              onPressed: _noop,
              size: AppIconButtonSize.large,
            ),
          ],
        ),
      );
      expect(
        tester.getSize(find.byKey(const Key('regular'))),
        const Size.square(48),
      );
      expect(
        tester.getSize(find.byKey(const Key('large'))),
        const Size.square(56),
      );
      final icon = find.descendant(
        of: find.byKey(const Key('large')),
        matching: find.byType(Icon),
      );
      expect(tester.getSize(icon), const Size.square(AppIconSizes.m));
    });

    testWidgets('tooltip 会成为读屏软件的标签', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpDesign(
        tester,
        const AppIconButton(
          icon: AppIcons.close,
          tooltip: '关闭',
          onPressed: _noop,
        ),
      );
      final data = tester
          .getSemantics(find.bySemanticsLabel('关闭').first)
          .getSemanticsData();
      expect(data.label, contains('关闭'));
      expect(data.flagsCollection.isButton, isTrue);
      expect(data.hasAction(SemanticsAction.tap), isTrue);
      handle.dispose();
    });

    testWidgets('开关型：选中时换图标', (tester) async {
      Widget build({required bool selected}) => AppIconButton(
        icon: AppIcons.flashlightOff,
        selectedIcon: AppIcons.flashlightOn,
        selected: selected,
        tooltip: '补光',
        onPressed: () {},
      );
      await pumpDesign(tester, build(selected: false));
      expect(find.byIcon(AppIcons.flashlightOff), findsOneWidget);
      await pumpDesign(tester, build(selected: true));
      expect(find.byIcon(AppIcons.flashlightOn), findsOneWidget);
    });

    testWidgets('取景界面上的 overlay：半透明黑底白图标，禁用时也看得清', (tester) async {
      await pumpDesign(
        tester,
        const AppIconButton(
          kind: AppIconButtonKind.overlay,
          icon: AppIcons.close,
          tooltip: '关闭',
          onPressed: null,
        ),
        brightness: Brightness.dark,
      );
      expect(
        shapeOf(tester, find.byType(AppIconButton)).color,
        AppCameraColors.overlay,
        reason: '禁用时底色不变',
      );
      expect(
        iconThemeOf(tester, find.byIcon(AppIcons.close)).color,
        AppCameraColors.onBackgroundMuted,
        reason: '禁用时图标退成次要的白，但仍看得清',
      );
    });

    testWidgets('按钮是圆形的', (tester) async {
      await pumpDesign(
        tester,
        const AppIconButton(
          icon: AppIcons.close,
          tooltip: '关闭',
          kind: AppIconButtonKind.filled,
          onPressed: _noop,
        ),
      );
      expect(
        shapeOf(tester, find.byType(AppIconButton)).shape,
        isA<CircleBorder>(),
      );
    });
  });

  group('语气图标', () {
    test('每个语气都有图标，且互不相同（颜色之外还有图形）', () {
      final icons = {for (final tone in AppTone.values) tone: tone.icon};
      // neutral 和 brand 都是普通信息图标，其余各不相同
      final distinct = icons.values.toSet();
      expect(distinct.length, AppTone.values.length - 1);
    });
  });
}

void _noop() {}
