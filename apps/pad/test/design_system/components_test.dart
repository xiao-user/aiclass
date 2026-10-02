import 'package:aiclass_pad/design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> pumpIn(
  WidgetTester tester,
  Widget child, {
  Brightness brightness = Brightness.light,
  Size? window,
  Widget? bottom,
}) async {
  if (window != null) {
    tester.view
      ..physicalSize = window
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }
  await tester.pumpWidget(
    MaterialApp(
      theme: brightness == Brightness.light
          ? AppTheme.light()
          : AppTheme.dark(),
      home: Scaffold(
        body: Center(child: child),
        bottomNavigationBar: bottom,
      ),
    ),
  );
}

Material _cardMaterial(WidgetTester tester) => tester.widget<Material>(
  find
      .descendant(of: find.byType(AppCard), matching: find.byType(Material))
      .first,
);

void main() {
  group('AppCard', () {
    testWidgets('默认：白底、1 dp 细边框、16 圆角', (tester) async {
      await pumpIn(tester, const AppCard(child: Text('内容')));
      final theme = AppTheme.light();
      final material = _cardMaterial(tester);
      expect(material.color, theme.colorScheme.surfaceContainerLowest);
      final shape = material.shape! as RoundedRectangleBorder;
      expect(shape.borderRadius, AppRadii.card);
      expect(shape.side.color, theme.colorScheme.outlineVariant);
      expect(shape.side.width, 1);
    });

    testWidgets('传语气：浅底、无边框，里面的文字和图标默认取该语气的深色', (tester) async {
      await pumpIn(
        tester,
        const AppCard(
          tone: AppTone.hint,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [Icon(Icons.lightbulb_outline_rounded), Text('试一试')],
          ),
        ),
      );
      final material = _cardMaterial(tester);
      expect(material.color, AppColors.light.hintContainer);
      expect((material.shape! as RoundedRectangleBorder).side, BorderSide.none);
      final text = tester.widget<RichText>(
        find.descendant(of: find.text('试一试'), matching: find.byType(RichText)),
      );
      expect(text.text.style!.color, AppColors.light.onHintContainer);
      expect(
        IconTheme.of(tester.element(find.byType(Icon))).color,
        AppColors.light.onHintContainer,
      );
    });

    testWidgets('选中：边框变成 2 dp 品牌蓝', (tester) async {
      await pumpIn(tester, const AppCard(selected: true, child: Text('内容')));
      final side =
          (_cardMaterial(tester).shape! as RoundedRectangleBorder).side;
      expect(side.color, AppTheme.light().colorScheme.primary);
      expect(side.width, AppSizes.borderStrong);
    });

    testWidgets('可点击：触发回调', (tester) async {
      var taps = 0;
      await pumpIn(
        tester,
        AppCard(onTap: () => taps++, child: const Text('点我')),
      );
      await tester.tap(find.text('点我'));
      expect(taps, 1);
    });
  });

  group('TagChip', () {
    testWidgets('按语气着色，胶囊形，图标 16', (tester) async {
      await pumpIn(
        tester,
        const TagChip(
          label: '独立完成',
          icon: Icons.star_rounded,
          tone: AppTone.success,
        ),
      );
      final box = tester.widget<DecoratedBox>(
        find
            .descendant(
              of: find.byType(TagChip),
              matching: find.byType(DecoratedBox),
            )
            .first,
      );
      final decoration = box.decoration as BoxDecoration;
      expect(decoration.color, AppColors.light.successContainer);
      expect(decoration.borderRadius, AppRadii.pill);
      expect(tester.widget<Icon>(find.byType(Icon)).size, AppIconSizes.xs);
    });

    testWidgets('默认是中性灰', (tester) async {
      await pumpIn(tester, const TagChip(label: '知识点'));
      final box = tester.widget<DecoratedBox>(
        find
            .descendant(
              of: find.byType(TagChip),
              matching: find.byType(DecoratedBox),
            )
            .first,
      );
      expect(
        (box.decoration as BoxDecoration).color,
        AppTheme.light().colorScheme.surfaceContainer,
      );
    });
  });

  group('AppCallout', () {
    testWidgets('文字、默认语气图标、小标题', (tester) async {
      await pumpIn(
        tester,
        const SizedBox(
          width: 500,
          child: AppCallout(
            tone: AppTone.corrective,
            label: '还差一点',
            message: '第二步移项时，符号要变',
          ),
        ),
      );
      expect(find.text('还差一点'), findsOneWidget);
      expect(find.text('第二步移项时，符号要变'), findsOneWidget);
      expect(find.byIcon(AppTone.corrective.icon), findsOneWidget);
      final box = tester.widget<DecoratedBox>(
        find
            .descendant(
              of: find.byType(AppCallout),
              matching: find.byType(DecoratedBox),
            )
            .first,
      );
      final decoration = box.decoration as BoxDecoration;
      expect(decoration.color, AppColors.light.correctiveContainer);
      expect(decoration.borderRadius, AppRadii.control);
    });

    testWidgets('可以放自定义内容和自定义图标；操作按钮触发回调', (tester) async {
      var retried = 0;
      await pumpIn(
        tester,
        SizedBox(
          width: 500,
          child: AppCallout(
            tone: AppTone.hint,
            icon: Icons.wifi_off_rounded,
            actionLabel: '重试',
            onAction: () => retried++,
            child: const Text('自定义内容'),
          ),
        ),
      );
      expect(find.text('自定义内容'), findsOneWidget);
      expect(find.byIcon(Icons.wifi_off_rounded), findsOneWidget);
      expect(find.byIcon(AppTone.hint.icon), findsNothing);
      await tester.tap(find.text('重试'));
      expect(retried, 1);
    });

    testWidgets('横幅：撑满一行、没有圆角', (tester) async {
      await pumpIn(
        tester,
        const AppCallout.banner(tone: AppTone.hint, message: '网络已断开'),
        window: const Size(800, 600),
      );
      expect(tester.getSize(find.byType(AppCallout)).width, 800);
      final box = tester.widget<DecoratedBox>(
        find
            .descendant(
              of: find.byType(AppCallout),
              matching: find.byType(DecoratedBox),
            )
            .first,
      );
      expect((box.decoration as BoxDecoration).borderRadius, isNull);
    });

    testWidgets('图标落在第一行文字的正中', (tester) async {
      await pumpIn(
        tester,
        const SizedBox(
          width: 500,
          child: AppCallout(
            tone: AppTone.hint,
            message: '这是一段很长很长的文字，需要换行才能放得下，所以有好几行内容',
          ),
        ),
      );
      final icon = tester.getCenter(find.byIcon(AppTone.hint.icon)).dy;
      final firstLine = tester.getRect(find.byType(Text)).top;
      final textStyle = AppTheme.light().textTheme.bodyLarge!;
      final lineHeight = textStyle.fontSize! * textStyle.height!;
      expect(icon, closeTo(firstLine + lineHeight / 2, 2));
    });

    testWidgets('带按钮的横幅：文字和按钮垂直居中（按钮触控区 48 高，不能贴顶对齐）', (tester) async {
      await pumpIn(
        tester,
        AppCallout.banner(
          tone: AppTone.hint,
          message: '网络好像断了',
          actionLabel: '重试',
          onAction: () {},
        ),
        window: const Size(800, 600),
      );
      final text = tester.getCenter(find.text('网络好像断了')).dy;
      final action = tester.getCenter(find.text('重试')).dy;
      final icon = tester.getCenter(find.byIcon(AppTone.hint.icon)).dy;
      expect(action, closeTo(text, 1));
      expect(icon, closeTo(text, 1));
    });

    testWidgets('message 和 child 必须二选一', (tester) async {
      expect(() => AppCallout(tone: AppTone.hint), throwsAssertionError);
      expect(
        () => AppCallout(message: 'a', child: const Text('b')),
        throwsAssertionError,
      );
    });
  });

  group('AppActionBar', () {
    Widget bar() => AppActionBar(
      leading: const Text('拖动四个角，把题目框进来'),
      actions: [
        AppButton.outline(label: '重拍', onPressed: () {}),
        AppButton.primary(label: '确认', onPressed: () {}),
      ],
    );

    testWidgets('宽窗：说明在左，按钮在右，主按钮在最右', (tester) async {
      await pumpIn(
        tester,
        const SizedBox(),
        bottom: bar(),
        window: const Size(1000, 700),
      );
      final hint = tester.getCenter(find.text('拖动四个角，把题目框进来')).dx;
      final retake = tester.getCenter(find.text('重拍')).dx;
      final confirm = tester.getCenter(find.text('确认')).dx;
      expect(hint, lessThan(retake));
      expect(retake, lessThan(confirm));
      expect(
        tester.getTopRight(find.byType(FilledButton)).dx,
        1000 - AppSpacing.xl,
      );
    });

    testWidgets('窄窗：按钮撑满一行、平分宽度，说明在按钮上面', (tester) async {
      await pumpIn(
        tester,
        const SizedBox(),
        bottom: bar(),
        window: const Size(400, 700),
      );
      final retake = tester.getSize(find.byType(OutlinedButton)).width;
      final confirm = tester.getSize(find.byType(FilledButton)).width;
      expect(retake, closeTo(confirm, 0.5));
      expect(
        retake + confirm + AppSpacing.m,
        closeTo(400 - AppSpacing.xl * 2, 0.5),
      );
      expect(
        tester.getCenter(find.text('拖动四个角，把题目框进来')).dy,
        lessThan(tester.getCenter(find.text('确认')).dy),
      );
    });

    testWidgets('只有一个按钮时也靠右（宽窗）', (tester) async {
      await pumpIn(
        tester,
        const SizedBox(),
        bottom: AppActionBar(
          actions: [AppButton.primary(label: '识别', onPressed: () {})],
        ),
        window: const Size(1000, 700),
      );
      expect(
        tester.getTopRight(find.byType(FilledButton)).dx,
        1000 - AppSpacing.xl,
      );
    });
  });

  group('AppBottomPanel', () {
    testWidgets('浅灰底 + 顶部细线', (tester) async {
      await pumpIn(
        tester,
        const AppBottomPanel(child: Text('输入区')),
        window: const Size(800, 600),
      );
      final theme = AppTheme.light();
      final box = tester.widget<DecoratedBox>(
        find
            .descendant(
              of: find.byType(AppBottomPanel),
              matching: find.byType(DecoratedBox),
            )
            .first,
      );
      final decoration = box.decoration as BoxDecoration;
      expect(decoration.color, theme.colorScheme.surfaceContainerLow);
      expect(
        (decoration.border! as Border).top.color,
        theme.colorScheme.outlineVariant,
      );
    });
  });

  group('BusyOverlay', () {
    testWidgets('显示进度说明，挡住下面的点击', (tester) async {
      var taps = 0;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: Scaffold(
            body: Stack(
              children: [
                Center(
                  child: GestureDetector(
                    onTap: () => taps++,
                    child: const Text('下面的按钮'),
                  ),
                ),
                const Positioned.fill(child: BusyOverlay(message: '正在识别题目…')),
              ],
            ),
          ),
        ),
      );
      expect(find.text('正在识别题目…'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      await tester.tap(find.text('下面的按钮'), warnIfMissed: false);
      expect(taps, 0);
    });

    for (final brightness in Brightness.values) {
      testWidgets('底色取当前主题的页面底色，文字可读（${brightness.name}）', (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            theme: brightness == Brightness.light
                ? AppTheme.light()
                : AppTheme.dark(),
            home: const Scaffold(
              body: Stack(
                children: [Positioned.fill(child: BusyOverlay(message: '处理中'))],
              ),
            ),
          ),
        );
        final theme = brightness == Brightness.light
            ? AppTheme.light()
            : AppTheme.dark();
        final box = tester.widget<ColoredBox>(
          find
              .descendant(
                of: find.byType(BusyOverlay),
                matching: find.byType(ColoredBox),
              )
              .first,
        );
        expect(box.color.a, closeTo(0.8, 0.01));
        expect(box.color.withValues(alpha: 1), theme.colorScheme.surface);
      });
    }
  });

  group('输入框', () {
    for (final brightness in Brightness.values) {
      testWidgets('放在底部输入面板里也看得见：底色和面板不同，并且有边框（${brightness.name}）', (
        tester,
      ) async {
        await pumpIn(
          tester,
          const SizedBox(),
          brightness: brightness,
          window: const Size(800, 600),
          bottom: const AppBottomPanel(child: TextField()),
        );
        final theme = brightness == Brightness.light
            ? AppTheme.light()
            : AppTheme.dark();
        final decoration = tester
            .widget<InputDecorator>(find.byType(InputDecorator))
            .decoration;
        final panel = theme.colorScheme.surfaceContainerLow;
        // 曾经的问题：输入框填充色和面板同色、又没有边框，完全看不出往哪儿输入
        expect(
          decoration.fillColor ?? theme.inputDecorationTheme.fillColor,
          isNot(panel),
        );
        expect(
          theme.inputDecorationTheme.fillColor,
          theme.colorScheme.surfaceContainerLowest,
        );
        final border =
            theme.inputDecorationTheme.enabledBorder! as OutlineInputBorder;
        expect(border.borderSide.color, theme.colorScheme.outline);
        expect(border.borderSide.style, BorderStyle.solid);
        expect(border.borderRadius, AppRadii.control);
      });
    }

    testWidgets('聚焦时边框变成 2 dp 品牌蓝', (tester) async {
      final theme = AppTheme.light();
      final focused =
          theme.inputDecorationTheme.focusedBorder! as OutlineInputBorder;
      expect(focused.borderSide.color, theme.colorScheme.primary);
      expect(focused.borderSide.width, AppSizes.borderStrong);
    });
  });

  group('AppAvatar', () {
    testWidgets('显示昵称首字；没有昵称时显示人形图标', (tester) async {
      await pumpIn(tester, const AppAvatar(initial: '明'));
      expect(find.text('明'), findsOneWidget);
      await pumpIn(tester, const AppAvatar());
      expect(find.byIcon(Icons.person_rounded), findsOneWidget);
      await pumpIn(tester, const AppAvatar(initial: ''));
      expect(find.byIcon(Icons.person_rounded), findsOneWidget);
    });

    testWidgets('默认 56，品牌蓝浅底', (tester) async {
      await pumpIn(tester, const AppAvatar(initial: '明'));
      expect(tester.getSize(find.byType(CircleAvatar)), const Size.square(56));
      final avatar = tester.widget<CircleAvatar>(find.byType(CircleAvatar));
      expect(
        avatar.backgroundColor,
        AppTheme.light().colorScheme.primaryContainer,
      );
    });
  });

  group('PinPad', () {
    testWidgets('输满 4 位触发 onCompleted，退格删一位，clear 清空', (tester) async {
      final key = GlobalKey<PinPadState>();
      final entered = <String>[];
      await pumpIn(
        tester,
        PinPad(key: key, onCompleted: entered.add, backspaceLabel: '删除'),
        window: const Size(800, 900),
      );
      for (final digit in ['1', '2', '3']) {
        await tester.tap(find.text(digit));
      }
      await tester.tap(find.byTooltip('删除')); // 12
      await tester.tap(find.text('4')); // 124
      expect(entered, isEmpty);
      await tester.tap(find.text('5')); // 1245
      await tester.pumpAndSettle();
      expect(entered, ['1245']);

      key.currentState!.clear();
      await tester.pump();
      await tester.tap(find.text('9'));
      expect(entered, ['1245'], reason: '清空后才输了一位，不会再触发');
    });

    testWidgets('锁定时数字键不可点，并且外观变灰', (tester) async {
      var completed = 0;
      await pumpIn(
        tester,
        PinPad(
          enabled: false,
          onCompleted: (_) => completed++,
          errorText: '错误次数太多，请 1 分钟后再试',
        ),
        window: const Size(800, 900),
      );
      expect(find.text('错误次数太多，请 1 分钟后再试'), findsOneWidget);
      final key1 = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, '1'),
      );
      expect(key1.onPressed, isNull);
      final style = key1.style!;
      expect(
        style.backgroundColor!.resolve({WidgetState.disabled}),
        isNot(style.backgroundColor!.resolve({})),
      );
      await tester.tap(find.text('1'), warnIfMissed: false);
      expect(completed, 0);
    });

    testWidgets('数字键是圆形，边长 76', (tester) async {
      await pumpIn(
        tester,
        PinPad(onCompleted: (_) {}),
        window: const Size(800, 900),
      );
      expect(
        tester.getSize(find.widgetWithText(FilledButton, '5')),
        const Size.square(AppSizes.pinKey),
      );
      final style = tester
          .widget<FilledButton>(find.widgetWithText(FilledButton, '5'))
          .style!;
      expect(style.shape!.resolve({}), isA<CircleBorder>());
    });
  });
}
