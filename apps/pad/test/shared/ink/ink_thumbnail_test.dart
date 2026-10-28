import 'dart:typed_data';

import 'package:aiclass_pad/design_system/design_system.dart';
import 'package:aiclass_pad/l10n/generated/app_localizations.dart';
import 'package:aiclass_pad/shared/ink/ink_canvas.dart';
import 'package:aiclass_pad/shared/ink/ink_models.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// 只读的笔迹缩略图（docs/product/features/mistakes.md「当时的草稿」）：
/// 只取有笔迹的那一块，等比缩小到放得下，不放大。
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
        // 换主题不做渐变：马上就是新颜色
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
          // 像真实页面里（竖排、靠左对齐）一样：给的是宽松的宽度上限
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

  /// 缩略图像素（RGBA）；设备像素比 1，所以像素 = 逻辑像素。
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

  /// 红色通道：纸是白的（255），笔迹是深色（很小）。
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
    // 笔迹 1000×200，四周各留 24 → 1048×248
    await pump(tester, [line(0, 0, 1000, 200)], width: 524);
    final size = thumbnailSize(tester);
    expect(size.width, closeTo(524, 0.01));
    expect(size.height, closeTo(124, 0.01), reason: '缩小一半，宽高比不变');
  });

  testWidgets('很高：缩小到不超过最大高度，宽高比不变', (tester) async {
    // 笔迹 100×1000，四周各留 24 → 148×1048；太窄的一块宽度撑到最小的 160
    await pump(tester, [line(0, 0, 100, 1000)]);
    final size = thumbnailSize(tester);
    expect(size.height, closeTo(280, 0.01));
    expect(size.width / size.height, closeTo(160 / 1048, 0.001));
  });

  testWidgets('笔迹画在对的地方：平移和缩放都对（原大小、缩小一半各查一次）', (tester) async {
    // 横线 x 100～300、y 100：外框 76～324 × 52～148（高度撑到最小的 96）
    final stroke = line(100, 100, 300, 100);

    await pump(tester, [stroke]);
    var image = await pixels(tester);
    expect(red(image, 124, 48), lessThan(80), reason: '线中间是墨色');
    expect(red(image, 124, 10), 255, reason: '线上方是纸');
    expect(red(image, 5, 48), 255, reason: '线左边（x<100 的地方）是纸');

    // 宽度只给一半（124）：整体缩小一半，线的中点落在 (62, 24)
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
