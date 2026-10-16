import 'package:aiclass_pad/design_system/design_system.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'design_harness.dart';

/// AI 的"正在做什么"一行：星光、扫光、逐字显示（03-design-system 3.3）。
void main() {
  /// 每个字此刻的不透明度（0～1）：从画出来的文字里读，不是从组件里读。
  /// 逐字显示的字用 `foreground` 画笔（带模糊）或透明色，显现完了就是原来的样式。
  List<double> alphas(WidgetTester tester, {Finder? within}) {
    final paragraph = within == null
        ? find.byType(RichText)
        : find.descendant(of: within, matching: find.byType(RichText));
    final rich = tester.widget<RichText>(paragraph.first);
    final out = <double>[];
    void walk(InlineSpan span) {
      if (span is TextSpan) {
        final text = span.text;
        if (text != null) {
          final style = span.style;
          final alpha = style?.foreground?.color.a ?? style?.color?.a ?? 1.0;
          for (final _ in text.characters) {
            out.add(alpha);
          }
        }
        span.children?.forEach(walk);
      }
    }

    walk(rich.text);
    return out;
  }

  /// 每个字此刻的模糊程度（高斯模糊的标准差，0 是清楚的）。
  List<double> blurs(WidgetTester tester) {
    final rich = tester.widget<RichText>(find.byType(RichText).first);
    final out = <double>[];
    void walk(InlineSpan span) {
      if (span is TextSpan) {
        final text = span.text;
        if (text != null) {
          final filter = span.style?.foreground?.maskFilter;
          // MaskFilter 没有读取模糊程度的接口：有模糊就记 1，没有记 0
          for (final _ in text.characters) {
            out.add(filter == null ? 0 : 1);
          }
        }
        span.children?.forEach(walk);
      }
    }

    walk(rich.text);
    return out;
  }

  String plain(WidgetTester tester) =>
      tester.widget<RichText>(find.byType(RichText).first).text.toPlainText();

  Widget reveal(
    String text, {
    bool animateInitial = true,
    TextStyle style = const TextStyle(fontSize: 20, color: Color(0xFF112233)),
  }) => Directionality(
    textDirection: TextDirection.ltr,
    child: GraphemeRevealText.text(
      text,
      style: style,
      animateInitial: animateInitial,
    ),
  );

  group('GraphemeRevealText：新出现的字逐个显现', () {
    testWidgets('一开始每个字都是透明的；每个字比前一个晚 30 ms；90 ms 后显现完', (tester) async {
      await tester.pumpWidget(reveal('你好世界'));
      expect(plain(tester), '你好世界', reason: '字一个不少：排版从一开始就是定的');
      expect(alphas(tester), everyElement(0.0));

      // 第一个字显现了一半，后面的还没开始（第二个字晚 30 ms）
      await tester.pump(const Duration(milliseconds: 1));
      await tester.pump(const Duration(milliseconds: 44));
      final mid = alphas(tester);
      expect(mid[0], inExclusiveRange(0.0, 1.0));
      expect(mid[1], inExclusiveRange(0.0, mid[0]));
      expect(mid[3], 0.0);
      // 正在显现的字带着模糊
      expect(blurs(tester).first, 1);

      // 最后一个字（晚 90 ms）显现完 = 90 + 90 = 180 ms
      await tester.pump(const Duration(milliseconds: 150));
      expect(alphas(tester), everyElement(1.0));
      expect(blurs(tester), everyElement(0));
      expect(tester.binding.transientCallbackCount, 0, reason: '显现完了不再排帧');
    });

    testWidgets('显现用的是 AppMotion 里的时长和曲线', (tester) async {
      expect(AppMotion.reveal, const Duration(milliseconds: 90));
      expect(AppMotion.revealStagger, const Duration(milliseconds: 30));
      expect(AppMotion.revealSpan, const Duration(milliseconds: 1200));
      await tester.pumpWidget(reveal('一'));
      await tester.pump(const Duration(milliseconds: 1));
      await tester.pump(const Duration(milliseconds: 45));
      // 走到一半时间时，曲线值就是 revealCurve 在 0.5 处的值
      expect(
        alphas(tester).single,
        closeTo(AppMotion.revealCurve.transform(46 / 90), 0.02),
      );
    });

    testWidgets('流式追加：前面的字不动，只有新来的字播', (tester) async {
      late StateSetter update;
      var text = '你好';
      await tester.pumpWidget(
        StatefulBuilder(
          builder: (context, setState) {
            update = setState;
            return reveal(text);
          },
        ),
      );
      await tester.pump(const Duration(milliseconds: 1));
      await tester.pump(const Duration(seconds: 1));
      expect(alphas(tester), everyElement(1.0));

      update(() => text = '你好，世界');
      await tester.pump();
      expect(plain(tester), '你好，世界');
      final fresh = alphas(tester);
      expect(fresh.take(2), everyElement(1.0), reason: '已经显现的不重播');
      expect(fresh.skip(2), everyElement(0.0));

      await tester.pump(const Duration(milliseconds: 40));
      expect(alphas(tester).take(2), everyElement(1.0));
      await tester.pump(const Duration(seconds: 1));
      expect(alphas(tester), everyElement(1.0));
    });

    testWidgets('整句换掉：新的一句整句重播；开头一样的部分不重播', (tester) async {
      late StateSetter update;
      var text = '核对你的回答';
      await tester.pumpWidget(
        StatefulBuilder(
          builder: (context, setState) {
            update = setState;
            return reveal(text, animateInitial: false);
          },
        ),
      );
      expect(
        alphas(tester),
        everyElement(1.0),
        reason: 'animateInitial 为 false：第一次直接显示',
      );
      expect(tester.binding.transientCallbackCount, 0);

      update(() => text = '核对题目');
      await tester.pump();
      var now = alphas(tester);
      expect(now.take(2), everyElement(1.0), reason: '"核对"两个字前后一样');
      expect(now.skip(2), everyElement(0.0));

      update(() => text = '验算数学关系');
      await tester.pump();
      now = alphas(tester);
      expect(now, everyElement(0.0), reason: '整句换了：从头播');
      await tester.pump(const Duration(seconds: 1));
      expect(alphas(tester), everyElement(1.0));
    });

    testWidgets('一批字太多：间隔压紧，最长 1.2 秒显现完', (tester) async {
      // 200 个字按 30 ms 一个要 6 秒；压紧以后 1.2 秒内（含最后一个字的 90 ms）全部显现
      await tester.pumpWidget(reveal(List.filled(200, '字').join()));
      await tester.pump();
      expect(alphas(tester).length, 200);
      await tester.pump(const Duration(milliseconds: 600));
      // 中途确实是一个一个出来的：前面一半左右显现完了，最后一个还没开始
      final half = alphas(tester);
      expect(half.where((a) => a == 1.0).length, inInclusiveRange(60, 140));
      expect(half.last, 0.0);
      await tester.pump(const Duration(milliseconds: 600));
      expect(alphas(tester), everyElement(1.0));
    });

    testWidgets('一批字陆续到：间隔跟着更新，总等待不超过 1.2 秒', (tester) async {
      late StateSetter update;
      var text = '一';
      await tester.pumpWidget(
        StatefulBuilder(
          builder: (context, setState) {
            update = setState;
            return reveal(text);
          },
        ),
      );
      // 每 100 ms 又来 20 个字，持续 5 次
      for (var i = 0; i < 5; i++) {
        text += List.filled(20, '字').join();
        update(() {});
        await tester.pump(const Duration(milliseconds: 100));
      }
      // 最后一批到达以后最多 1.2 秒就全部显现
      await tester.pump(const Duration(milliseconds: 1200));
      expect(alphas(tester), everyElement(1.0));
    });

    testWidgets('开着"减少动态效果"：直接显示，不排帧', (tester) async {
      disableAnimationsFor(tester);
      await tester.pumpWidget(
        designApp(
          GraphemeRevealText.text(
            '你好世界',
            style: const TextStyle(color: Color(0xFF112233)),
          ),
        ),
      );
      expect(
        alphas(tester, within: find.byType(GraphemeRevealText)),
        everyElement(1.0),
      );
      expect(tester.binding.transientCallbackCount, 0);
    });

    testWidgets('公式（WidgetSpan）整体淡入，文字逐字', (tester) async {
      late StateSetter update;
      var withFormula = false;
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: StatefulBuilder(
            builder: (context, setState) {
              update = setState;
              return GraphemeRevealText(
                TextSpan(
                  style: const TextStyle(
                    fontSize: 20,
                    color: Color(0xFF000000),
                  ),
                  children: [
                    const TextSpan(text: '解：'),
                    if (withFormula)
                      const WidgetSpan(
                        child: SizedBox(
                          key: Key('formula'),
                          width: 30,
                          height: 20,
                        ),
                      ),
                  ],
                ),
                animateInitial: false,
              );
            },
          ),
        ),
      );
      update(() => withFormula = true);
      await tester.pump();
      final opacity = find.ancestor(
        of: find.byKey(const Key('formula')),
        matching: find.byType(Opacity),
      );
      expect(opacity, findsOneWidget);
      expect(tester.widget<Opacity>(opacity).opacity, 0.0);
      await tester.pump(const Duration(milliseconds: 1));
      await tester.pump(const Duration(milliseconds: 200));
      // 显现完以后和原来一样，不再套 Opacity
      expect(
        find.ancestor(
          of: find.byKey(const Key('formula')),
          matching: find.byType(Opacity),
        ),
        findsNothing,
      );
    });

    testWidgets('MathText(reveal: true)：含公式的文字也逐字显现', (tester) async {
      await tester.pumpWidget(
        designApp(
          const MathText(
            '设 \$x=2\$，求值',
            reveal: true,
            style: TextStyle(fontSize: 20),
          ),
        ),
      );
      expect(find.byType(GraphemeRevealText), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 1));
      await tester.pump(const Duration(seconds: 1));
      expect(tester.binding.transientCallbackCount, 0);
      expect(find.byType(GraphemeRevealText), findsOneWidget);
    });

    testWidgets('不用 reveal 的 MathText 还是普通文字（不套逐字显示）', (tester) async {
      await tester.pumpWidget(designApp(const MathText('你好')));
      expect(find.byType(GraphemeRevealText), findsNothing);
    });
  });

  group('Shimmer：一道光扫过文字', () {
    Widget shimmer({bool active = true}) => designApp(
      Shimmer(
        active: active,
        child: const Text(
          '准备当前题的讲解',
          style: TextStyle(color: Color(0xFFFFFFFF)),
        ),
      ),
    );

    testWidgets('进行中一直在排帧；不进行、减少动态效果时不排帧', (tester) async {
      await tester.pumpWidget(shimmer());
      await tester.pump(const Duration(milliseconds: 300));
      expect(tester.binding.transientCallbackCount, greaterThan(0));
      expect(find.byType(ShaderMask), findsOneWidget);

      await tester.pumpWidget(shimmer(active: false));
      await tester.pump(const Duration(milliseconds: 300));
      expect(tester.binding.transientCallbackCount, 0);
      expect(find.byType(ShaderMask), findsOneWidget, reason: '不扫的时候颜色也是底色');
    });

    testWidgets('开着"减少动态效果"：只有底色，不扫', (tester) async {
      disableAnimationsFor(tester);
      await tester.pumpWidget(shimmer());
      await tester.pump(const Duration(milliseconds: 300));
      expect(tester.binding.transientCallbackCount, 0);
    });

    testWidgets('文字的颜色由底色和这道光决定，不是文字自己的颜色', (tester) async {
      await tester.pumpWidget(
        designApp(
          const RepaintBoundary(
            key: Key('frame'),
            child: Shimmer(
              active: false,
              baseColor: Color(0xFFFF0000),
              child: Text(
                '■■■■',
                style: TextStyle(fontSize: 40, color: Color(0xFF00FF00)),
              ),
            ),
          ),
        ),
      );
      final boundary = tester.renderObject<RenderRepaintBoundary>(
        find.byKey(const Key('frame')),
      );
      final data = await tester.runAsync(() async {
        final image = await boundary.toImage();
        final bytes = await image.toByteData();
        image.dispose();
        return (bytes!, boundary.size);
      });
      final (bytes, size) = data!;
      // 找一个不透明的像素：是红色（底色），不是绿色（文字自己的色）
      var red = 0, green = 0;
      for (var i = 0; i < bytes.lengthInBytes; i += 4) {
        if (bytes.getUint8(i + 3) < 200) continue;
        if (bytes.getUint8(i) > 200 && bytes.getUint8(i + 1) < 60) red++;
        if (bytes.getUint8(i + 1) > 200 && bytes.getUint8(i) < 60) green++;
      }
      expect(size.width, greaterThan(0));
      expect(red, greaterThan(50));
      expect(green, 0);
    });
  });

  group('AiSparkle：AI 的星光', () {
    testWidgets('播放时一直在排帧，暂停 / 减少动态效果时不排帧', (tester) async {
      await tester.pumpWidget(
        designApp(const Center(child: AiSparkle(size: 40))),
      );
      await tester.pump(const Duration(milliseconds: 300));
      expect(tester.binding.transientCallbackCount, greaterThan(0));
      expect(tester.getSize(find.byType(AiSparkle)), const Size(40, 40));

      await tester.pumpWidget(
        designApp(const Center(child: AiSparkle(size: 40, playing: false))),
      );
      await tester.pump(const Duration(milliseconds: 300));
      expect(tester.binding.transientCallbackCount, 0);

      disableAnimationsFor(tester);
      await tester.pumpWidget(
        designApp(const Center(child: AiSparkle(size: 40))),
      );
      await tester.pump(const Duration(milliseconds: 300));
      expect(tester.binding.transientCallbackCount, 0);
    });

    testWidgets('画出来的是一簇星：中间有主星的颜色，四个角是透明的', (tester) async {
      disableAnimationsFor(tester);
      await tester.pumpWidget(
        designApp(
          const Center(
            child: RepaintBoundary(
              key: Key('frame'),
              child: AiSparkle(size: 100),
            ),
          ),
        ),
      );
      final boundary = tester.renderObject<RenderRepaintBoundary>(
        find.byKey(const Key('frame')),
      );
      final bytes = await tester.runAsync(() async {
        final image = await boundary.toImage();
        final data = await image.toByteData();
        image.dispose();
        return data!;
      });
      int alphaAt(int x, int y) => bytes!.getUint8((y * 100 + x) * 4 + 3);
      expect(alphaAt(38, 60), 255, reason: '主星中心');
      expect(alphaAt(78, 22), greaterThan(150), reason: '右上的小星');
      expect(alphaAt(2, 2), 0);
      expect(alphaAt(97, 97), 0);
      expect(alphaAt(2, 97), 0);
    });

    testWidgets('给了 semanticsLabel 才有读屏文字', (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        designApp(const AiSparkle(semanticsLabel: 'AI 正在思考')),
      );
      expect(find.bySemanticsLabel('AI 正在思考'), findsOneWidget);
      await tester.pumpWidget(designApp(const AiSparkle()));
      expect(find.bySemanticsLabel('AI 正在思考'), findsNothing);
      handle.dispose();
    });
  });

  group('AiStatusLine', () {
    testWidgets('进行中是星光；做完是对勾，不再扫光', (tester) async {
      await tester.pumpWidget(designApp(const AiStatusLine(label: '独立核对题目')));
      expect(find.byType(AiSparkle), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 1));
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(RichText), findsWidgets);

      await tester.pumpWidget(
        designApp(const AiStatusLine(label: '讲解已准备好', running: false)),
      );
      expect(find.byType(AiSparkle), findsNothing);
      expect(find.byIcon(AppIcons.check), findsOneWidget);
    });

    testWidgets('换了下一句，新的一句逐字显示', (tester) async {
      late StateSetter update;
      var label = '准备当前题的讲解';
      await tester.pumpWidget(
        designApp(
          StatefulBuilder(
            builder: (context, setState) {
              update = setState;
              return AiStatusLine(label: label);
            },
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 1));
      await tester.pump(const Duration(seconds: 1));
      update(() => label = '验算数学关系');
      await tester.pump();
      final line = find.byType(AiStatusLine);
      expect(alphas(tester, within: line), everyElement(0.0));
      await tester.pump(const Duration(seconds: 1));
      expect(alphas(tester, within: line), everyElement(1.0));
    });
  });

  testWidgets('新增的动效时长和曲线都在 AppMotion 里', (tester) async {
    expect(AppMotion.shimmer, const Duration(milliseconds: 1900));
    expect(AppMotion.revealCurve, isA<Cubic>());
    const curve = AppMotion.revealCurve as Cubic;
    expect([curve.a, curve.b, curve.c, curve.d], [0.215, 0.61, 0.355, 1]);
  });
}
