import 'dart:ui' show SemanticsAction;

import 'package:aiclass_pad/design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> pumpButton(
  WidgetTester tester,
  Widget button, {
  Brightness brightness = Brightness.light,
  double width = 800,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: brightness == Brightness.light
          ? AppTheme.light()
          : AppTheme.dark(),
      home: Scaffold(
        body: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: width,
            child: Center(child: button),
          ),
        ),
      ),
    ),
  );
}

/// `find.byType` 只匹配具体类型，FilledButton / OutlinedButton / TextButton 的公共基类要用谓词找。
final _anyButton = find.byWidgetPredicate((w) => w is ButtonStyleButton);

void main() {
  group('AppButton 种类和尺寸', () {
    testWidgets('六种写法都能渲染文字和图标', (tester) async {
      const buttons = <Widget>[
        AppButton.primary(label: '主', onPressed: _noop, icon: Icons.check),
        AppButton.secondary(label: '次', onPressed: _noop, icon: Icons.check),
        AppButton.outline(label: '描边', onPressed: _noop, icon: Icons.check),
        AppButton.text(label: '文字', onPressed: _noop, icon: Icons.check),
        AppButton.danger(label: '删除', onPressed: _noop, icon: Icons.check),
        AppButton.tonal(
          label: '提示',
          tone: AppTone.hint,
          onPressed: _noop,
          icon: Icons.check,
        ),
      ];
      await pumpButton(tester, const Column(children: buttons));
      for (final label in ['主', '次', '描边', '文字', '删除', '提示']) {
        expect(find.text(label), findsOneWidget, reason: label);
      }
      expect(find.byIcon(Icons.check), findsNWidgets(buttons.length));
      expect(find.byType(FilledButton), findsNWidgets(4));
      expect(find.byType(OutlinedButton), findsOneWidget);
      expect(find.byType(TextButton), findsOneWidget);
    });

    testWidgets('高度：大 56、中 48、小的触控区域补足到 48；文字按钮默认 48', (tester) async {
      Future<double> heightOf(Widget button) async {
        await pumpButton(tester, button);
        return tester.getSize(_anyButton).height;
      }

      expect(
        await heightOf(const AppButton.primary(label: '主', onPressed: _noop)),
        AppSizes.buttonLarge,
      );
      expect(
        await heightOf(
          const AppButton.primary(
            label: '主',
            onPressed: _noop,
            size: AppButtonSize.medium,
          ),
        ),
        AppSizes.buttonMedium,
      );
      expect(
        await heightOf(
          const AppButton.primary(
            label: '主',
            onPressed: _noop,
            size: AppButtonSize.small,
          ),
        ),
        greaterThanOrEqualTo(AppSizes.minTouchTarget),
      );
      expect(
        await heightOf(const AppButton.text(label: '文字', onPressed: _noop)),
        AppSizes.buttonMedium,
      );
    });

    testWidgets('圆角是 control（12）', (tester) async {
      await pumpButton(
        tester,
        const AppButton.primary(label: '主', onPressed: _noop),
      );
      final style = tester
          .widget<FilledButton>(find.byType(FilledButton))
          .style!;
      final shape = style.shape!.resolve({}) as RoundedRectangleBorder;
      expect(shape.borderRadius, AppRadii.control);
    });

    testWidgets('expand 撑满可用宽度', (tester) async {
      await pumpButton(
        tester,
        const AppButton.primary(label: '主', onPressed: _noop, expand: true),
        width: 400,
      );
      expect(tester.getSize(find.byType(FilledButton)).width, 400);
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
      await pumpButton(
        tester,
        const AppButton.outline(
          onPressed: _noop,
          child: Column(children: [Text('第一行'), Text('第二行')]),
        ),
      );
      expect(find.text('第一行'), findsOneWidget);
      expect(find.text('第二行'), findsOneWidget);
    });
  });

  group('AppButton 状态', () {
    testWidgets('禁用：点了没反应，并且颜色和启用时不同（不是 styleFrom 的同色陷阱）', (tester) async {
      var taps = 0;
      for (final kind in AppButtonKind.values) {
        taps = 0;
        await pumpButton(
          tester,
          AppButton(label: '按钮', kind: kind, onPressed: null),
        );
        await tester.tap(find.text('按钮'), warnIfMissed: false);
        expect(taps, 0);

        final enabled = AppButton(label: '按钮', kind: kind, onPressed: () {});
        await pumpButton(tester, enabled);
        final button = tester.widget<ButtonStyleButton>(_anyButton);
        final style = button.style!;
        expect(
          style.foregroundColor!.resolve({WidgetState.disabled}),
          isNot(style.foregroundColor!.resolve({})),
          reason: '$kind 的禁用文字色应该变灰',
        );
        if (kind == AppButtonKind.filled || kind == AppButtonKind.tonal) {
          expect(
            style.backgroundColor!.resolve({WidgetState.disabled}),
            isNot(style.backgroundColor!.resolve({})),
            reason: '$kind 的禁用底色应该变灰',
          );
        }
      }
    });

    testWidgets('点击会触发回调', (tester) async {
      var taps = 0;
      await pumpButton(
        tester,
        AppButton.primary(label: '点我', onPressed: () => taps++),
      );
      await tester.tap(find.text('点我'));
      expect(taps, 1);
    });

    testWidgets('加载中：显示进度圈、宽度不变、不能再点，外观仍是"可点击"', (tester) async {
      var taps = 0;
      await pumpButton(
        tester,
        AppButton.primary(
          label: '开始讲题',
          icon: Icons.school_outlined,
          onPressed: () => taps++,
        ),
      );
      final normalWidth = tester.getSize(find.byType(FilledButton)).width;
      expect(find.byType(CircularProgressIndicator), findsNothing);

      await pumpButton(
        tester,
        AppButton.primary(
          label: '开始讲题',
          icon: Icons.school_outlined,
          onPressed: () => taps++,
          loading: true,
        ),
      );
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(tester.getSize(find.byType(FilledButton)).width, normalWidth);

      await tester.tap(find.byType(FilledButton), warnIfMissed: false);
      expect(taps, 0);
      // 加载中不变灰：按钮的 onPressed 仍不为空，所以主题里的"可点击"颜色照常生效
      final button = tester.widget<FilledButton>(find.byType(FilledButton));
      expect(button.onPressed, isNotNull);
    });

    testWidgets('本来就禁用的按钮，加载中依然是禁用外观', (tester) async {
      await pumpButton(
        tester,
        const AppButton.primary(label: '识别', onPressed: null, loading: true),
      );
      final button = tester.widget<FilledButton>(find.byType(FilledButton));
      expect(button.onPressed, isNull);
    });
  });

  group('AppButton 配色', () {
    for (final brightness in Brightness.values) {
      testWidgets('主按钮用品牌蓝实心、危险按钮用红色实心（${brightness.name}）', (tester) async {
        await pumpButton(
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
        final buttons = tester
            .widgetList<FilledButton>(find.byType(FilledButton))
            .toList();
        expect(
          buttons[0].style!.backgroundColor!.resolve({}),
          theme.colorScheme.primary,
        );
        expect(
          buttons[1].style!.backgroundColor!.resolve({}),
          theme.colorScheme.error,
        );
      });
    }

    testWidgets('复习自评三个按钮：成功 / 提示 / 纠正三种浅底，做错了不是红色', (tester) async {
      await pumpButton(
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
      final backgrounds = tester
          .widgetList<FilledButton>(find.byType(FilledButton))
          .map((b) => b.style!.backgroundColor!.resolve({}))
          .toList();
      expect(backgrounds, [
        colors.successContainer,
        colors.hintContainer,
        colors.correctiveContainer,
      ]);
      expect(backgrounds, isNot(contains(theme.colorScheme.errorContainer)));
    });
  });

  group('AppIconButton', () {
    testWidgets('尺寸：48 / 56；图标 24', (tester) async {
      await pumpButton(
        tester,
        const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            AppIconButton(
              key: Key('regular'),
              icon: Icons.close,
              tooltip: '关闭',
              onPressed: _noop,
            ),
            AppIconButton(
              key: Key('large'),
              icon: Icons.close,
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
      final icon = tester.widget<IconButton>(
        find.descendant(
          of: find.byKey(const Key('large')),
          matching: find.byType(IconButton),
        ),
      );
      expect(icon.iconSize, AppIconSizes.m);
    });

    testWidgets('tooltip 会成为读屏软件的标签', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpButton(
        tester,
        const AppIconButton(icon: Icons.close, tooltip: '关闭', onPressed: _noop),
      );
      expect(find.byTooltip('关闭'), findsOneWidget);
      final data = tester
          .getSemantics(find.byType(IconButton))
          .getSemanticsData();
      expect(data.tooltip, '关闭');
      expect(data.flagsCollection.isButton, isTrue);
      expect(data.hasAction(SemanticsAction.tap), isTrue);
      handle.dispose();
    });

    testWidgets('开关型：选中时换图标', (tester) async {
      Widget build(bool selected) => AppIconButton(
        icon: Icons.flashlight_off_outlined,
        selectedIcon: Icons.flashlight_on,
        selected: selected,
        tooltip: '补光',
        onPressed: () {},
      );
      await pumpButton(tester, build(false));
      expect(find.byIcon(Icons.flashlight_off_outlined), findsOneWidget);
      await pumpButton(tester, build(true));
      expect(find.byIcon(Icons.flashlight_on), findsOneWidget);
    });

    testWidgets('取景界面上的 overlay：半透明黑底白图标，禁用时也看得清', (tester) async {
      await pumpButton(
        tester,
        const AppIconButton(
          kind: AppIconButtonKind.overlay,
          icon: Icons.close,
          tooltip: '关闭',
          onPressed: null,
        ),
        brightness: Brightness.dark,
      );
      final style = tester.widget<IconButton>(find.byType(IconButton)).style!;
      expect(style.backgroundColor!.resolve({}), AppCameraColors.overlay);
      expect(
        style.backgroundColor!.resolve({WidgetState.disabled}),
        AppCameraColors.overlay,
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
