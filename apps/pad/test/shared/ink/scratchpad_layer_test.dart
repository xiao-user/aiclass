import 'package:aiclass_pad/design_system/design_system.dart';
import 'package:aiclass_pad/l10n/generated/app_localizations.dart';
import 'package:aiclass_pad/shared/feedback/feedback_providers.dart';
import 'package:aiclass_pad/shared/ink/ink_controller.dart';
import 'package:aiclass_pad/shared/ink/ink_models.dart';
import 'package:aiclass_pad/shared/ink/ink_surface.dart';
import 'package:aiclass_pad/shared/ink/scratchpad_layer.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/recording_feedback.dart';

/// 草稿纸：内容区左下角的悬浮按钮 + 点开的近全屏半透明弹层（docs/product/features/tutor.md「草稿纸」）。
void main() {
  const size = Size(1000, 700);
  const margin = EdgeInsets.fromLTRB(32, 24, 32, 24);
  late RecordingFeedback recording;
  late InkController controller;
  late List<bool> changes;
  var taps = 0;

  setUp(() {
    recording = RecordingFeedback();
    controller = InkController();
    changes = [];
    taps = 0;
  });

  tearDown(() => controller.dispose());

  /// 内容区：左上角（落在页边距里）一个能点的小块，中间一行字。
  Widget content() => Stack(
    children: [
      Positioned(
        left: 0,
        top: 0,
        width: 20,
        height: 20,
        child: GestureDetector(
          key: const Key('corner'),
          behavior: HitTestBehavior.opaque,
          onTap: () => taps++,
        ),
      ),
      const Center(child: Text('题目内容')),
    ],
  );

  Future<void> pump(
    WidgetTester tester, {
    bool open = false,
    bool disableAnimations = false,
    Widget? child,
    Widget Function(Widget layer)? around,
  }) async {
    tester.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [appFeedbackProvider.overrideWithValue(recording.feedback)],
        child: MaterialApp(
          theme: AppTheme.light(),
          locale: const Locale('zh', 'CN'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: [
            AppLocalizations.delegate,
            ...AppDesignScope.localizationsDelegates,
          ],
          builder: (context, c) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(disableAnimations: disableAnimations),
            child: AppDesignScope(child: c!),
          ),
          home: _Host(
            controller: controller,
            initialOpen: open,
            changes: changes,
            margin: margin,
            around: around,
            child: child ?? content(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Rect fabRect(WidgetTester tester) => tester.getRect(find.byType(AppFab));
  Rect panelRect(WidgetTester tester) =>
      tester.getRect(find.byType(AppFloatingPanel));
  final fullPanel = Rect.fromLTRB(
    margin.left,
    margin.top,
    size.width - margin.right,
    size.height - margin.bottom,
  );

  group('收起时', () {
    testWidgets('左下角一个「草稿纸」按钮，离左、下边各一个页边距；没有弹层和画布', (tester) async {
      await pump(tester);
      expect(find.text('草稿纸'), findsOneWidget);
      final fab = fabRect(tester);
      expect(fab.left, margin.left);
      expect(fab.bottom, size.height - margin.bottom);
      expect(fab.height, AppSizes.buttonLarge);
      expect(find.byType(AppFloatingPanel), findsNothing);
      expect(find.byType(InkSurface), findsNothing, reason: '收起时不挂载画布');
    });

    testWidgets('内容照常能点', (tester) async {
      await pump(tester);
      await tester.tap(find.byKey(const Key('corner')));
      expect(taps, 1);
    });
  });

  group('点开', () {
    testWidgets('弹层四边留的就是内容区的页边距：盖住整个内容区，按钮收进弹层', (tester) async {
      await pump(tester);
      await tester.tap(find.byType(AppFab));
      await tester.pumpAndSettle();

      expect(changes, [true]);
      expect(panelRect(tester), fullPanel);
      expect(find.byType(InkSurface), findsOneWidget);
      expect(find.byType(AppFab), findsNothing);
      expect(find.text('收起'), findsOneWidget);
    });

    testWidgets('工具栏在弹层的左下角（按钮原来的位置）：「收起」在最左，没有标题行', (tester) async {
      await pump(tester);
      final fab = fabRect(tester);
      await tester.tap(find.byType(AppFab));
      await tester.pumpAndSettle();

      final panel = panelRect(tester);
      final canvas = tester.getRect(find.byType(InkSurface));
      final collapse = tester.getRect(find.text('收起'));
      final eraser = tester.getRect(
        find.byWidgetPredicate((w) => w is AppIconButton && w.tooltip == '橡皮'),
      );
      expect(canvas.top, panel.top, reason: '顶上整块是书写区，没有标题行盖住下面的题');
      expect(collapse.top, greaterThanOrEqualTo(canvas.bottom));
      expect(eraser.top, greaterThanOrEqualTo(canvas.bottom));
      expect(collapse.left, lessThan(eraser.left));
      expect(collapse.left - panel.left, lessThan(AppSizes.buttonLarge));
      expect(panel.bottom - collapse.bottom, lessThan(AppSizes.buttonLarge));
      expect(fab.overlaps(collapse), isTrue, reason: '「收起」就在手指刚点过的地方：再点一下回去');
      expect(
        find.descendant(
          of: find.byType(AppFloatingPanel),
          matching: find.text('草稿纸'),
        ),
        findsNothing,
      );
    });

    testWidgets('底是半透明的纸（题目隐约透出来），画布本身不再铺一层不透明的纸', (tester) async {
      await pump(tester, open: true);
      final decoration =
          tester
                  .widget<DecoratedBox>(
                    find
                        .descendant(
                          of: find.byType(AppFloatingPanel),
                          matching: find.byType(DecoratedBox),
                        )
                        .first,
                  )
                  .decoration
              as ShapeDecoration;
      final paper = tester
          .element(find.byType(AppFloatingPanel))
          .appColors
          .scratchPaper;
      expect(decoration.color, paper);
      expect(paper.a, lessThan(1));
      expect(paper.a, greaterThan(0.5), reason: '太透明就看不清自己写的字');
      // 题目的文字还在弹层下面（只是点不到、读屏不读）
      expect(find.text('题目内容'), findsOneWidget);
    });

    testWidgets('弹层打开时，下面的内容点不到（连露在页边距里的部分也点不到）', (tester) async {
      await pump(tester, open: true);
      await tester.tap(find.byKey(const Key('corner')), warnIfMissed: false);
      expect(taps, 0);
    });

    testWidgets('读屏：打开后只剩弹层，下面的内容不读', (tester) async {
      final handle = tester.ensureSemantics();
      await pump(tester, open: true);
      expect(find.bySemanticsLabel('题目内容'), findsNothing);
      expect(find.bySemanticsLabel('草稿纸'), findsWidgets);
      handle.dispose();
    });

    testWidgets('打开前先收起键盘', (tester) async {
      final focus = FocusNode();
      addTearDown(focus.dispose);
      final text = TextEditingController();
      addTearDown(text.dispose);
      await pump(
        tester,
        child: EditableText(
          controller: text,
          focusNode: focus,
          style: const TextStyle(),
          cursorColor: const Color(0xFF000000),
          backgroundCursorColor: const Color(0xFF000000),
        ),
      );
      focus.requestFocus();
      await tester.pump();
      expect(focus.hasFocus, isTrue);

      await tester.tap(find.byType(AppFab));
      await tester.pumpAndSettle();
      expect(focus.hasFocus, isFalse);
    });

    testWidgets('专注区：打开、收起都没有声音和触感', (tester) async {
      await pump(tester);
      await tester.tap(find.byType(AppFab));
      await tester.pumpAndSettle();
      await tester.tap(find.text('收起'));
      await tester.pumpAndSettle();
      expect(recording.player.played, isEmpty);
      expect(recording.haptics.performed, isEmpty);
    });
  });

  group('收起', () {
    testWidgets('点「收起」：弹层收回，按钮回到原位，画布卸载', (tester) async {
      await pump(tester, open: true);
      await tester.tap(find.text('收起'));
      await tester.pumpAndSettle();

      expect(changes, [false]);
      expect(find.byType(AppFloatingPanel), findsNothing);
      expect(find.byType(InkSurface), findsNothing);
      final fab = fabRect(tester);
      expect(fab.left, margin.left);
      expect(fab.bottom, size.height - margin.bottom);
      // 内容又能点了
      await tester.tap(find.byKey(const Key('corner')));
      expect(taps, 1);
    });

    testWidgets('笔迹在控制器里：收起、再打开都在', (tester) async {
      await pump(tester);
      await tester.tap(find.byType(AppFab));
      await tester.pumpAndSettle();
      controller.commitStroke('s1', const [
        InkPoint(10, 10, 0.5),
        InkPoint(40, 40, 0.5),
      ]);
      await tester.tap(find.text('收起'));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(AppFab));
      await tester.pumpAndSettle();

      expect(controller.strokes.map((s) => s.id), ['s1']);
      expect(find.byType(InkSurface), findsOneWidget);
    });
  });

  group('动画', () {
    testWidgets('从左下角的按钮位置长出来：展开途中比完整的小，左边和下边不动', (tester) async {
      await pump(tester);
      await tester.tap(find.byType(AppFab));
      await tester.pump();
      await tester.pump(AppMotion.normal ~/ 3);

      final mid = panelRect(tester);
      expect(mid.width, lessThan(fullPanel.width));
      expect(mid.height, lessThan(fullPanel.height));
      expect(mid.left, closeTo(fullPanel.left, 0.5));
      expect(mid.bottom, closeTo(fullPanel.bottom, 0.5));

      await tester.pumpAndSettle();
      expect(panelRect(tester), fullPanel);
    });

    testWidgets('减少动态效果：点完立刻是展开的，收起也是立刻', (tester) async {
      await pump(tester, disableAnimations: true);
      await tester.tap(find.byType(AppFab));
      await tester.pump();
      expect(panelRect(tester), fullPanel);
      expect(find.byType(AppFab), findsNothing);

      await tester.tap(find.text('收起'));
      await tester.pump();
      expect(find.byType(AppFloatingPanel), findsNothing);
      expect(find.byType(AppFab), findsOneWidget);
      // forui 的按钮点完还有一个计时器：走完再结束测试
      await tester.pumpAndSettle();
    });
  });

  testWidgets('页面结构换了（旋转、窗口尺寸切换）：这一层重建后，开着的还是开着', (tester) async {
    final wide = ValueNotifier(true);
    addTearDown(wide.dispose);
    await pump(
      tester,
      open: true,
      around: (layer) => ValueListenableBuilder(
        valueListenable: wide,
        builder: (context, isWide, _) => isWide
            ? Row(children: [Expanded(child: layer)])
            : Column(children: [Expanded(child: layer)]),
      ),
    );
    expect(panelRect(tester), fullPanel);

    wide.value = false;
    await tester.pump();
    expect(panelRect(tester), fullPanel, reason: '新建的这一层一开始就是展开的，不会闪一下收起');
    expect(find.byType(AppFab), findsNothing);
  });
}

/// 开合放在外面的 State 里，和真正的页面一样。
class _Host extends StatefulWidget {
  const _Host({
    required this.controller,
    required this.initialOpen,
    required this.changes,
    required this.margin,
    required this.child,
    this.around,
  });

  final InkController controller;
  final bool initialOpen;
  final List<bool> changes;
  final EdgeInsets margin;
  final Widget child;
  final Widget Function(Widget layer)? around;

  @override
  State<_Host> createState() => _HostState();
}

class _HostState extends State<_Host> {
  late bool _open = widget.initialOpen;

  @override
  Widget build(BuildContext context) {
    final layer = ScratchpadLayer(
      controller: widget.controller,
      open: _open,
      onOpenChanged: (open) {
        widget.changes.add(open);
        setState(() => _open = open);
      },
      margin: widget.margin,
      child: widget.child,
    );
    return widget.around?.call(layer) ?? layer;
  }
}
