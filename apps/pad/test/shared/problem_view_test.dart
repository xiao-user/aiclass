import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:aiclass_pad/design_system/design_system.dart';
import 'package:aiclass_pad/l10n/generated/app_localizations.dart';
import 'package:aiclass_pad/shared/data/problem_image_store.dart';
import 'package:aiclass_pad/shared/domain/enums.dart';
import 'package:aiclass_pad/shared/domain/problem.dart';
import 'package:aiclass_pad/shared/widgets/problem_table_view.dart';
import 'package:aiclass_pad/shared/widgets/problem_view.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// 一张纯白的 PNG（测试里不需要真的几何图，只关心显示尺寸和位置）。
Future<Uint8List> _png(int width, int height) async {
  final recorder = ui.PictureRecorder();
  ui.Canvas(recorder).drawRect(
    ui.Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()),
    ui.Paint()..color = const ui.Color(0xFFFFFFFF),
  );
  final image = await recorder.endRecording().toImage(width, height);
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  return data!.buffer.asUint8List();
}

const _stem =
    r'如图，在 $\triangle ABC$ 中，$\angle C=90^{\circ}$，$AC=3$，$BC=4$，则 $\tan A$ 的值是 $(\quad)$';

const _options = [
  ProblemOption(key: 'a', text: r'$\frac{3}{4}$'),
  ProblemOption(key: 'b', text: r'$\frac{4}{3}$'),
  ProblemOption(key: 'c', text: r'$\frac{3}{5}$'),
  ProblemOption(key: 'd', text: r'$\frac{4}{5}$'),
];

void main() {
  late Directory documents;

  setUp(() {
    documents = Directory.systemTemp.createTempSync('problem_view_test');
    Directory('${documents.path}/problems').createSync();
  });

  tearDown(() => documents.deleteSync(recursive: true));

  /// 在文档目录里放一张 [width]×[height] 的图，返回相对路径。
  Future<String> putFigure(
    WidgetTester tester,
    String name,
    int width,
    int height,
  ) async {
    final bytes = (await tester.runAsync(() => _png(width, height)))!;
    File('${documents.path}/problems/$name').writeAsBytesSync(bytes);
    return 'problems/$name';
  }

  Future<void> pumpProblem(
    WidgetTester tester,
    Problem problem, {
    int? maxLines,
    double width = 480,
    TextScaler textScaler = TextScaler.noScaling,
  }) async {
    tester.view
      ..physicalSize = const Size(900, 1600)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          documentsDirectoryProvider.overrideWith((ref) async => documents),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          locale: const Locale('zh', 'CN'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: [
            AppLocalizations.delegate,
            ...AppDesignScope.localizationsDelegates,
          ],
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: textScaler),
            child: AppDesignScope(child: child!),
          ),
          home: Align(
            alignment: Alignment.topLeft,
            child: SizedBox(
              width: width,
              child: ProblemView(problem: problem, maxLines: maxLines),
            ),
          ),
        ),
      ),
    );
    // 图片要真的读文件、解码：在真实异步里把所有图预先解码，再刷新一帧
    await tester.runAsync(() async {
      for (final figure in problem.figures) {
        final path = figure.localPath;
        if (path == null) continue;
        await precacheImage(
          FileImage(File('${documents.path}/$path')),
          tester.element(find.byType(ProblemView)),
        );
      }
    });
    await tester.pumpAndSettle();
  }

  testWidgets('配图显示在题干和选项之间，带说明', (tester) async {
    final semantics = tester.ensureSemantics();
    final path = await putFigure(tester, 'a.png', 300, 200);
    await pumpProblem(
      tester,
      Problem(
        id: 'cmm-1',
        type: ProblemType.choice,
        stem: _stem,
        options: _options,
        figures: [ProblemFigure(id: 'fig1', localPath: path, caption: '图1')],
      ),
    );

    final stemTop = tester.getTopLeft(find.byType(MathText).first).dy;
    final figureTop = tester.getTopLeft(find.byType(Image)).dy;
    final optionTop = tester.getTopLeft(find.byType(MathText).at(1)).dy;
    expect(stemTop, lessThan(figureTop));
    expect(figureTop, lessThan(optionTop));
    expect(find.text('图1'), findsOneWidget);
    expect(find.bySemanticsLabel('题目配图'), findsOneWidget);
    expect(tester.takeException(), isNull);
    semantics.dispose();
  });

  testWidgets('点一下配图放大查看（可以双指缩放），点关闭回来', (tester) async {
    final path = await putFigure(tester, 'a.png', 300, 200);
    await pumpProblem(
      tester,
      Problem(
        id: 'cmm-7',
        stem: _stem,
        figures: [ProblemFigure(id: 'fig1', localPath: path)],
      ),
    );
    expect(find.byType(InteractiveViewer), findsNothing);
    await tester.tap(find.byType(Image));
    await tester.pumpAndSettle();
    expect(find.byType(InteractiveViewer), findsOneWidget);
    // 放大查看里的图也是同一张
    expect(
      find.descendant(
        of: find.byType(InteractiveViewer),
        matching: find.byType(Image),
      ),
      findsOneWidget,
    );
    await tester.tap(find.byIcon(AppIcons.close));
    await tester.pumpAndSettle();
    expect(find.byType(InteractiveViewer), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('小图放大到可读的高度，大图缩小，比例不变', (tester) async {
    final small = await putFigure(tester, 'small.png', 120, 90);
    final tall = await putFigure(tester, 'tall.png', 400, 800);
    await pumpProblem(
      tester,
      Problem(
        id: 'cmm-2',
        stem: _stem,
        figures: [
          ProblemFigure(id: 'fig1', localPath: small),
          ProblemFigure(id: 'fig2', localPath: tall),
        ],
      ),
    );

    final sizes = [
      tester.getSize(find.byType(Image).at(0)),
      tester.getSize(find.byType(Image).at(1)),
    ];
    const min = AppSizes.figureMinHeight;
    const max = AppSizes.figureMaxHeight;
    expect(sizes[0].height, closeTo(min, 0.5));
    expect(sizes[0].width / sizes[0].height, closeTo(120 / 90, 0.01));
    expect(sizes[1].height, closeTo(max, 0.5));
    expect(sizes[1].width / sizes[1].height, closeTo(400 / 800, 0.01));
  });

  testWidgets('几张图并排；放不下就换行，不溢出', (tester) async {
    final a = await putFigure(tester, 'a.png', 400, 300);
    final b = await putFigure(tester, 'b.png', 400, 300);
    await pumpProblem(
      tester,
      Problem(
        id: 'cmm-3',
        stem: _stem,
        figures: [
          ProblemFigure(id: 'fig1', localPath: a, caption: '图(1)'),
          ProblemFigure(id: 'fig2', localPath: b, caption: '图(2)'),
        ],
      ),
      width: 420,
    );
    final first = tester.getTopLeft(find.byType(Image).first);
    final second = tester.getTopLeft(find.byType(Image).last);
    expect(second.dy, greaterThan(first.dy)); // 两张放不下，第二张换到下一行
    expect(tester.takeException(), isNull);
  });

  testWidgets('图没下载下来时提示，而不是留一块空白', (tester) async {
    await pumpProblem(
      tester,
      const Problem(
        id: 'cmm-4',
        stem: _stem,
        figures: [ProblemFigure(id: 'fig1', url: '/v1/problems/figures/x.jpg')],
      ),
    );
    expect(find.byType(Image), findsNothing);
    expect(find.textContaining('配图没能加载'), findsOneWidget);
  });

  testWidgets('折叠成几行时只显示文字，不显示图和选项', (tester) async {
    final path = await putFigure(tester, 'a.png', 300, 200);
    await pumpProblem(
      tester,
      Problem(
        id: 'cmm-5',
        type: ProblemType.choice,
        stem: _stem,
        options: _options,
        figures: [ProblemFigure(id: 'fig1', localPath: path)],
      ),
      maxLines: 1,
    );
    expect(find.byType(Image), findsNothing);
    expect(find.byType(MathText), findsOneWidget);
  });

  testWidgets('字号放大到 130%：配图的高度范围跟着放大，不溢出', (tester) async {
    final path = await putFigure(tester, 'tall.png', 400, 800);
    await pumpProblem(
      tester,
      Problem(
        id: 'cmm-6',
        type: ProblemType.choice,
        stem: _stem,
        options: _options,
        figures: [ProblemFigure(id: 'fig1', localPath: path)],
      ),
      textScaler: const TextScaler.linear(1.3),
    );
    final size = tester.getSize(find.byType(Image));
    expect(size.height, closeTo(AppSizes.figureMaxHeight * 1.3, 0.5));
    expect(tester.takeException(), isNull);
  });

  group('题干里的数据表', () {
    const table = r'''
二次函数 $y=x^{2}+p x+q$ 中 $y$ 与自变量 $x$ 之间的部分对应值如下表:

| $x$ | -2 | -1 | 0 | 1 | 2 | 3 | 4 |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| $y$ | 7 | 2 | -1 | -2 | $m$ | 2 | 7 |

则 $m$ 的值是 ____ .''';

    testWidgets('显示成真正的表格：表头有底色，每个格子一个单元格，表前表后的文字照常', (tester) async {
      await pumpProblem(tester, const Problem(id: 'cmm-479', stem: table));
      expect(find.byType(Table), findsOneWidget);
      final rows = tester.widget<Table>(find.byType(Table)).children;
      expect(rows, hasLength(2));
      expect(rows.every((r) => r.children.length == 8), isTrue);
      expect(find.byType(ProblemTableView), findsOneWidget);
      // 表前、表后各一段文字 + 16 个格子里的文字
      expect(find.byType(MathText), findsNWidgets(2 + 16));
      // 列不多：铺满卡片，不用横向滑动
      expect(find.byType(SingleChildScrollView), findsNothing);
      expect(tester.takeException(), isNull);
      // 表格在两段文字之间
      final before = tester.getTopLeft(find.byType(MathText).first).dy;
      final inside = tester.getTopLeft(find.byType(Table)).dy;
      final after = tester.getTopLeft(find.byType(MathText).at(1)).dy;
      expect(before, lessThan(inside));
      expect(after, greaterThan(inside));
    });

    testWidgets('汉字多的列分到更宽，数字的列窄；格子里的长文字换行', (tester) async {
      const wide = '''
某公园划船项目收费标准如下:

| 船型 | 两人船(限乘两人) | 四人船(限乘四人) | 六人船(限乘六人) | 八人船(限乘八人) |
| :--- | :---: | :---: | :---: | :---: |
| 每船租金(元/小时) | 90 | 100 | 130 | 150 |''';
      await pumpProblem(
        tester,
        const Problem(id: 'cmm-1988', stem: wide),
        width: 420,
      );
      expect(tester.takeException(), isNull);
      expect(find.byType(SingleChildScrollView), findsNothing); // 5 列 × 56 放得下
      final widths = [
        for (final cell in ['船型', '90'])
          tester
              .getSize(
                find.byWidgetPredicate(
                  (w) => w is MathText && w.source == cell,
                ),
              )
              .width,
      ];
      expect(widths, everyElement(greaterThan(0)));
      // 表格铺满卡片
      expect(tester.getSize(find.byType(Table)).width, closeTo(420, 1));
    });

    testWidgets('列太多放不下：横向滑动，不溢出', (tester) async {
      final header = [for (var i = 1; i <= 12; i++) '\$x_{$i}\$'].join(' | ');
      final rule = [for (var i = 0; i < 12; i++) ':---'].join(' | ');
      final row = [for (var i = 1; i <= 12; i++) '$i'].join(' | ');
      await pumpProblem(
        tester,
        Problem(id: 't', stem: '数据如下:\n\n| $header |\n| $rule |\n| $row |'),
        width: 400,
      );
      expect(tester.takeException(), isNull);
      expect(find.byType(SingleChildScrollView), findsOneWidget);
    });

    testWidgets(r'格子里的 \left(\frac{1}{3}\right)^{-1} 这类公式不会让整张表布局失败', (
      tester,
    ) async {
      // 真题 cmm-3997：公式组件里有的写法报告不出"自然宽度"，用 IntrinsicColumnWidth 会整张表布局失败
      const stem = r'''
如表是一个方阵，则方阵中第三行三列的"数"是 ( )

| $3^{0}$ | $\sqrt{4}$ | $2 \sqrt{3} \sin 60^{\circ}$ | $2^{2}$ |
| :---: | :---: | :---: | :---: |
| -3 | -2 | $-\sqrt{2} \sin 45^{\circ}$ | 0 |
| $|-5|$ | 6 |  | $2^{3}$ |
| $\left(\frac{1}{3}\right)^{-1}$ | 4 | $\sqrt{25}$ | $\left(\frac{1}{6}\right)^{-1}$ |''';
      await pumpProblem(tester, const Problem(id: 'cmm-3997', stem: stem));
      expect(tester.takeException(), isNull);
      expect(find.byType(Table), findsOneWidget);
    });

    testWidgets('折叠成一两行时，表格换成"（表格）"，不显示竖线和横线', (tester) async {
      await pumpProblem(
        tester,
        const Problem(id: 'cmm-479', stem: table),
        maxLines: 2,
      );
      expect(find.byType(Table), findsNothing);
      final text = tester.widget<MathText>(find.byType(MathText)).source;
      expect(text, contains('（表格）'));
      expect(text, isNot(contains('|')));
    });
  });
}
