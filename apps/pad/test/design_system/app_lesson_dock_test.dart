import 'package:aiclass_pad/design_system/design_system.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'design_harness.dart';

List<(String, Color?)> _runs(WidgetTester tester) {
  final rich = tester.widget<RichText>(
    find
        .descendant(
          of: find.byType(AppLessonCaption),
          matching: find.byType(RichText),
        )
        .first,
  );
  final out = <(String, Color?)>[];
  rich.text.visitChildren((span) {
    if (span is TextSpan && span.text != null) {
      out.add((span.text!, span.style?.color));
    }
    return true;
  });
  return out;
}

void main() {
  group('AppLessonCaption（字幕：讲到哪里变色）', () {
    testWidgets('讲到的正文色，没讲到的次要文字色；只改颜色不改排版', (tester) async {
      late ColorScheme colors;
      Future<void> at(int spoken) => pumpDesign(
        tester,
        Builder(
          builder: (context) {
            colors = context.colors;
            return AppLessonCaption(
              text: '另一方面，售价也是标价的八折。',
              spokenUpTo: spoken,
            );
          },
        ),
        width: 600,
      );
      await at(5);
      expect(_runs(tester), [
        ('另一方面，', colors.onSurface),
        ('售价也是标价的八折。', colors.onSurfaceVariant),
      ]);
      final size = tester.getSize(find.byType(AppLessonCaption));
      await at(9);
      expect(tester.getSize(find.byType(AppLessonCaption)), size);
      expect(_runs(tester).first, ('另一方面，售价也是', colors.onSurface));
    });

    testWidgets('加粗跨过切分点也不乱：两边各自保留加粗', (tester) async {
      await pumpDesign(
        tester,
        const AppLessonCaption(text: '先看**标价**是多少', spokenUpTo: 5),
        width: 600,
      );
      final runs = _runs(tester).map((r) => r.$1).toList();
      expect(runs, ['先看', '标', '价', '是多少']);
    });
  });

  group('AppLessonDock（字幕区）', () {
    testWidgets('至少留两行正文的高度；一句很长就长高，不截断', (tester) async {
      await pumpDesign(
        tester,
        const AppLessonDock(caption: Text('短'), controls: SizedBox(height: 48)),
        width: 600,
      );
      final short = tester.getSize(find.byType(AppLessonDock)).height;
      await pumpDesign(
        tester,
        AppLessonDock(
          caption: Text('很长的一句话' * 20),
          controls: const SizedBox(height: 48),
        ),
        width: 600,
      );
      final long = tester.getSize(find.byType(AppLessonDock)).height;
      expect(long, greaterThan(short));
      expect(tester.takeException(), isNull);
    });

    testWidgets('是纸面上的一个块：底色取下一层（纸面是块，字幕区是嵌入层）', (tester) async {
      late Color inset;
      await pumpDesign(
        tester,
        AppSurfaceScope(
          level: AppSurfaceLevel.block,
          child: Builder(
            builder: (context) {
              inset = context.appColors.inset;
              return const AppLessonDock(
                caption: Text('一句话'),
                controls: SizedBox(height: 48),
              );
            },
          ),
        ),
      );
      final box = tester.widget<DecoratedBox>(
        find
            .descendant(
              of: find.byType(AppLessonDock),
              matching: find.byType(DecoratedBox),
            )
            .first,
      );
      expect((box.decoration as ShapeDecoration).color, inset);
    });

    testWidgets('特大字号、窄窗：不溢出', (tester) async {
      await pumpDesign(
        tester,
        AppLessonDock(
          caption: const AppLessonCaption(
            text: r'两边同时除以 $0.8$，得到 $x=120$。',
            spokenUpTo: 4,
          ),
          controls: Wrap(
            spacing: AppSpacing.m,
            runSpacing: AppSpacing.s,
            children: [
              AppButton.text(label: '重听这一句', onPressed: () {}),
              AppIconButton(
                icon: AppIcons.play,
                tooltip: '播放',
                onPressed: () {},
              ),
              const AppChip(label: '标准语速', compact: true),
            ],
          ),
        ),
        width: 320,
        textScaler: const TextScaler.linear(1.3),
      );
      expect(tester.takeException(), isNull);
    });
  });

  group('BoardTapTarget（板书里能点的一行 / 一个组标题）', () {
    testWidgets('能点：触控高至少 48，读屏是按钮，点了回调', (tester) async {
      var taps = 0;
      await pumpDesign(
        tester,
        AppBoardLine(
          content: '0.8x=96',
          formula: true,
          quiet: true,
          onTap: () => taps++,
          tapHint: '从这里讲',
        ),
      );
      final handle = tester.ensureSemantics();
      expect(
        tester.getSize(find.byType(BoardTapTarget)).height,
        greaterThanOrEqualTo(AppSizes.minTouchTarget),
      );
      expect(
        tester.getSemantics(find.byType(BoardTapTarget)),
        matchesSemantics(
          label: '0.8x=96',
          isButton: true,
          hasTapAction: true,
          onTapHint: '从这里讲',
        ),
      );
      await tester.tap(find.byType(AppBoardLine));
      expect(taps, 1);
      handle.dispose();
    });

    testWidgets('不传 onTap：和原来一样只是读屏标签，不是按钮', (tester) async {
      await pumpDesign(tester, const AppBoardLine(content: '设标价为 x 元'));
      final handle = tester.ensureSemantics();
      final node = tester.getSemantics(find.byType(BoardTapTarget));
      expect(node.label, '设标价为 x 元');
      expect(node.getSemanticsData().flagsCollection.isButton, isFalse);
      handle.dispose();
    });

    testWidgets('组标题能点；正在讲的这一组标题用品牌色', (tester) async {
      var taps = 0;
      late Color brand;
      await pumpDesign(
        tester,
        Builder(
          builder: (context) {
            brand = context.tone(AppTone.brand).accent;
            return AppBoardCard(
              tone: AppTone.neutral,
              plain: true,
              active: true,
              title: '第 1 步：算售价',
              onTitleTap: () => taps++,
              tapHint: '从这里讲',
              children: const [AppBoardLine(content: '一行')],
            );
          },
        ),
      );
      await tester.tap(find.text('第 1 步：算售价'));
      expect(taps, 1);
      final title = tester.widget<Text>(find.text('第 1 步：算售价'));
      expect(title.style?.color, brand);
    });
  });

  group('AppLessonSheet（深浅色）', () {
    for (final brightness in Brightness.values) {
      testWidgets('${brightness.name}：浅色放桌面背景图，深色不放；纸面是块这一层', (tester) async {
        late Color block;
        await tester.pumpWidget(
          designApp(
            Builder(
              builder: (context) {
                block = context.appColors.block;
                return const AppLessonSheet(
                  toolbar: SizedBox(height: 48),
                  child: SizedBox.expand(),
                );
              },
            ),
            brightness: brightness,
          ),
        );
        expect(
          find.byType(Image),
          brightness == Brightness.light ? findsOneWidget : findsNothing,
        );
        final paper = tester
            .widgetList<ColoredBox>(find.byType(ColoredBox))
            .map((b) => b.color);
        expect(paper, contains(block));
      });
    }
  });
}
