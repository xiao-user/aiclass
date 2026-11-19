import 'dart:typed_data';

import 'package:aiclass_pad/design_system/design_system.dart';
import 'package:aiclass_pad/l10n/generated/app_localizations.dart';
import 'package:aiclass_pad/shared/ink/ink_canvas.dart';
import 'package:aiclass_pad/shared/ink/ink_models.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  const boundary = Key('boundary');

  InkStroke line(double x1, double y1, double x2, double y2, {double w = 12}) =>
      InkStroke(
        id: '$x1,$y1,$x2,$y2',
        points: [InkPoint(x1, y1, 0.5), InkPoint(x2, y2, 0.5)],
        color: InkColor.primary,
        width: w,
      );

  Future<void> pump(
    WidgetTester tester,
    List<InkStroke> strokes, {
    double width = 600,
    double maxHeight = 280,
    bool dark = false,
  }) async {
    tester.view
      ..physicalSize = const Size(1000, 800)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: dark ? AppTheme.dark() : AppTheme.light(),
        themeAnimationDuration: Duration.zero,
        locale: const Locale('zh', 'CN'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: [
          AppLocalizations.delegate,
          ...AppDesignScope.localizationsDelegates,
        ],
        builder: (context, c) => AppDesignScope(child: c!),
        home: Align(
          alignment: Alignment.topLeft,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: width),
            child: RepaintBoundary(
              key: boundary,
              child: InkThumbnail(strokes: strokes, maxHeight: maxHeight),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  Size thumbnailSize(WidgetTester tester) =>
      tester.getSize(find.byType(InkThumbnail));

  Future<({int width, int height, ByteData rgba})> pixels(
    WidgetTester tester,
  ) async {
    final result = await tester.runAsync(() async {
      final render = tester.renderObject<RenderRepaintBoundary>(
        find.byKey(boundary),
      );
      final image = await render.toImage();
      final rgba = (await image.toByteData())!;
      final out = (width: image.width, height: image.height, rgba: rgba);
      image.dispose();
      return out;
    });
    return result!;
  }

  int red(({int width, int height, ByteData rgba}) image, int x, int y) =>
      image.rgba.getUint8((y * image.width + x) * 4);

  testWidgets('没有笔迹：什么都不画', (tester) async {
    await pump(tester, const []);
    expect(thumbnailSize(tester), Size.zero);
    expect(
      find.descendant(
        of: find.byType(InkThumbnail),
        matching: find.byType(CustomPaint),
      ),
      findsNothing,
    );
  });

  testWidgets('只写了一小行：按原来的大小，不放大（至少 160×96）', (tester) async {
    await pump(tester, [line(100, 100, 160, 100)]);
    expect(thumbnailSize(tester), const Size(160, 96));
  });

  testWidgets('比可用宽度宽：等比缩小到正好占满宽度', (tester) async {
    await pump(tester, [line(0, 0, 1000, 200)], width: 524);
    final size = thumbnailSize(tester);
    expect(size.width, closeTo(524, 0.01));
    expect(size.height, closeTo(124, 0.01), reason: '缩小一半，宽高比不变');
  });

  testWidgets('很高：缩小到不超过最大高度，宽高比不变', (tester) async {
    await pump(tester, [line(0, 0, 100, 1000)]);
    final size = thumbnailSize(tester);
    expect(size.height, closeTo(280, 0.01));
    expect(size.width / size.height, closeTo(160 / 1048, 0.001));
  });

  testWidgets('笔迹画在对的地方：平移和缩放都对（原大小、缩小一半各查一次）', (tester) async {
    final stroke = line(100, 100, 300, 100);

    await pump(tester, [stroke]);
    var image = await pixels(tester);
    expect(red(image, 124, 48), lessThan(80), reason: '线中间是墨色');
    expect(red(image, 124, 10), 255, reason: '线上方是纸');
    expect(red(image, 5, 48), 255, reason: '线左边（x<100 的地方）是纸');

    await pump(tester, [stroke], width: 124);
    image = await pixels(tester);
    expect(image.width, 124);
    expect(red(image, 62, 24), lessThan(120), reason: '缩小以后线中间还是墨色');
    expect(red(image, 62, 5), 255);
  });

  testWidgets('颜色跟当前主题走：浅色主题白纸深墨，深色主题深纸浅墨', (tester) async {
    await pump(tester, [line(100, 100, 300, 100)]);
    var image = await pixels(tester);
    expect(red(image, 30, 12), 255);
    expect(red(image, 124, 48), lessThan(80));

    await pump(tester, [line(100, 100, 300, 100)], dark: true);
    image = await pixels(tester);
    expect(red(image, 30, 12), lessThan(60), reason: '深色主题的纸是深的');
    expect(red(image, 124, 48), greaterThan(200), reason: '墨是浅的');
  });
}
