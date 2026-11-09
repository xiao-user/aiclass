import 'dart:ui' show PointerDeviceKind, SemanticsAction;

import 'package:aiclass_pad/design_system/design_system.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart';

import 'design_harness.dart';

void main() {
  group('AppButton 种类和尺寸', () {
    testWidgets('所有外观默认 M，SML 尺寸和加载态宽度稳定且不会重复执行', (tester) async {
      for (final kind in AppButtonKind.values) {
        await pumpDesign(
          tester,
          AppButton(label: '默认', kind: kind, onPressed: _noop),
        );
        expect(
          tester.getSize(find.byType(FButton)).height,
          AppSizes.buttonMedium,
        );
        for (final size in AppButtonSize.values) {
          var calls = 0;
          await pumpDesign(
            tester,
            AppButton(
              label: '继续',
              kind: kind,
              size: size,
              onPressed: () => calls++,
            ),
          );
          final bounds = tester.getSize(find.byType(FButton));
          expect(bounds.height, size.height);
          await pumpDesign(
            tester,
            AppButton(
              label: '继续',
              kind: kind,
              size: size,
              loading: true,
              onPressed: () => calls++,
            ),
          );
          await tester.pump(const Duration(milliseconds: 300));
          expect(tester.getSize(find.byType(FButton)), bounds);
          await tester.tap(find.byType(FButton), warnIfMissed: false);
          await tester.pump();
          expect(calls, 0);
        }
      }
    });

    testWidgets('描边按钮随深浅主题取色，按下保留轮廓，禁用变淡', (tester) async {
      for (final brightness in Brightness.values) {
        await pumpDesign(
          tester,
          const AppButton.outline(label: '重拍', onPressed: _noop),
          brightness: brightness,
        );
        await tester.pumpAndSettle();
        final component = find.byType(AppButton);
        final scheme = tester.element(component).colors;
        final colors = tester.element(component).appColors;
        final idle = shapeOf(tester, component);
        final shape = idle.shape as RoundedSuperellipseBorder;
        expect(shape.borderRadius, AppRadii.button);
        expect(shape.side.color, scheme.outlineVariant);
        expect(shape.side.width, AppSizes.borderStrong);
        expect(idle.color, scheme.surfaceContainerLowest);
        expect(textStyleOf(tester, find.text('重拍')).color, colors.brandFill);
        final gesture = await tester.startGesture(
          tester.getCenter(find.text('重拍')),
        );
        await tester.pumpAndSettle();
        final pressed = shapeOf(tester, component);
        expect(pressed.color, scheme.surfaceContainer);
        expect((pressed.shape as RoundedSuperellipseBorder).side, shape.side);
        await gesture.up();
        await tester.pumpAndSettle();
        expect(shapeOf(tester, component).color, idle.color);
        await pumpDesign(
          tester,
          const AppButton.outline(label: '重拍', onPressed: null),
          brightness: brightness,
        );
        await tester.pumpAndSettle();
        final disabled = shapeOf(tester, component);
        expect(
          (disabled.shape as RoundedSuperellipseBorder).side.color,
          AppButtonStyles.disabledBackground(scheme),
        );
        expect(
          textStyleOf(tester, find.text('重拍')).color,
          AppButtonStyles.disabledForeground(scheme),
        );
        expect(find.byKey(PressDepth.edgeKey), findsNothing);
      }
    });

    testWidgets('按住按钮只下沉，文字横纵尺寸与横向位置不变', (tester) async {
      for (final kind in AppButtonKind.values) {
        await pumpDesign(
          tester,
          AppButton(label: '按压', kind: kind, onPressed: _noop),
        );
        await tester.pumpAndSettle();
        final before = tester.getRect(find.text('按压'));
        final gesture = await tester.startGesture(
          tester.getCenter(find.text('按压')),
        );
        await tester.pumpAndSettle();
        final pressed = tester.getRect(find.text('按压'));
        expect(pressed.width, closeTo(before.width, 0.01));
        expect(pressed.height, closeTo(before.height, 0.01));
        expect(pressed.left, closeTo(before.left, 0.01));
        expect(
          pressed.top - before.top,
          closeTo(kind == AppButtonKind.text ? 0 : AppSizes.pressDepth, 0.1),
        );
        await gesture.up();
        await tester.pumpAndSettle();
        expect(tester.getRect(find.text('按压')).top, closeTo(before.top, 0.1));
      }
    });

    testWidgets('彩色底主按钮为白底蓝字，保留系统形状、按压及禁用状态', (tester) async {
      for (final brightness in Brightness.values) {
        final colors = brightness == Brightness.light
            ? AppColors.light
            : AppColors.dark;
        var taps = 0;
        await pumpDesign(
          tester,
          AppButton.primary(
            label: '开始',
            icon: AppIcons.practice,
            onColor: true,
            onPressed: () => taps++,
          ),
          brightness: brightness,
        );
        await tester.pumpAndSettle();
        expect(
          shapeOf(tester, find.byType(AppButton)).color,
          AppPalette.paperWhite,
        );
        expect(shapeOf(tester, find.byType(AppButton)).shape, AppShapes.button);
        expect(textStyleOf(tester, find.text('开始')).color, colors.brandFill);
        expect(
          iconThemeOf(tester, find.byIcon(AppIcons.practice)).color,
          colors.brandFill,
        );
        expect(find.byType(PressDepth), findsOneWidget);
        await tester.tap(find.text('开始'));
        await tester.pumpAndSettle();
        expect(taps, 1);
        await pumpDesign(
          tester,
          const AppButton.primary(label: '开始', onColor: true, onPressed: null),
          brightness: brightness,
        );
        await tester.pumpAndSettle();
        expect(
          shapeOf(tester, find.byType(AppButton)).color,
          isNot(AppPalette.paperWhite),
        );
      }
    });

    testWidgets('蓝、绿等实色按钮的文字与图标统一白色', (tester) async {
      for (final tone in AppTone.values) {
        await pumpDesign(
          tester,
          AppButton(
            label: '按钮',
            tone: tone,
            icon: AppIcons.check,
            onPressed: _noop,
          ),
        );
        expect(
          textStyleOf(tester, find.text('按钮')).color,
          AppPalette.paperWhite,
        );
        expect(
          iconThemeOf(tester, find.byIcon(AppIcons.check)).color,
          AppPalette.paperWhite,
        );
      }
    });

    testWidgets('品牌浅底与文字按钮：文字和图标使用主题蓝', (tester) async {
      for (final brightness in Brightness.values) {
        final colors = brightness == Brightness.light
            ? AppColors.light
            : AppColors.dark;
        for (final kind in [AppButtonKind.tonal, AppButtonKind.text]) {
          await tester.pumpWidget(
            designApp(
              AppButton(
                label: '按钮',
                kind: kind,
                icon: AppIcons.check,
                onPressed: _noop,
              ),
              brightness: brightness,
            ),
          );
          await tester.pumpAndSettle();
          expect(textStyleOf(tester, find.text('按钮')).color, colors.brandFill);
          expect(
            iconThemeOf(tester, find.byIcon(AppIcons.check)).color,
            colors.brandFill,
          );
        }
      }
    });

    testWidgets('五种写法都能渲染文字和图标', (tester) async {
      const buttons = <Widget>[
        AppButton.primary(label: '主', onPressed: _noop, icon: AppIcons.check),
        AppButton.secondary(label: '次', onPressed: _noop, icon: AppIcons.check),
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
      for (final label in ['主', '次', '文字', '删除', '提示']) {
        expect(find.text(label), findsOneWidget, reason: label);
      }
      expect(find.byIcon(AppIcons.check), findsNWidgets(buttons.length));
      expect(find.byType(FButton), findsNWidgets(buttons.length));
    });

    testWidgets('默认 M 48、显式 L 56、S 40 补足触控 48；实心和浅底多一条底边', (tester) async {
      Future<(double, double)> heightsOf(Widget button) async {
        await pumpDesign(tester, button);
        return (
          tester.getSize(find.byType(FButton)).height,
          tester.getSize(find.byType(AppButton)).height,
        );
      }

      expect(
        await heightsOf(const AppButton.primary(label: '主', onPressed: _noop)),
        (AppSizes.buttonMedium, AppSizes.buttonMedium + AppSizes.pressDepth),
      );
      expect(
        await heightsOf(
          const AppButton.primary(
            label: '主',
            onPressed: _noop,
            size: AppButtonSize.large,
          ),
        ),
        (AppSizes.buttonLarge, AppSizes.buttonLarge + AppSizes.pressDepth),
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

    testWidgets('本体、底边与焦点使用同一 button 超椭圆（16）', (tester) async {
      await pumpDesign(
        tester,
        const AppButton.primary(label: '主', onPressed: _noop),
      );
      final shape =
          shapeOf(tester, find.byType(AppButton)).shape
              as RoundedSuperellipseBorder;
      expect(shape.borderRadius, AppRadii.button);
      final edge = tester.widget<DecoratedBox>(find.byKey(PressDepth.edgeKey));
      expect((edge.decoration as ShapeDecoration).shape, AppShapes.button);
      expect(
        (edge.decoration as ShapeDecoration).color,
        AppColors.light.brandEdge,
      );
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

    testWidgets('label 和 child 二选一', (tester) async {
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
    });

    testWidgets('可以放自定义内容（公式、两行文字）', (tester) async {
      await pumpDesign(
        tester,
        const AppButton.secondary(
          onPressed: _noop,
          child: Column(children: [Text('第一行'), Text('第二行')]),
        ),
      );
      expect(find.text('第一行'), findsOneWidget);
      expect(find.text('第二行'), findsOneWidget);
    });

    testWidgets('相同尺寸按钮的文字角色一致，默认都用 M 的 labelLarge', (tester) async {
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
        theme.textTheme.labelLarge!.fontSize,
      );
      expect(
        textStyleOf(tester, find.text('文字')).fontSize,
        theme.textTheme.labelLarge!.fontSize,
      );
    });
  });

  group('AppButton 长内容', () {
    // 真题的选项常常是一整句话：按钮里的文字要能换行，不能冲出容器
    const longLabel = '这是一句很长的话，用来检查按钮里的文字会不会自己换行而不是冲出屏幕';
    const veryLongLabel = '$longLabel$longLabel$longLabel';

    testWidgets('窄容器里长文字换行，按钮不超过容器宽度，没有溢出', (tester) async {
      await pumpDesign(
        tester,
        const AppButton.secondary(label: longLabel, onPressed: _noop),
        width: 240,
      );
      expect(tester.takeException(), isNull, reason: '不应该有 RenderFlex 溢出');
      expect(
        tester.getSize(find.byType(AppButton)).width,
        lessThanOrEqualTo(240),
      );
      final text = tester.getSize(find.text(longLabel));
      expect(
        text.height,
        greaterThan(AppTheme.light().textTheme.labelLarge!.fontSize! * 1.5),
        reason: '文字应该排成了不止一行',
      );
    });

    testWidgets('带图标的长文字也能换行；图标仍在文字左边', (tester) async {
      await pumpDesign(
        tester,
        const AppButton.secondary(
          label: longLabel,
          icon: AppIcons.check,
          onPressed: _noop,
        ),
        width: 240,
      );
      expect(tester.takeException(), isNull);
      expect(
        tester.getSize(find.byType(AppButton)).width,
        lessThanOrEqualTo(240),
      );
      expect(
        tester.getCenter(find.byIcon(AppIcons.check)).dx,
        lessThan(tester.getCenter(find.text(longLabel)).dx),
      );
    });

    testWidgets('expand：撑满宽度，长文字换行', (tester) async {
      await pumpDesign(
        tester,
        const AppButton.primary(
          label: longLabel,
          onPressed: _noop,
          expand: true,
        ),
        width: 300,
      );
      expect(tester.takeException(), isNull);
      expect(tester.getSize(find.byType(AppButton)).width, 300);
      expect(tester.getSize(find.byType(FButton)).width, 300);
    });

    testWidgets('文字很多行时按钮跟着变高，文字不贴边', (tester) async {
      await pumpDesign(
        tester,
        const AppButton.secondary(label: veryLongLabel, onPressed: _noop),
        width: 200,
      );
      expect(tester.takeException(), isNull);
      final button = tester.getRect(find.byType(FButton));
      final text = tester.getRect(find.text(veryLongLabel));
      expect(button.height, greaterThan(AppSizes.buttonLarge));
      expect(
        text.top - button.top,
        greaterThanOrEqualTo(AppSpacing.xs),
        reason: '上下留一点空白',
      );
      expect(button.bottom - text.bottom, greaterThanOrEqualTo(AppSpacing.xs));
    });

    testWidgets('一行就放得下的文字：高度和宽度不受影响', (tester) async {
      await pumpDesign(
        tester,
        const AppButton.primary(label: '开始讲题', onPressed: _noop),
      );
      expect(
        tester.getSize(find.byType(FButton)).height,
        AppSizes.buttonMedium,
      );
      expect(
        tester.getSize(find.text('开始讲题')).height,
        lessThan(AppSizes.buttonLarge),
      );
    });

    testWidgets('宽度没有上限的地方（横向滚动、不受约束的 Row）也不会抛异常，文字保持一行', (tester) async {
      await pumpDesign(
        tester,
        const SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              AppButton.secondary(label: longLabel, onPressed: _noop),
              AppButton.text(label: '取消', onPressed: _noop),
            ],
          ),
        ),
        width: 240,
      );
      expect(tester.takeException(), isNull);
      expect(
        tester.getSize(find.text(longLabel)).height,
        lessThan(AppTheme.light().textTheme.labelLarge!.fontSize! * 1.5),
        reason: '没有宽度上限时不换行，和以前一样',
      );
    });

    testWidgets('加载中：长文字的按钮宽度也不变', (tester) async {
      await pumpDesign(
        tester,
        const AppButton.primary(label: longLabel, onPressed: _noop),
        width: 240,
      );
      final normal = tester.getSize(find.byType(FButton));
      await pumpDesign(
        tester,
        const AppButton.primary(
          label: longLabel,
          onPressed: _noop,
          loading: true,
        ),
        width: 240,
      );
      expect(tester.takeException(), isNull);
      expect(tester.getSize(find.byType(FButton)), normal);
    });

    testWidgets('字号放大到 130% 时，窄容器里的长文字仍然不溢出', (tester) async {
      await pumpDesign(
        tester,
        const AppButton.secondary(label: longLabel, onPressed: _noop),
        width: 200,
        textScaler: const TextScaler.linear(1.3),
      );
      expect(tester.takeException(), isNull);
      expect(
        tester.getSize(find.byType(AppButton)).width,
        lessThanOrEqualTo(200),
      );
    });
  });

  group('AppButton 状态', () {
    testWidgets('悬停可见反馈，键盘聚焦后 Enter 仅执行一次', (tester) async {
      var calls = 0;
      await pumpDesign(
        tester,
        AppButton.primary(label: '继续', onPressed: () => calls++),
      );
      final component = find.byType(AppButton);
      final idle = shapeOf(tester, component).color;
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: const Offset(799, 599));
      await mouse.moveTo(tester.getCenter(component));
      await tester.pumpAndSettle();
      expect(shapeOf(tester, component).color, isNot(idle));
      await mouse.removePointer();
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
      expect(FocusManager.instance.primaryFocus?.hasFocus, isTrue);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(calls, 1);
    });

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
        AppColors.light.brandFill,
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
        expect(
          shapeOf(tester, buttons.at(0)).color,
          theme.extension<AppColors>()!.brandFill,
        );
        expect(shapeOf(tester, buttons.at(1)).color, theme.colorScheme.error);
      });
    }

    testWidgets('复习自评三个按钮：Green / Amber / Red 浅底，纠正与危险操作共用 Red 色系', (
      tester,
    ) async {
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
      expect(colors.correctiveContainer, theme.colorScheme.errorContainer);
    });

    testWidgets('实心和浅底按钮保持无外围描边与按压底边；文字按钮保持透明', (tester) async {
      await pumpDesign(
        tester,
        const Column(
          children: [
            AppButton.primary(label: '主', onPressed: _noop),
            AppButton.secondary(label: '次', onPressed: _noop),
            AppButton.text(label: '文字', onPressed: _noop),
          ],
        ),
      );
      final buttons = find.byType(AppButton);
      for (var i = 0; i < 3; i++) {
        expect(
          (shapeOf(tester, buttons.at(i)).shape as RoundedSuperellipseBorder)
              .side,
          BorderSide.none,
          reason: '第 ${i + 1} 个按钮不该有描边',
        );
      }
      expect(shapeOf(tester, buttons.at(2)).color, isNull);
    });
  });

  group('AppIconButton', () {
    testWidgets('图标 SML 本体共用令牌，S 的外圈可点且触控至少 48', (tester) async {
      for (final size in AppButtonSize.values) {
        var calls = 0;
        await pumpDesign(
          tester,
          AppIconButton(
            icon: AppIcons.check,
            tooltip: '选择',
            size: size,
            onPressed: () => calls++,
          ),
        );
        final component = find.byType(AppIconButton);
        final bounds = tester.getRect(component);
        expect(tester.getSize(find.byType(FButton)), Size.square(size.height));
        expect(bounds.width, greaterThanOrEqualTo(AppSizes.minTouchTarget));
        expect(bounds.height, greaterThanOrEqualTo(AppSizes.minTouchTarget));
        await tester.tapAt(Offset(bounds.center.dx, bounds.top + 2));
        await tester.pumpAndSettle();
        expect(calls, 1);
      }
    });

    testWidgets('与文字按钮共用 M 48 / L 56，图标随尺寸变化', (tester) async {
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
              size: AppButtonSize.large,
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
      expect(
        shapeOf(tester, find.byType(AppIconButton)).color,
        AppTheme.light().colorScheme.primaryContainer,
      );
      expect(
        iconThemeOf(tester, find.byIcon(AppIcons.flashlightOn)).color,
        AppColors.light.brandFill,
      );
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
