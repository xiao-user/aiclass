import 'package:aiclass_pad/design_system/design_system.dart';
import 'package:aiclass_pad/features/tutor/domain/tutor_block.dart';
import 'package:aiclass_pad/features/tutor/domain/tutor_protocol.dart';
import 'package:aiclass_pad/features/tutor/domain/tutor_session.dart';
import 'package:aiclass_pad/features/tutor/presentation/widgets/block_views.dart';
import 'package:aiclass_pad/features/tutor/presentation/widgets/dialogue_view.dart';
import 'package:aiclass_pad/features/tutor/presentation/widgets/tutor_thinking_trace.dart';
import 'package:aiclass_pad/l10n/generated/app_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../design_system/design_harness.dart' show disableAnimationsFor;

/// 讲题页里的 AI 动效（docs/product/features/tutor.md「2026-10-16 讲解前的全屏 AI 过程页、思考行动画与逐字显示」）：
/// 思考行是一行星光 + 扫光文字、换一句逐字显示，AI 回复的文字逐字显现。
void main() {
  const solving = TutorActivity(
    id: 'a1',
    skill: 'tutor.solve',
    operation: 'run',
    state: 'running',
  );
  const checking = TutorActivity(
    id: 'a2',
    skill: 'tutor.solve',
    operation: 'tool',
    state: 'running',
  );
  const planned = TutorActivity(
    id: 'a0',
    skill: 'tutor.plan',
    operation: 'prepare',
    state: 'completed',
  );

  Future<void> pump(
    WidgetTester tester,
    Widget child, {
    Size size = const Size(800, 900),
  }) {
    tester.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    return tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: AppTheme.light(),
          locale: const Locale('zh', 'CN'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: [
            AppLocalizations.delegate,
            ...AppDesignScope.localizationsDelegates,
          ],
          builder: (context, c) => AppDesignScope(child: c!),
          home: Scaffold(body: child),
        ),
      ),
    );
  }

  /// 每个字此刻的不透明度（从画出来的文字里读，逐字显示的字用 foreground 画笔或透明色）。
  List<double> alphas(WidgetTester tester, Finder within) {
    final rich = tester.widget<RichText>(
      find.descendant(of: within, matching: find.byType(RichText)).first,
    );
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

  String plain(WidgetTester tester, Finder within) => tester
      .widget<RichText>(
        find.descendant(of: within, matching: find.byType(RichText)).first,
      )
      .text
      .toPlainText();

  Widget trace({
    List<TutorActivity> activities = const [solving],
    bool responding = true,
    bool interrupted = false,
  }) => TutorThinkingTrace(
    activities: activities,
    responding: responding,
    interrupted: interrupted,
  );

  group('思考行：只有一行', () {
    testWidgets('进行中：左边星光，右边当前这一步；没有展开按钮，没有转圈', (tester) async {
      await pump(tester, trace(activities: const [planned, solving]));
      await tester.pump(const Duration(seconds: 2));
      final line = tester.widget<AiStatusLine>(find.byType(AiStatusLine));
      expect(line.label, '独立核对题目');
      expect(line.running, isTrue);
      expect(find.byType(AiSparkle), findsOneWidget);
      expect(find.byType(AppSpinner), findsNothing);
      expect(find.byType(AppIconButton), findsNothing);
      expect(find.byIcon(AppIcons.arrowDown), findsNothing);
      expect(find.byIcon(AppIcons.arrowUp), findsNothing);
      // 已经做完的步骤不再列出来（完整的过程只在开场的全屏过程页里看）
      expect(find.text('准备当前题的讲解', findRichText: true), findsNothing);
      expect(find.text('独立核对题目', findRichText: true), findsOneWidget);
    });

    testWidgets('还在回复但眼下没有在跑的活动：写"正在思考"，星光还在闪', (tester) async {
      await pump(tester, trace(activities: const [planned]));
      await tester.pump(const Duration(seconds: 2));
      final line = tester.widget<AiStatusLine>(find.byType(AiStatusLine));
      expect(line.label, '正在思考');
      expect(line.running, isTrue);
      expect(find.byType(AiSparkle), findsOneWidget);
    });

    testWidgets('这一轮讲完了：✓ 和"讲解已准备好"，不再闪、不再扫光', (tester) async {
      await pump(tester, trace(activities: const [planned], responding: false));
      await tester.pump(const Duration(seconds: 2));
      final line = tester.widget<AiStatusLine>(find.byType(AiStatusLine));
      expect(line.label, '讲解已准备好');
      expect(line.running, isFalse);
      expect(find.byType(AiSparkle), findsNothing);
      expect(find.byIcon(AppIcons.check), findsOneWidget);
      expect(tester.binding.transientCallbackCount, 0);
    });

    testWidgets('被打断：写"本轮思考已暂停"', (tester) async {
      await pump(tester, trace(responding: false, interrupted: true));
      await tester.pump(const Duration(seconds: 2));
      expect(
        tester.widget<AiStatusLine>(find.byType(AiStatusLine)).label,
        '本轮思考已暂停',
      );
    });

    testWidgets('教学决策给了一句学生可见的安排：用它，不用固定的一句', (tester) async {
      await pump(
        tester,
        trace(
          activities: const [
            TutorActivity(
              id: 'a3',
              skill: 'tutor.decide',
              operation: 'run',
              state: 'running',
              summary: '先带你找出已知条件',
            ),
          ],
        ),
      );
      expect(
        tester.widget<AiStatusLine>(find.byType(AiStatusLine)).label,
        '先带你找出已知条件',
      );
    });

    testWidgets('当前这一步换成下一句：新的一句逐字显示，一个字一个字出来', (tester) async {
      late StateSetter update;
      var activities = const [solving];
      await pump(
        tester,
        StatefulBuilder(
          builder: (context, setState) {
            update = setState;
            return trace(activities: activities);
          },
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(seconds: 2));
      final text = find.byType(GraphemeRevealText);
      expect(alphas(tester, text), everyElement(1.0));

      update(() => activities = const [planned, checking]);
      await tester.pump();
      expect(plain(tester, text), '验算数学关系');
      expect(alphas(tester, text), everyElement(0.0));

      await tester.pump(const Duration(milliseconds: 45));
      final mid = alphas(tester, text);
      expect(mid.first, inExclusiveRange(0.0, 1.0));
      expect(mid.last, 0.0);

      await tester.pump(const Duration(seconds: 2));
      expect(alphas(tester, text), everyElement(1.0));
    });

    testWidgets('进行中的文字有一道光扫过；做完就停', (tester) async {
      await pump(tester, trace());
      await tester.pump();
      expect(tester.widget<Shimmer>(find.byType(Shimmer)).active, isTrue);
      expect(tester.binding.transientCallbackCount, greaterThan(0));

      await pump(tester, trace(responding: false));
      await tester.pump(const Duration(seconds: 2));
      expect(tester.widget<Shimmer>(find.byType(Shimmer)).active, isFalse);
    });

    testWidgets('开着"减少动态效果"：星光不动，没有扫光，文字直接显示', (tester) async {
      disableAnimationsFor(tester);
      await pump(tester, trace());
      await tester.pump();
      expect(tester.binding.transientCallbackCount, 0);
      expect(
        alphas(tester, find.byType(GraphemeRevealText)),
        everyElement(1.0),
      );
    });
  });

  group('AI 回复的文字逐字显示', () {
    TutorTurn aiTurn(String id, String text, {bool streaming = false}) =>
        TutorTurn(
          id: id,
          role: TurnRole.tutor,
          streaming: streaming,
          blocks: [TutorBlock.text(id: 'b-$id', markdown: text)],
        );

    Widget dialogue(List<TutorTurn> turns) =>
        SizedBox(height: 700, child: DialogueView(turns: turns));

    testWidgets('恢复会话：一进来就有的回复直接显示，不逐字', (tester) async {
      await pump(tester, dialogue([aiTurn('t1', '先读题，找出已知条件。')]));
      await tester.pump();
      expect(find.byType(GraphemeRevealText), findsNothing);
      expect(find.text('先读题，找出已知条件。', findRichText: true), findsOneWidget);
    });

    testWidgets('新来的回复：从第一个字开始逐字显现，一批字最长 1.2 秒显现完', (tester) async {
      final turns = [aiTurn('t1', '先读题。')];
      await pump(tester, dialogue(turns));
      turns.add(aiTurn('t2', '对，把已知条件一条一条列出来，再看要求什么。'));
      await pump(tester, dialogue([...turns]));
      await tester.pump(const Duration(milliseconds: 1));

      final fresh = find.descendant(
        of: find.byKey(const ValueKey('t2')),
        matching: find.byType(GraphemeRevealText),
      );
      expect(fresh, findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('t1')),
          matching: find.byType(GraphemeRevealText),
        ),
        findsNothing,
        reason: '原来就有的那一轮不重播',
      );
      await tester.pump(const Duration(milliseconds: 150));
      final mid = alphas(tester, fresh);
      expect(mid.first, 1.0);
      expect(mid.last, 0.0);

      await tester.pump(const Duration(milliseconds: 1250));
      expect(alphas(tester, fresh), everyElement(1.0));
    });

    testWidgets('流式：同一轮多出几个字，只有新字播，前面的不动', (tester) async {
      final turns = [aiTurn('t1', '先读题。')];
      await pump(tester, dialogue(turns));
      await pump(
        tester,
        dialogue([...turns, aiTurn('t2', '对，', streaming: true)]),
      );
      await tester.pump(const Duration(milliseconds: 1));
      await tester.pump(const Duration(seconds: 2));
      final reply = find.descendant(
        of: find.byKey(const ValueKey('t2')),
        matching: find.byType(GraphemeRevealText),
      );
      expect(alphas(tester, reply), everyElement(1.0));

      await pump(
        tester,
        dialogue([...turns, aiTurn('t2', '对，继续算', streaming: true)]),
      );
      await tester.pump();
      final grown = alphas(tester, reply);
      expect(plain(tester, reply), '对，继续算');
      expect(grown.take(2), everyElement(1.0), reason: '已经显现的不重播');
      expect(grown.skip(2), everyElement(0.0));
      await tester.pump(const Duration(seconds: 2));
      expect(alphas(tester, reply), everyElement(1.0));
    });

    testWidgets('往回翻看：刚来过的回复滚出去再回来，直接显示，不重播', (tester) async {
      final turns = [
        for (var i = 0; i < 24; i++)
          aiTurn('t$i', '第 $i 轮的讲解，比较长的一段文字，占满几行。' * 3),
      ];
      await pump(tester, dialogue(turns));
      turns.add(aiTurn('latest', '最新的一轮讲解。'));
      await pump(tester, dialogue([...turns]));
      await tester.pump(const Duration(milliseconds: 1));
      await tester.pump(const Duration(seconds: 3));
      expect(find.byType(GraphemeRevealText), findsOneWidget);

      // 滚到最上面，再滚回来：最新的一轮被销毁、重新建出来
      await tester.drag(find.byType(ListView), const Offset(0, 40000));
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('最新的一轮讲解。', findRichText: true), findsNothing);
      await tester.drag(find.byType(ListView), const Offset(0, -40000));
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('最新的一轮讲解。', findRichText: true), findsOneWidget);
      expect(find.byType(GraphemeRevealText), findsNothing);
    });

    testWidgets('开着"减少动态效果"：新来的回复也直接显示', (tester) async {
      disableAnimationsFor(tester);
      final turns = [aiTurn('t1', '先读题。')];
      await pump(tester, dialogue(turns));
      await pump(tester, dialogue([...turns, aiTurn('t2', '对，继续算。')]));
      await tester.pump(const Duration(milliseconds: 1));
      final reply = find.descendant(
        of: find.byKey(const ValueKey('t2')),
        matching: find.byType(GraphemeRevealText),
      );
      expect(alphas(tester, reply), everyElement(1.0));
    });

    testWidgets('对话区底部的状态行：星光 + 逐字显示的一句话，不再是转圈', (tester) async {
      await pump(
        tester,
        const SizedBox(
          height: 700,
          child: DialogueView(turns: [], statusText: '正在看题…', responding: true),
        ),
      );
      await tester.pump();
      final line = tester.widget<AiStatusLine>(find.byType(AiStatusLine));
      expect(line.label, '正在看题…');
      expect(find.byType(AppSpinner), findsNothing);
      expect(find.byType(AiSparkle), findsOneWidget);
    });

    testWidgets('对话区里的思考行：一行，在学生那句话的后面', (tester) async {
      await pump(
        tester,
        const SizedBox(
          height: 700,
          child: DialogueView(
            turns: [
              TutorTurn(id: 's1', role: TurnRole.student, displayText: '我选 B'),
            ],
            activities: [solving],
            responding: true,
          ),
        ),
      );
      await tester.pump();
      expect(find.byType(AiStatusLine), findsOneWidget);
      expect(find.byType(AppIconButton), findsNothing);
    });
  });

  group('内容块：哪些文字逐字显现', () {
    Widget block(TutorBlock b, {bool reveal = true}) => Padding(
      padding: const EdgeInsets.all(AppSpacing.l),
      child: TutorBlockView(block: b, reveal: reveal),
    );

    final texts = <String, TutorBlock>{
      '讲解': const TutorBlock.text(id: 'b1', markdown: '先读题。'),
      '提问': const TutorBlock.question(id: 'b2', markdown: '已知什么？'),
      '提示': const TutorBlock.hint(id: 'b3', level: 1, markdown: '想想单位。'),
      '反馈': const TutorBlock.feedback(
        id: 'b4',
        tone: FeedbackTone.positive,
        markdown: '对了！',
      ),
    };
    for (final entry in texts.entries) {
      testWidgets('${entry.key}：reveal 为真逐字显现，为假直接显示', (tester) async {
        await pump(tester, block(entry.value));
        expect(find.byType(GraphemeRevealText), findsOneWidget);
        await pump(tester, block(entry.value, reveal: false));
        expect(find.byType(GraphemeRevealText), findsNothing);
      });
    }

    testWidgets('步骤、总结、公式这类整块到达的卡片不逐字', (tester) async {
      for (final b in const [
        TutorBlock.steps(id: 'b5', items: ['先量边长', '再算面积']),
        TutorBlock.summary(id: 'b6', title: '方法', points: ['找已知']),
        TutorBlock.math(id: 'b7', latex: 'x+1=2'),
      ]) {
        await pump(tester, block(b));
        expect(find.byType(GraphemeRevealText), findsNothing, reason: '$b');
      }
    });
  });
}
