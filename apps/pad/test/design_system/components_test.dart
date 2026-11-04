import 'package:aiclass_pad/design_system/design_system.dart';
import 'package:aiclass_pad/design_system/forui/superellipse_input_border.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart'
    show
        InputBorder,
        InputDecoration,
        InputDecorator,
        WidgetState,
        WidgetStateProperty;

import 'design_harness.dart';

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
    designApp(
      AppScaffold(
        showHeader: false,
        body: Center(child: child),
        bottomBar: bottom,
      ),
      brightness: brightness,
    ),
  );
}

void main() {
  testWidgets('彩色块内全局卡片、胶囊、标签和次要按钮统一白色 10% 底', (tester) async {
    await pumpIn(
      tester,
      SizedBox(
        width: 360,
        child: AppDarkScope(
          child: HubBlock(
            hue: HubHue.blue,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const AppCard(child: Text('例子')),
                AppCard(onTap: () {}, child: const Text('先学')),
                AppChip(label: '后学', onPressed: () {}),
                const TagChip(label: '学习中', tone: AppTone.brand),
                AppButton.secondary(label: '副按钮', onPressed: () {}),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    for (final type in [AppCard, AppChip, TagChip, AppButton]) {
      final controls = find.byType(type);
      for (var i = 0; i < controls.evaluate().length; i++) {
        expect(
          shapeOf(tester, controls.at(i)).color,
          HubPalette.glassFill,
          reason: '$type 使用同一个白色透明底令牌',
        );
      }
    }
    expect(textStyleOf(tester, find.text('例子')).color, HubPalette.onHub);
    expect(
      (shapeOf(tester, find.byType(AppCard).first).shape
              as RoundedSuperellipseBorder)
          .side,
      BorderSide.none,
    );
  });

  group('AppCard', () {
    testWidgets('默认：画布上的块层底色、不描边、16 圆角', (tester) async {
      await pumpIn(tester, const AppCard(child: Text('内容')));
      final card = shapeOf(tester, find.byType(AppCard));
      expect(card.color, AppColors.light.block);
      final shape = card.shape as RoundedSuperellipseBorder;
      expect(shape.borderRadius, AppRadii.card);
      expect(shape.side, BorderSide.none, reason: '块不描边（03 第 2.7 节）');
      expect(
        find.descendant(
          of: find.byType(AppCard),
          matching: find.byWidgetPredicate(
            (w) =>
                w is DecoratedBox &&
                w.position == DecorationPosition.foreground,
          ),
        ),
        findsNothing,
        reason: '没有前景描边层',
      );
    });

    testWidgets('卡片套卡片：底色逐层交替（画布 → 块 → 嵌入 → 块）', (tester) async {
      await pumpIn(
        tester,
        const AppCard(
          child: AppCard(child: AppCard(child: Text('三层'))),
        ),
      );
      final cards = find.byType(AppCard);
      expect(shapeOf(tester, cards.at(0)).color, AppColors.light.block);
      expect(shapeOf(tester, cards.at(1)).color, AppColors.light.inset);
      expect(shapeOf(tester, cards.at(2)).color, AppColors.light.block);
    });

    testWidgets('深色：块比画布亮、嵌入比块亮一档（不靠边框）', (tester) async {
      await pumpIn(
        tester,
        const AppCard(child: AppCard(child: Text('x'))),
        brightness: Brightness.dark,
      );
      final cards = find.byType(AppCard);
      expect(shapeOf(tester, cards.at(0)).color, AppColors.dark.block);
      expect(shapeOf(tester, cards.at(1)).color, AppColors.dark.inset);
    });

    testWidgets('传语气：浅底、无边框，里面的文字和图标默认取该语气的深色', (tester) async {
      await pumpIn(
        tester,
        const AppCard(
          tone: AppTone.hint,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [Icon(AppIcons.hint), Text('试一试')],
          ),
        ),
      );
      final card = shapeOf(tester, find.byType(AppCard));
      expect(card.color, AppColors.light.hintContainer);
      expect((card.shape as RoundedSuperellipseBorder).side, BorderSide.none);
      final text = tester.widget<RichText>(
        find.descendant(of: find.text('试一试'), matching: find.byType(RichText)),
      );
      expect(text.text.style!.color, AppColors.light.onHintContainer);
      expect(
        IconTheme.of(tester.element(find.byType(Icon))).color,
        AppColors.light.onHintContainer,
      );
    });

    for (final brightness in Brightness.values) {
      testWidgets('传语气 + subtle：用更淡的一档（${brightness.name}），文字仍取该语气的深色', (
        tester,
      ) async {
        final colors = brightness == Brightness.light
            ? AppColors.light
            : AppColors.dark;
        await pumpIn(
          tester,
          const AppCard(
            tone: AppTone.hint,
            subtle: true,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [Icon(AppIcons.hint), Text('试一试')],
            ),
          ),
          brightness: brightness,
        );
        await tester.pumpAndSettle();
        final card = shapeOf(tester, find.byType(AppCard));
        expect(card.color, colors.hintSubtle);
        expect(card.color, isNot(colors.hintContainer));
        expect((card.shape as RoundedSuperellipseBorder).side, BorderSide.none);
        expect(
          IconTheme.of(tester.element(find.byType(Icon))).color,
          colors.onHintContainer,
        );
      });
    }

    testWidgets('subtle 没有语气时不起作用：仍是所在层的底色', (tester) async {
      await pumpIn(tester, const AppCard(subtle: true, child: Text('内容')));
      expect(
        shapeOf(tester, find.byType(AppCard)).color,
        AppColors.light.block,
      );
    });

    testWidgets('选中：品牌浅底，不描边', (tester) async {
      await pumpIn(tester, const AppCard(selected: true, child: Text('内容')));
      final card = shapeOf(tester, find.byType(AppCard));
      expect(card.color, AppTheme.light().colorScheme.primaryContainer);
      expect((card.shape as RoundedSuperellipseBorder).side, BorderSide.none);
    });

    testWidgets('可点击：触发回调', (tester) async {
      var taps = 0;
      await pumpIn(
        tester,
        AppCard(onTap: () => taps++, child: const Text('点我')),
      );
      await tester.tap(find.text('点我'));
      await tester.pumpAndSettle();
      expect(taps, 1);
    });
  });

  group('AppCard 里有满铺的内容', () {
    testWidgets('内容按圆角裁切（草稿纸、图片贴边也不会盖住圆角）', (tester) async {
      await pumpIn(
        tester,
        const SizedBox(
          width: 300,
          height: 200,
          child: AppCard(
            padding: EdgeInsets.zero,
            child: ColoredBox(
              color: Color(0xFFFF0000),
              child: SizedBox.expand(),
            ),
          ),
        ),
      );
      final card = find.byType(AppCard);
      // 满铺的红色底在裁切之内
      expect(
        find.descendant(of: card, matching: find.byType(ClipPath)),
        findsWidgets,
      );
      expect(shapeOf(tester, card).shape, isA<RoundedSuperellipseBorder>());
    });
  });

  group('TagChip', () {
    testWidgets('按语气着色，胶囊形，图标 16', (tester) async {
      await pumpIn(
        tester,
        const TagChip(
          label: '独立完成',
          icon: AppIcons.star,
          tone: AppTone.success,
        ),
      );
      final chip = shapeOf(tester, find.byType(TagChip));
      expect(chip.color, AppColors.light.successContainer);
      expect(chip.shape, AppShapes.pill);
      expect(tester.widget<Icon>(find.byType(Icon)).size, AppIconSizes.xs);
    });

    testWidgets('默认是中性灰', (tester) async {
      await pumpIn(tester, const TagChip(label: '知识点'));
      expect(
        shapeOf(tester, find.byType(TagChip)).color,
        AppTheme.light().colorScheme.surfaceContainer,
      );
    });

    testWidgets('subtle：底色用语气的淡底，文字和图标仍是语气的深色；不传就是普通底色', (tester) async {
      await pumpIn(
        tester,
        const TagChip(
          label: '概念不清',
          icon: AppIcons.edit,
          tone: AppTone.corrective,
          subtle: true,
        ),
      );
      final chip = shapeOf(tester, find.byType(TagChip));
      expect(chip.color, AppColors.light.correctiveSubtle);
      expect(chip.color, isNot(AppColors.light.correctiveContainer));
      expect(chip.shape, AppShapes.pill);
      expect(
        tester.widget<Text>(find.text('概念不清')).style!.color,
        AppColors.light.onCorrectiveContainer,
      );
      expect(
        tester.widget<Icon>(find.byType(Icon)).color,
        AppColors.light.onCorrectiveContainer,
      );

      await pumpIn(
        tester,
        const TagChip(label: '概念不清', tone: AppTone.corrective),
      );
      expect(
        shapeOf(tester, find.byType(TagChip)).color,
        AppColors.light.correctiveContainer,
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
      final decoration = box.decoration as ShapeDecoration;
      expect(decoration.color, AppColors.light.correctiveContainer);
      expect(decoration.shape, AppShapes.control);
    });

    testWidgets('subtle：底色用语气的淡底，图标和文字仍是语气的深色；不传就是普通底色', (tester) async {
      Color fillOf() {
        final box = tester.widget<DecoratedBox>(
          find
              .descendant(
                of: find.byType(AppCallout),
                matching: find.byType(DecoratedBox),
              )
              .first,
        );
        return (box.decoration as ShapeDecoration).color!;
      }

      await pumpIn(
        tester,
        const SizedBox(
          width: 500,
          child: AppCallout(
            tone: AppTone.hint,
            subtle: true,
            label: '提示 L1',
            message: '想想单位',
          ),
        ),
      );
      expect(fillOf(), AppColors.light.hintSubtle);
      expect(fillOf(), isNot(AppColors.light.hintContainer));
      expect(
        tester.widget<Icon>(find.byIcon(AppTone.hint.icon)).color,
        AppColors.light.onHintContainer,
      );

      await pumpIn(
        tester,
        const SizedBox(
          width: 500,
          child: AppCallout(
            tone: AppTone.hint,
            label: '提示 L1',
            message: '想想单位',
          ),
        ),
      );
      expect(fillOf(), AppColors.light.hintContainer);
    });

    testWidgets('可以放自定义内容和自定义图标；操作按钮触发回调', (tester) async {
      var retried = 0;
      await pumpIn(
        tester,
        SizedBox(
          width: 500,
          child: AppCallout(
            tone: AppTone.hint,
            icon: AppIcons.offline,
            actionLabel: '重试',
            onAction: () => retried++,
            child: const Text('自定义内容'),
          ),
        ),
      );
      expect(find.text('自定义内容'), findsOneWidget);
      expect(find.byIcon(AppIcons.offline), findsOneWidget);
      expect(find.byIcon(AppTone.hint.icon), findsNothing);
      await tester.tap(find.text('重试'));
      await tester.pumpAndSettle();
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
        AppButton.secondary(label: '重拍', onPressed: () {}),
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
        tester.getTopRight(find.widgetWithText(AppButton, '确认')).dx,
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
      final retake = tester.getSize(find.widgetWithText(AppButton, '重拍')).width;
      final confirm = tester
          .getSize(find.widgetWithText(AppButton, '确认'))
          .width;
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
        tester.getTopRight(find.widgetWithText(AppButton, '识别')).dx,
        1000 - AppSpacing.xl,
      );
    });
  });

  group('AppBottomPanel', () {
    testWidgets('块层底色，不画顶线；里面的输入框取嵌入层', (tester) async {
      await pumpIn(
        tester,
        const AppBottomPanel(child: Text('输入区')),
        window: const Size(800, 600),
      );
      final box = tester.widget<DecoratedBox>(
        find
            .descendant(
              of: find.byType(AppBottomPanel),
              matching: find.byType(DecoratedBox),
            )
            .first,
      );
      final decoration = box.decoration as BoxDecoration;
      expect(decoration.color, AppColors.light.block);
      expect(decoration.border, isNull, reason: '不画顶线');
    });
  });

  group('BusyOverlay', () {
    testWidgets('显示进度说明，挡住下面的点击', (tester) async {
      var taps = 0;
      await tester.pumpWidget(
        designApp(
          Stack(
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
      );
      expect(find.text('正在识别题目…'), findsOneWidget);
      expect(find.byType(FCircularProgress), findsOneWidget);
      await tester.tap(find.text('下面的按钮'), warnIfMissed: false);
      expect(taps, 0);
    });

    for (final brightness in Brightness.values) {
      testWidgets('底色取当前主题的页面底色，文字可读（${brightness.name}）', (tester) async {
        await tester.pumpWidget(
          designApp(
            const Stack(
              children: [Positioned.fill(child: BusyOverlay(message: '处理中'))],
            ),
            brightness: brightness,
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
    // forui 的输入框把边框、底色交给 Material 的 InputDecorator 画；
    // 边框随状态（聚焦、错误）变化，要按状态解析
    InputDecoration decorationOfField(WidgetTester tester) =>
        tester.widget<InputDecorator>(find.byType(InputDecorator)).decoration;

    SuperellipseInputBorder borderIn(
      InputDecoration decoration, [
      Set<WidgetState> states = const {},
    ]) =>
        WidgetStateProperty.resolveAs<InputBorder?>(decoration.border, states)!
            as SuperellipseInputBorder;

    for (final brightness in Brightness.values) {
      testWidgets('放在底部输入面板里也看得见：底色比面板深（浅）一档，不靠边框（${brightness.name}）', (
        tester,
      ) async {
        await pumpIn(
          tester,
          const SizedBox(),
          brightness: brightness,
          window: const Size(800, 600),
          bottom: const AppBottomPanel(child: AppTextField()),
        );
        final colors = brightness == Brightness.light
            ? AppColors.light
            : AppColors.dark;
        final decoration = decorationOfField(tester);
        // 曾经的问题：输入框填充色和面板同色、又没有边框，完全看不出往哪儿输入。
        // 现在输入框取"面板这一层的下一层"，永远和面板错开一档，不需要边框
        expect(decoration.filled, isTrue);
        expect(decoration.fillColor, isNot(colors.block));
        expect(decoration.fillColor, colors.inset);
        final border = borderIn(decoration);
        expect(border.borderSide, BorderSide.none);
        expect(border.borderRadius, AppRadii.control);
      });
    }

    testWidgets('不描边；聚焦时有 2 dp 品牌蓝焦点环；出错又聚焦时焦点环变红', (tester) async {
      await pumpIn(tester, const SizedBox(width: 400, child: AppTextField()));
      final decoration = decorationOfField(tester);
      final theme = AppTheme.light();

      expect(borderIn(decoration).borderSide, BorderSide.none);
      final focused = borderIn(decoration, {WidgetState.focused});
      expect(focused.borderSide.color, theme.colorScheme.primary);
      expect(focused.borderSide.width, AppSizes.borderStrong);

      expect(
        borderIn(decoration, {WidgetState.error}).borderSide,
        BorderSide.none,
        reason: '出错靠纠正浅底和红字，不画红框',
      );
      final errorFocused = borderIn(decoration, {
        WidgetState.error,
        WidgetState.focused,
      });
      expect(errorFocused.borderSide.color, theme.colorScheme.error);

      // 点一下输入框，焦点真的落进去
      await tester.tap(find.byType(AppTextField));
      await tester.pumpAndSettle();
      final editable = tester.widget<EditableText>(find.byType(EditableText));
      expect(editable.focusNode.hasFocus, isTrue);
    });

    testWidgets('能输入文字、显示标签和说明；errorText 显示错误', (tester) async {
      final controller = TextEditingController();
      addTearDown(controller.dispose);
      await pumpIn(
        tester,
        SizedBox(
          width: 400,
          child: AppTextField(
            controller: controller,
            label: '昵称',
            hint: '请输入',
            helper: '最多 12 个字',
            maxLength: 12,
          ),
        ),
      );
      await tester.pump();
      expect(find.text('昵称'), findsOneWidget);
      expect(find.text('最多 12 个字'), findsOneWidget);
      await tester.enterText(find.byType(EditableText), '小明');
      expect(controller.text, '小明');

      await pumpIn(
        tester,
        const SizedBox(width: 400, child: AppTextField(errorText: '不能为空')),
      );
      await tester.pump();
      expect(find.text('不能为空'), findsOneWidget);
      expect(
        decorationOfField(tester).fillColor,
        AppTheme.light().colorScheme.errorContainer,
        reason: '出错：纠正浅底',
      );
    });
  });

  group('AppAvatar', () {
    testWidgets('显示昵称首字；没有昵称时显示人形图标', (tester) async {
      await pumpIn(tester, const AppAvatar(initial: '明'));
      expect(find.text('明'), findsOneWidget);
      await pumpIn(tester, const AppAvatar());
      expect(find.byIcon(AppIcons.me), findsOneWidget);
      await pumpIn(tester, const AppAvatar(initial: ''));
      expect(find.byIcon(AppIcons.me), findsOneWidget);
    });

    testWidgets('默认 56，品牌蓝浅底', (tester) async {
      await pumpIn(tester, const AppAvatar(initial: '明'));
      expect(tester.getSize(find.byType(AppAvatar)), const Size.square(56));
      expect(
        fillColorOf(tester, find.byType(AppAvatar)),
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
      await tester.tap(find.byIcon(AppIcons.backspace)); // 12
      await tester.tap(find.text('4')); // 124
      expect(entered, isEmpty);
      await tester.tap(find.text('5')); // 1245
      await tester.pumpAndSettle();
      expect(entered, ['1245']);

      key.currentState!.clear();
      await tester.pump();
      await tester.tap(find.text('9'));
      await tester.pumpAndSettle();
      expect(entered, ['1245'], reason: '清空后才输了一位，不会再触发');
    });

    testWidgets('锁定时数字键不可点，并且外观变灰', (tester) async {
      var completed = 0;
      Widget pad({required bool enabled}) => PinPad(
        enabled: enabled,
        onCompleted: (_) => completed++,
        errorText: enabled ? null : '错误次数太多，请 1 分钟后再试',
      );
      final key1 = find.widgetWithText(FButton, '1');

      await pumpIn(tester, pad(enabled: true), window: const Size(800, 900));
      final enabledFill = shapeOf(tester, key1).color;

      await pumpIn(tester, pad(enabled: false), window: const Size(800, 900));
      expect(find.text('错误次数太多，请 1 分钟后再试'), findsOneWidget);
      expect(tester.widget<FButton>(key1).onPress, isNull);
      expect(shapeOf(tester, key1).color, isNot(enabledFill));
      await tester.tap(find.text('1'), warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(completed, 0);
    });

    testWidgets('数字键是圆形，边长 76', (tester) async {
      await pumpIn(
        tester,
        PinPad(onCompleted: (_) {}),
        window: const Size(800, 900),
      );
      final key5 = find.widgetWithText(FButton, '5');
      expect(tester.getSize(key5), const Size.square(AppSizes.pinKey));
      expect(shapeOf(tester, key5).shape, isA<CircleBorder>());
    });
  });
}
