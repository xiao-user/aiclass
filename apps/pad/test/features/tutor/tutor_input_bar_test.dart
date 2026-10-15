import 'package:aiclass_pad/design_system/design_system.dart';
import 'package:aiclass_pad/features/tutor/domain/tutor_protocol.dart';
import 'package:aiclass_pad/features/tutor/presentation/widgets/tutor_input_bar.dart';
import 'package:aiclass_pad/l10n/generated/app_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// 讲题输入区：AI 在等什么，输入区就变成什么（docs/product/features/tutor.md）。
/// 选项都是真题（题库里导入的）里的写法：公式、整句话、很长的式子。
void main() {
  final sent = <(StudentInput, String)>[];

  setUp(sent.clear);

  Future<void> pumpBar(
    WidgetTester tester,
    AwaitingInput awaiting, {
    double width = 600,
    double scale = 1,
    bool compact = false,
    HintState hint = const HintState(),
  }) async {
    tester.view
      ..physicalSize = Size(width, 1600)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        locale: const Locale('zh', 'CN'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: [
          AppLocalizations.delegate,
          ...AppDesignScope.localizationsDelegates,
        ],
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(scale)),
          child: AppDesignScope(child: child!),
        ),
        home: Align(
          alignment: Alignment.bottomCenter,
          child: TutorInputBar(
            compact: compact,
            awaiting: awaiting,
            hint: hint,
            responding: false,
            onSend: (input, display) => sent.add((input, display)),
            onStop: () {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  /// 某个字母的选项块（字母徽章里的那个字）。
  Finder option(String letter) => find.widgetWithText(AppOptionTile, letter);

  AwaitingInput choices(List<String> texts) => AwaitingInput(
    kind: AwaitingKind.choice,
    choices: [
      for (var i = 0; i < texts.length; i++)
        InputChoice(key: 'abcdef'[i], text: texts[i]),
    ],
  );

  // 真题里的选项（CMM-Math，已导入题库）
  const shortOptions = [
    r'$45^{\circ}$',
    r'$40^{\circ}$',
    r'$35^{\circ}$',
    r'$30^{\circ}$',
  ];
  const longOptions = [
    r'该函数图象的对称轴是直线 $x=1$',
    r'该函数图象与 $y$ 轴有可能交于 $\left(0, \frac{1}{2}\right)$',
    r'该函数图象与 $x$ 轴的交点一定位于 $y$ 轴的右侧',
    r'若点 $A\left(c-1, y_{1}\right), B\left(c, y_{2}\right)$ 是该函数图象上的两点, 则 $y_{1}<y_{2}$',
  ];

  for (final scale in [1.0, 1.3]) {
    testWidgets('底部输入区 × $scale 字号：快捷提示在输入框上方，文字仍可提交', (tester) async {
      await pumpBar(tester, const AwaitingInput(), compact: true, scale: scale);
      final field = find.byType(AppTextField);
      final hint = find.byWidgetPredicate(
        (w) => w is AppTutorQuickAction && w.emphasis,
      );
      expect(tester.getRect(hint).bottom, lessThan(tester.getRect(field).top));
      final send = find.byWidgetPredicate(
        (w) => w is AppTutorComposerButton && w.primary,
      );
      expect(
        tester.getSize(send).height,
        greaterThanOrEqualTo(AppSizes.buttonLarge),
      );
      expect(tester.widget<AppTextField>(field).compact, isTrue);
      await tester.enterText(find.byType(EditableText), '我知道进价');
      await tester.tap(send);
      await tester.pumpAndSettle();
      expect(sent.single.$1, const StudentInput.text(text: '我知道进价'));
      expect(tester.takeException(), isNull);
    });
  }

  group('选择题：点选项就是作答', () {
    testWidgets('选项都很短：一排等宽的选项块，点哪个就发出哪个选项', (tester) async {
      await pumpBar(tester, choices(shortOptions), width: 900);
      expect(find.byType(AppOptionTile), findsNWidgets(4));
      expect(find.byType(ChoiceTile), findsNothing);
      final tiles = [
        for (final letter in ['A', 'B', 'C', 'D'])
          tester.getRect(option(letter)),
      ];
      expect(tiles.map((t) => t.top).toSet(), hasLength(1), reason: '放得下时排成一排');
      expect(tiles.map((t) => t.width).toSet(), hasLength(1), reason: '等宽');

      await tester.tap(option('B'));
      await tester.pumpAndSettle();
      expect(sent, hasLength(1));
      expect(sent.single.$1, const StudentInput.choice(key: 'b'));
      expect(sent.single.$2, r'B. $40^{\circ}$'); // 对话里显示学生选了什么
      expect(tester.takeException(), isNull);
    });

    testWidgets('一排放不下就换行：每块不窄于最小宽度，仍然等宽', (tester) async {
      await pumpBar(tester, choices(shortOptions), width: 420);
      final tiles = [
        for (final letter in ['A', 'B', 'C', 'D'])
          tester.getRect(option(letter)),
      ];
      expect(tiles.map((t) => t.width).toSet(), hasLength(1));
      expect(
        tiles.first.width,
        greaterThanOrEqualTo(AppSizes.optionTileMinWidth),
      );
      expect(
        tiles.map((t) => t.top).toSet().length,
        greaterThan(1),
        reason: '420 宽放不下一排四块，要换行',
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('选项块有读屏标签："B，内容"，公式的美元符号不读出来', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpBar(tester, choices(shortOptions), width: 900);
      expect(
        find.bySemanticsLabel(RegExp(r'^B，40\^\{\\circ\}$')),
        findsOneWidget,
      );
      handle.dispose();
    });

    testWidgets('选项是整句话、长公式：一行一个整行的选项块，文字换行不溢出', (tester) async {
      await pumpBar(tester, choices(longOptions));
      expect(find.byType(AppOptionTile), findsNWidgets(4));
      final tiles = [
        for (final letter in ['A', 'B', 'C', 'D'])
          tester.getRect(option(letter)),
      ];
      expect(tiles.map((t) => t.left).toSet(), hasLength(1));
      expect(tiles.map((t) => t.width).toSet(), hasLength(1), reason: '整行');
      expect(tiles.map((t) => t.top).toSet(), hasLength(4), reason: '一行一个');

      await tester.tap(option('D'));
      await tester.pumpAndSettle();
      expect(sent.single.$1, const StudentInput.choice(key: 'd'));
      expect(tester.takeException(), isNull);
    });

    testWidgets('只要有一个选项长，全部改成整行的选项块（不能一排里夹一个整行的）', (tester) async {
      await pumpBar(
        tester,
        choices([r'$1$', r'$2$', r'该函数图象与 $x$ 轴的交点一定位于 $y$ 轴的右侧']),
      );
      expect(find.byType(AppOptionTile), findsNWidgets(3));
      final tops = {
        for (final letter in ['A', 'B', 'C'])
          tester.getRect(option(letter)).top,
      };
      expect(tops, hasLength(3));
    });

    testWidgets('窄窗口、字号 130%：长选项照样放得下', (tester) async {
      await pumpBar(tester, choices(longOptions), width: 420, scale: 1.3);
      expect(tester.takeException(), isNull);
      await tester.tap(option('C'));
      await tester.pumpAndSettle();
      expect(sent.single.$1, const StudentInput.choice(key: 'c'));
    });

    testWidgets('窄窗口、字号 130%：短选项换行，也不溢出', (tester) async {
      await pumpBar(tester, choices(shortOptions), width: 360, scale: 1.3);
      expect(tester.takeException(), isNull);
      await tester.tap(option('A'));
      await tester.pumpAndSettle();
      expect(sent.single.$1, const StudentInput.choice(key: 'a'));
    });

    testWidgets('选择题的输入区没有数学符号快捷键（选项就是答案）', (tester) async {
      await pumpBar(tester, choices(shortOptions));
      expect(find.text('√'), findsNothing);
    });
  });

  group('数字题、文字题', () {
    testWidgets('提示锁定原因保留，未解锁可询问，全部用完后不可再发送', (tester) async {
      await pumpBar(
        tester,
        const AwaitingInput(),
        hint: const HintState(
          nextLevel: 4,
          available: false,
          lockedReason: HintLockReason.needAttempts,
          attemptsNeeded: 2,
        ),
      );
      final hint = find.byWidgetPredicate(
        (w) => w is AppTutorQuickAction && w.emphasis,
      );
      expect(tester.widget<AppTutorQuickAction>(hint).helper, isNotEmpty);
      await tester.tap(hint);
      await tester.pumpAndSettle();
      expect(sent.single.$1, const StudentInput.hintRequest(level: 4));
      sent.clear();
      await pumpBar(
        tester,
        const AwaitingInput(),
        hint: const HintState(
          available: false,
          lockedReason: HintLockReason.maxReached,
        ),
      );
      expect(tester.widget<AppTutorQuickAction>(hint).onPressed, isNull);
      expect(sent, isEmpty);
    });

    testWidgets('数字题：带单位，输入"3/4"原样交给网关解析', (tester) async {
      await pumpBar(
        tester,
        const AwaitingInput(kind: AwaitingKind.number, unit: '元'),
      );
      expect(find.byType(AppOptionTile), findsNothing);
      expect(find.text('元'), findsOneWidget);
      // 单位离输入框的右边框留一格，不贴边
      final gap =
          tester.getRect(find.byType(AppTextField)).right -
          tester.getRect(find.text('元')).right;
      expect(gap, greaterThanOrEqualTo(AppSpacing.m));

      await tester.enterText(find.byType(EditableText), '3/4');
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await tester.pumpAndSettle();
      expect(sent.single.$1, const StudentInput.number(value: '3/4'));
      expect(sent.single.$2, '3/4 元');
    });

    testWidgets('文字题：无符号快捷栏，仍可直接输入数学表达式', (tester) async {
      await pumpBar(tester, const AwaitingInput(kind: AwaitingKind.text));
      expect(find.text('√'), findsNothing);
      await tester.enterText(find.byType(EditableText), '√2');
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await tester.pumpAndSettle();
      expect(sent.single.$1, const StudentInput.text(text: '√2'));
    });

    testWidgets('"我已经做出来了"等快捷回复：作为命令发出', (tester) async {
      await pumpBar(tester, choices(shortOptions));
      await tester.tap(find.text('我已经做出来了'));
      await tester.pumpAndSettle();
      expect(
        sent.single.$1,
        const StudentInput.command(command: TutorCommand.iSolvedIt),
      );
    });
  });
}
