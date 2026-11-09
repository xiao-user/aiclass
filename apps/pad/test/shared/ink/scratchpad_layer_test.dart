import 'package:aiclass_pad/core/error/app_exception.dart';
import 'package:aiclass_pad/design_system/design_system.dart';
import 'package:aiclass_pad/l10n/generated/app_localizations.dart';
import 'package:aiclass_pad/l10n/labels.dart';
import 'package:aiclass_pad/shared/feedback/feedback_providers.dart';
import 'package:aiclass_pad/shared/ink/ink_controller.dart';
import 'package:aiclass_pad/shared/ink/ink_models.dart';
import 'package:aiclass_pad/shared/ink/ink_reading.dart';
import 'package:aiclass_pad/shared/ink/ink_surface.dart';
import 'package:aiclass_pad/shared/ink/scratchpad_layer.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/fake_ink_reader.dart';
import '../../support/pad_actions.dart';
import '../../support/recording_feedback.dart';

/// 草稿纸：内容区左下角的悬浮按钮 + 点开的近全屏半透明弹层（docs/product/features/tutor.md「草稿纸」）。
void main() {
  const size = Size(1000, 700);
  const margin = EdgeInsets.fromLTRB(32, 24, 32, 24);
  late RecordingFeedback recording;
  late InkController controller;
  late List<bool> changes;
  late FakeInkReader reader;
  late List<InkReading> reads;
  late List<List<InkStroke>> asks;
  var taps = 0;

  setUp(() {
    recording = RecordingFeedback();
    controller = InkController();
    changes = [];
    reader = FakeInkReader();
    reads = [];
    asks = [];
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
    bool canRead = false,
    bool canAsk = false,
    Size windowSize = size,
    double textScale = 1,
  }) async {
    tester.view
      ..physicalSize = windowSize
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appFeedbackProvider.overrideWithValue(recording.feedback),
          inkReaderProvider.overrideWithValue(reader),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          locale: const Locale('zh', 'CN'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: [
            AppLocalizations.delegate,
            ...AppDesignScope.localizationsDelegates,
          ],
          builder: (context, c) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              disableAnimations: disableAnimations,
              textScaler: TextScaler.linear(textScale),
            ),
            child: AppDesignScope(child: c!),
          ),
          home: _Host(
            controller: controller,
            initialOpen: open,
            changes: changes,
            margin: margin,
            around: around,
            onRead: canRead ? reads.add : null,
            onAsk: canAsk ? asks.add : null,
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

  testWidgets('草稿纸清空也用覆盖整个窗口的确认，不局限在纸张内', (tester) async {
    await pump(tester, open: true, canRead: true);
    controller.commitStroke('keep', const [InkPoint(100, 100, 0.5)]);
    await tester.pump();
    await tester.tap(
      find.byWidgetPredicate((w) => w is AppTrayButton && w.tooltip == '清空'),
    );
    await tester.pumpAndSettle();
    final barrier = find.byType(ModalBarrier).last;
    expect(tester.getRect(barrier), const Rect.fromLTWH(0, 0, 1000, 700));
    expect(
      tester.widget<ModalBarrier>(barrier).color,
      tester.element(find.byType(AppDialog)).appColors.scrim,
    );
    await tester.tapAt(const Offset(8, 8));
    await tester.pumpAndSettle();
    expect(controller.strokes, hasLength(1));
    expect(find.byType(AppFloatingPanel), findsOneWidget);
    expect(changes, isEmpty);
  });

  group('收起时', () {
    testWidgets('左下角一个「草稿纸」按钮，离左、下边各一个页边距；没有弹层和画布', (tester) async {
      await pump(tester);
      expect(find.text('草稿纸'), findsOneWidget);
      final fab = fabRect(tester);
      expect(fab.left, margin.left);
      expect(fab.bottom, size.height - margin.bottom);
      expect(fab.height, AppSizes.buttonMedium);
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

    testWidgets('工具托盘在弹层底部那一行（按钮原来的位置）：「收起」在最左，托盘在剩下的宽度里居中，没有标题行', (
      tester,
    ) async {
      await pump(tester);
      final fab = fabRect(tester);
      await tester.tap(find.byType(AppFab));
      await tester.pumpAndSettle();

      final panel = panelRect(tester);
      final canvas = tester.getRect(find.byType(InkSurface));
      final collapse = tester.getRect(find.text('收起'));
      final collapseButton = tester.getRect(
        find.widgetWithText(AppButton, '收起'),
      );
      final tray = tester.getRect(find.byType(AppToolTray));
      expect(canvas.top, panel.top, reason: '顶上整块是书写区，没有标题行盖住下面的题');
      expect(collapse.top, greaterThanOrEqualTo(canvas.bottom));
      expect(
        tray.top,
        greaterThanOrEqualTo(canvas.bottom),
        reason: '托盘在书写区下面的一行里，不盖在原生画布上',
      );
      expect(tray.bottom, lessThanOrEqualTo(panel.bottom));
      expect(collapseButton.right, lessThanOrEqualTo(tray.left));
      expect(
        tray.center.dx,
        closeTo((collapseButton.right + panel.right - AppSpacing.s) / 2, 0.5),
        reason: '在「收起」右边剩下的宽度里居中',
      );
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

  group('识别（草稿纸识别，docs/product/features/tutor.md）', () {
    /// 写一笔，让草稿纸不是空的。
    void write() => controller.commitStroke('s${controller.strokes.length}', [
      const InkPoint(100, 100, 0.5),
      const InkPoint(200, 100, 0.5),
    ]);

    Finder readButton() => find.byWidgetPredicate(
      (w) => w is AppTrayButton && (w.tooltip == '识别' || w.tooltip == '正在识别草稿'),
    );
    bool enabled(WidgetTester tester) =>
        tester.widget<AppTrayButton>(readButton()).onPressed != null;

    testWidgets('页面没给地方放文字：没有「识别」', (tester) async {
      await pump(tester, open: true);
      expect(padAction('识别'), findsNothing);
      expect(find.byType(AppToolTray), findsOneWidget);
    });

    testWidgets('页面给了地方：识别在共用托盘内部，紧邻清空', (tester) async {
      await pump(tester, open: true, canRead: true);
      final collapse = tester.getRect(find.widgetWithText(AppButton, '收起'));
      final read = tester.getRect(readButton());
      final tray = tester.getRect(find.byType(AppToolTray));
      final panel = panelRect(tester);

      expect(read.right, closeTo(tray.right - AppSpacing.l, 0.5));
      expect(collapse.right, lessThanOrEqualTo(tray.left));
      expect(tray.contains(read.center), isTrue);
      expect(
        tray.center.dx,
        closeTo((collapse.right + panel.right - AppSpacing.s) / 2, 0.5),
        reason: '整个托盘在收起按钮右侧居中',
      );
      expect(read.center.dy, closeTo(collapse.center.dy, 0.5));
    });

    testWidgets('草稿纸是空的：不可点；写了字就可以点', (tester) async {
      await pump(tester, open: true, canRead: true);
      expect(enabled(tester), isFalse);

      write();
      await tester.pump();
      expect(enabled(tester), isTrue);
    });

    testWidgets('点了才识别：读点下去那一刻的笔迹，成功后文字交给页面、草稿纸收起', (tester) async {
      await pump(tester, open: true, canRead: true);
      write();
      await tester.pump();
      expect(reader.requests, isEmpty, reason: '写字不会触发上传');

      await tester.tap(readButton());
      await tester.pumpAndSettle();

      expect(reader.requests, hasLength(1));
      expect(reads, hasLength(1));
      expect(reads.single.result, 'x=2');
      expect(changes, [false], reason: '页面收到文字后草稿纸收起');
      expect(find.byType(AppFloatingPanel), findsNothing);
      expect(controller.strokes, hasLength(1), reason: '笔迹还在');
    });

    testWidgets('识别中：按钮转圈、不能再点；草稿纸仍可继续写', (tester) async {
      reader.hold = true;
      await pump(tester, open: true, canRead: true);
      write();
      await tester.pump();

      await tester.tap(readButton());
      await tester.pump();
      expect(enabled(tester), isFalse);
      expect(
        tester.widget<AppTrayButton>(readButton()).loading,
        isTrue,
        reason: '转圈',
      );
      await tester.tap(readButton(), warnIfMissed: false);
      await tester.pump();
      expect(reader.requests, hasLength(1), reason: '再点没有第二次请求');

      write();
      await tester.pump();
      expect(controller.strokes, hasLength(2), reason: '识别中还能写字');

      reader.release();
      await tester.pumpAndSettle();
      expect(reads, hasLength(1));
    });

    testWidgets('识别中读屏读「正在识别草稿」：宽窗转圈时按钮里的字是透明的，读屏只会念「加载中」', (tester) async {
      final semantics = tester.ensureSemantics();
      reader.hold = true;
      await pump(tester, open: true, canRead: true);
      write();
      await tester.pump();
      expect(find.bySemanticsLabel('识别'), findsOneWidget);

      await tester.tap(readButton());
      await tester.pump();
      expect(find.bySemanticsLabel('正在识别草稿'), findsOneWidget);
      expect(find.bySemanticsLabel('识别'), findsNothing);
      expect(find.bySemanticsLabel('加载中'), findsNothing);

      // 识别完（没认出来），按钮回到「识别」
      reader.answer = null;
      reader.release();
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('识别'), findsOneWidget);
      expect(find.bySemanticsLabel('正在识别草稿'), findsNothing);
      semantics.dispose();
    });

    testWidgets('识别中读屏读「正在识别草稿」：窄窗只有图标，读屏和提示都换成这句', (tester) async {
      final semantics = tester.ensureSemantics();
      reader.hold = true;
      await pump(
        tester,
        open: true,
        canRead: true,
        windowSize: const Size(420, 700),
      );
      write();
      await tester.pump();
      Finder iconButton(String label) => find.byWidgetPredicate(
        (widget) => widget is AppTrayButton && widget.tooltip == label,
      );
      expect(find.bySemanticsLabel('识别'), findsOneWidget);

      await tester.tap(iconButton('识别'));
      await tester.pump();
      expect(iconButton('识别'), findsNothing);
      expect(find.bySemanticsLabel('正在识别草稿'), findsOneWidget);
      expect(find.bySemanticsLabel('识别'), findsNothing);

      reader.release();
      await tester.pumpAndSettle();
      semantics.dispose();
    });

    testWidgets('没认出来：提示，笔迹和草稿纸都不动，可以再点', (tester) async {
      reader.answer = null;
      await pump(tester, open: true, canRead: true);
      write();
      await tester.pump();

      await tester.tap(readButton());
      await tester.pumpAndSettle();

      expect(find.text('没认出来，字写大一点、清楚一点再试一次'), findsOneWidget);
      expect(reads, isEmpty);
      expect(changes, isEmpty, reason: '草稿纸没有收起');
      expect(find.byType(AppFloatingPanel), findsOneWidget);
      expect(enabled(tester), isTrue);
    });

    testWidgets('网络或服务出错：按错误类型提示，笔迹不动，可以再点', (tester) async {
      reader.error = const NetworkException('offline');
      await pump(tester, open: true, canRead: true);
      write();
      await tester.pump();

      await tester.tap(readButton());
      await tester.pumpAndSettle();

      final l10n = await AppLocalizations.delegate.load(
        const Locale('zh', 'CN'),
      );
      expect(
        find.text(l10n.errorMessage(const NetworkException('offline'))),
        findsOneWidget,
      );
      expect(reads, isEmpty);
      expect(find.byType(AppFloatingPanel), findsOneWidget);
      expect(enabled(tester), isTrue);
    });

    testWidgets('识别途中点「收起」：这次识别取消，结果丢掉，不提示', (tester) async {
      reader.hold = true;
      await pump(tester, open: true, canRead: true);
      write();
      await tester.pump();
      await tester.tap(readButton());
      await tester.pump();

      await tester.tap(find.text('收起'));
      await tester.pumpAndSettle();
      expect(reader.requests.single.isCancelled, isTrue);

      reader.release();
      await tester.pumpAndSettle();
      expect(reads, isEmpty);
      expect(find.text('没认出来，字写大一点、清楚一点再试一次'), findsNothing);
    });

    testWidgets('识别途中换了一张纸：取消，结果不会写到别的题', (tester) async {
      reader.hold = true;
      await pump(tester, open: true, canRead: true);
      write();
      await tester.pump();
      await tester.tap(readButton());
      await tester.pump();

      final other = InkController();
      addTearDown(other.dispose);
      final first = controller;
      controller = other;
      await pump(tester, open: true, canRead: true);
      controller = first;

      expect(reader.requests.single.isCancelled, isTrue);
      reader.release();
      await tester.pumpAndSettle();
      expect(reads, isEmpty);
    });

    testWidgets('识别途中页面不再收文字（比如这道题讲完了）：取消', (tester) async {
      reader.hold = true;
      await pump(tester, open: true, canRead: true);
      write();
      await tester.pump();
      await tester.tap(readButton());
      await tester.pump();

      await pump(tester, open: true);
      expect(reader.requests.single.isCancelled, isTrue);
      expect(padAction('识别'), findsNothing);
      reader.release();
      await tester.pumpAndSettle();
      expect(reads, isEmpty);
    });

    testWidgets('识别途中离开页面：取消', (tester) async {
      reader.hold = true;
      await pump(tester, open: true, canRead: true);
      write();
      await tester.pump();
      await tester.tap(readButton());
      await tester.pump();

      await tester.pumpWidget(const SizedBox.shrink());
      expect(reader.requests.single.isCancelled, isTrue);
      reader.release();
      await tester.pumpAndSettle();
      expect(reads, isEmpty);
    });

    testWidgets('专注区：识别没有声音和触感', (tester) async {
      await pump(tester, open: true, canRead: true);
      write();
      await tester.pump();
      await tester.tap(readButton());
      await tester.pumpAndSettle();

      expect(reads, hasLength(1));
      expect(recording.player.played, isEmpty);
      expect(recording.haptics.performed, isEmpty);
    });

    testWidgets('窄窗：只留图标（读屏和提示仍是「识别」），按钮不占字', (tester) async {
      await pump(
        tester,
        open: true,
        canRead: true,
        windowSize: const Size(420, 700),
      );
      expect(find.text('识别'), findsNothing);
      final button = find.byWidgetPredicate(
        (widget) => widget is AppTrayButton && widget.tooltip == '识别',
      );
      expect(button, findsOneWidget);

      write();
      await tester.pump();
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(reads, hasLength(1));
    });
  });

  group('当新题问（docs/product/features/tutor.md「当新题问」）', () {
    /// 写一笔，让草稿纸不是空的。
    void write() => controller.commitStroke('s${controller.strokes.length}', [
      const InkPoint(100, 100, 0.5),
      const InkPoint(200, 100, 0.5),
    ]);

    Finder askButton() => padAction('当新题问');
    Finder iconOf(String label) => find.byWidgetPredicate(
      (widget) => widget is AppTrayButton && widget.tooltip == label,
    );

    testWidgets('页面没给地方带去：没有「当新题问」', (tester) async {
      await pump(tester, open: true, canRead: true);
      expect(askButton(), findsNothing);
      expect(iconOf('当新题问'), findsNothing);
    });

    testWidgets('页面给了当新题问：动作也在共用托盘内部', (tester) async {
      await pump(tester, open: true, canAsk: true);
      final collapse = tester.getRect(find.widgetWithText(AppButton, '收起'));
      final ask = tester.getRect(askButton());
      final tray = tester.getRect(find.byType(AppToolTray));

      expect(ask.right, closeTo(tray.right - AppSpacing.l, 0.5));
      expect(tray.contains(ask.center), isTrue);
      expect(
        tray.center.dx,
        closeTo(
          (collapse.right + panelRect(tester).right - AppSpacing.s) / 2,
          0.5,
        ),
        reason: '整个托盘在收起按钮右侧居中',
      );
      expect(ask.center.dy, closeTo(collapse.center.dy, 0.5));
    });

    testWidgets('草稿纸是空的：不可点；写了字就可以点', (tester) async {
      await pump(tester, open: true, canAsk: true);
      expect(tester.widget<AppTrayButton>(askButton()).onPressed, isNull);
      await tester.tap(askButton(), warnIfMissed: false);
      await tester.pump();
      expect(asks, isEmpty);

      write();
      await tester.pumpAndSettle();
      expect(tester.widget<AppTrayButton>(askButton()).onPressed, isNotNull);
    });

    testWidgets('点了：把现在的笔迹原样交给页面，草稿纸收起，笔迹还留在这张纸上；不识别、不上传、不弹窗', (tester) async {
      await pump(tester, open: true, canAsk: true);
      write();
      write();
      await tester.pump();
      final before = controller.strokes;

      await tester.tap(askButton());
      await tester.pumpAndSettle();

      expect(asks, hasLength(1));
      expect(asks.single.map((s) => s.id), before.map((s) => s.id));
      expect(
        asks.single.expand((s) => s.points).map((p) => (p.x, p.y, p.pressure)),
        before.expand((s) => s.points).map((p) => (p.x, p.y, p.pressure)),
        reason: '一个点都没变',
      );
      expect(changes, [false], reason: '草稿纸收起');
      expect(find.byType(AppFloatingPanel), findsNothing);
      expect(controller.strokes, hasLength(2), reason: '这张纸上原样留着');
      expect(reader.requests, isEmpty, reason: '点「当新题问」本身不上传');
      expect(find.byType(AppDialog), findsNothing);
    });

    testWidgets('交出去的是一份拷贝：之后在纸上清空、再写，都不会动它', (tester) async {
      await pump(tester, open: true, canAsk: true);
      write();
      await tester.pump();
      await tester.tap(askButton());
      await tester.pumpAndSettle();
      final handed = asks.single;

      controller.clear();
      write();
      write();
      expect(handed, hasLength(1));
      expect(handed.single.id, 's0');
      expect(
        () => handed.add(handed.single),
        throwsUnsupportedError,
        reason: '页面拿到的是只读的一份',
      );
    });

    testWidgets('读草稿的过程中：「当新题问」暂时不可点也不转圈，点了没有反应', (tester) async {
      reader.hold = true;
      await pump(tester, open: true, canRead: true, canAsk: true);
      write();
      await tester.pump();

      await tester.tap(padAction('识别'));
      await tester.pump();
      expect(tester.widget<AppTrayButton>(askButton()).onPressed, isNull);
      expect(tester.widget<AppTrayButton>(askButton()).loading, isFalse);
      await tester.tap(askButton(), warnIfMissed: false);
      await tester.pump();
      expect(asks, isEmpty);
      expect(changes, isEmpty, reason: '没有收起，正在读的那次也没被取消');
      expect(reader.requests.single.isCancelled, isFalse);

      reader.release();
      await tester.pumpAndSettle();
      expect(reads, hasLength(1));
      expect(asks, isEmpty);
    });

    testWidgets('专注区：没有声音和触感', (tester) async {
      await pump(tester, open: true, canAsk: true);
      write();
      await tester.pump();
      await tester.tap(askButton());
      await tester.pumpAndSettle();
      expect(asks, hasLength(1));
      expect(recording.player.played, isEmpty);
      expect(recording.haptics.performed, isEmpty);
    });

    testWidgets('两个按钮一起：都与清空统一为浅底图标，托盘完整露出来', (tester) async {
      await pump(
        tester,
        open: true,
        canRead: true,
        canAsk: true,
        windowSize: const Size(1180, 820),
      );
      for (final label in ['识别', '当新题问']) {
        expect(padAction(label), findsOneWidget);
        expect(iconOf(label), findsOneWidget);
        expect(find.text(label), findsNothing);
      }
      final tray = tester.getRect(find.byType(AppToolTray));
      final read = tester.getRect(padAction('识别'));
      final ask = tester.getRect(askButton());
      expect(read.center.dy, closeTo(tray.center.dy, 0.5), reason: '和托盘一行');
      expect(tray.contains(read.center), isTrue);
      expect(read.right, lessThanOrEqualTo(ask.left - AppSpacing.s));
      final scroll = tester.state<ScrollableState>(
        find.descendant(
          of: find.byType(AppToolTray),
          matching: find.byType(Scrollable),
        ),
      );
      expect(scroll.position.maxScrollExtent, 0, reason: '横屏里两个按钮没有把托盘挤得要横向滚动');

      write();
      await tester.pump();
      await tester.tap(askButton());
      await tester.pumpAndSettle();
      expect(asks, hasLength(1));
    });

    // 动作始终在同一个托盘内；按可用宽度决定带字或只留图标，不另起按钮行。
    for (final (name, windowSize, read, ask, _) in [
      ('窄窗，一个按钮', const Size(420, 700), true, false, false),
      ('窄窗，两个按钮', const Size(320, 700), true, true, false),
      ('中等，一个按钮', const Size(700, 1000), true, false, true),
      ('中等，两个按钮', const Size(700, 1000), true, true, true),
      ('横屏，一个按钮', const Size(1000, 700), true, false, true),
      ('横屏下限，两个按钮', const Size(840, 700), true, true, true),
      ('横屏，两个按钮', const Size(1000, 700), true, true, true),
      ('大屏，两个按钮', const Size(1300, 800), true, true, true),
    ]) {
      testWidgets('所有尺寸都是圆形图标：$name（${windowSize.width.toInt()} 宽）', (
        tester,
      ) async {
        await pump(
          tester,
          open: true,
          canRead: read,
          canAsk: ask,
          windowSize: windowSize,
        );
        final labels = [if (read) '识别', if (ask) '当新题问'];
        for (final label in labels) {
          expect(padAction(label), findsOneWidget);
          expect(iconOf(label), findsOneWidget);
          expect(find.text(label), findsNothing);
        }
        expect(tester.takeException(), isNull);
      });
    }

    group('竖屏、窄窗：动作仍在同一个托盘内', () {
      Future<void> pumpTwo(
        WidgetTester tester,
        Size size, {
        double textScale = 1,
      }) => pump(
        tester,
        open: true,
        canRead: true,
        canAsk: true,
        windowSize: size,
        textScale: textScale,
      );

      ScrollableState trayScroll(WidgetTester tester) =>
          tester.state<ScrollableState>(
            find.descendant(
              of: find.byType(AppToolTray),
              matching: find.byType(Scrollable),
            ),
          );

      testWidgets('竖屏 iPad：两个动作都在托盘内部、同一行，工具可横向滚动', (tester) async {
        await pumpTwo(tester, const Size(820, 1180));
        final tray = tester.getRect(find.byType(AppToolTray));
        final collapse = tester.getRect(find.widgetWithText(AppButton, '收起'));
        final clear = tester.getRect(
          find.byWidgetPredicate(
            (w) => w is AppTrayButton && w.tooltip == '清空',
          ),
        );
        final read = tester.getRect(readButtonForLayout());
        final ask = tester.getRect(askButton());
        for (final rect in [clear, read, ask]) {
          expect(tray.contains(rect.center), isTrue);
          expect(rect.center.dy, closeTo(tray.center.dy, 0.5));
        }
        expect(read.left - clear.right, AppSpacing.s);
        expect(ask.left - read.right, AppSpacing.s);
        expect(collapse.right, lessThanOrEqualTo(tray.left));
        expect(trayScroll(tester).position.maxScrollExtent, greaterThan(0));
        expect(tester.takeException(), isNull);
      });

      testWidgets('工具滚动时，清空和两个动作固定、仍能点当新题问', (tester) async {
        await pumpTwo(tester, const Size(820, 1180));
        write();
        await tester.pump();
        final before = tester.getRect(askButton());
        final scroll = find.descendant(
          of: find.byType(AppToolTray),
          matching: find.byType(Scrollable),
        );
        await tester.drag(scroll, const Offset(-180, 0));
        await tester.pumpAndSettle();
        expect(tester.getRect(askButton()), before);
        expect(trayScroll(tester).position.pixels, greaterThan(0));
        await tester.tap(askButton());
        await tester.pumpAndSettle();
        expect(asks, hasLength(1));
        expect(changes, [false]);
      });

      testWidgets('600 宽：托盘与收起留间隙，识别紧邻清空且在托盘内', (tester) async {
        await pump(
          tester,
          open: true,
          canRead: true,
          windowSize: const Size(600, 900),
        );
        final tray = tester.getRect(find.byType(AppToolTray));
        final collapse = tester.getRect(find.widgetWithText(AppButton, '收起'));
        final read = tester.getRect(readButtonForLayout());
        expect(tray.left - collapse.right, AppSpacing.xs);
        expect(tray.contains(read.center), isTrue);
        expect(trayScroll(tester).position.maxScrollExtent, greaterThan(0));
      });

      testWidgets('只有一个动作也使用同一托盘', (tester) async {
        await pump(
          tester,
          open: true,
          canRead: true,
          windowSize: const Size(820, 1180),
        );
        final tray = tester.getRect(find.byType(AppToolTray));
        final read = tester.getRect(readButtonForLayout());
        expect(tray.contains(read.center), isTrue);
        expect(read.center.dy, closeTo(tray.center.dy, 0.5));
      });

      testWidgets('320 宽：图标在托盘内，整条滚动后动作仍能点', (tester) async {
        await pumpTwo(tester, const Size(320, 700));
        write();
        await tester.pump();
        expect(
          tester.widget<AppToolTray>(find.byType(AppToolTray)).pinActions,
          isFalse,
        );
        for (final label in ['识别', '当新题问']) {
          expect(
            find.descendant(
              of: find.byType(AppToolTray),
              matching: iconOf(label),
            ),
            findsOneWidget,
          );
          expect(
            tester.getSize(iconOf(label)).height,
            greaterThanOrEqualTo(AppSizes.minTouchTarget),
          );
        }
        await tester.ensureVisible(iconOf('当新题问'));
        await tester.pumpAndSettle();
        await tester.tap(iconOf('当新题问'));
        await tester.pumpAndSettle();
        expect(asks, hasLength(1));
        expect(tester.takeException(), isNull);
      });

      testWidgets('600 宽、130% 字号：动作不溢出，不缩小触控区域', (tester) async {
        await pumpTwo(tester, const Size(600, 900), textScale: 1.3);
        for (final label in ['识别', '当新题问']) {
          final action = find.byWidgetPredicate(
            (w) => w is AppTrayButton && w.tooltip == label,
          );
          expect(
            find.descendant(of: find.byType(AppToolTray), matching: action),
            findsOneWidget,
          );
          expect(
            tester.getSize(action).height,
            greaterThanOrEqualTo(AppSizes.minTouchTarget),
          );
        }
        expect(tester.takeException(), isNull);
      });

      testWidgets('所在区域比窗口窄：按实际宽度降级为图标和整条滚动', (tester) async {
        await pump(
          tester,
          open: true,
          canRead: true,
          canAsk: true,
          windowSize: const Size(700, 1000),
          around: (layer) => Align(
            alignment: Alignment.topLeft,
            child: SizedBox(width: 340, height: 1000, child: layer),
          ),
        );
        expect(iconOf('识别'), findsOneWidget);
        expect(iconOf('当新题问'), findsOneWidget);
        expect(
          tester.widget<AppToolTray>(find.byType(AppToolTray)).pinActions,
          isFalse,
        );
        expect(trayScroll(tester).position.maxScrollExtent, greaterThan(0));
        expect(tester.takeException(), isNull);
      });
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
    this.onRead,
    this.onAsk,
  });

  final InkController controller;
  final bool initialOpen;
  final List<bool> changes;
  final EdgeInsets margin;
  final Widget child;
  final Widget Function(Widget layer)? around;
  final ValueChanged<InkReading>? onRead;
  final ValueChanged<List<InkStroke>>? onAsk;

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
      onRead: widget.onRead,
      onAsk: widget.onAsk,
      child: widget.child,
    );
    return widget.around?.call(layer) ?? layer;
  }
}

Finder readButtonForLayout() => padAction('识别');
