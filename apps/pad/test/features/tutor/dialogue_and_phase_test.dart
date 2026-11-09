import 'package:aiclass_pad/design_system/design_system.dart';
import 'package:aiclass_pad/features/tutor/domain/tutor_block.dart';
import 'package:aiclass_pad/features/tutor/domain/tutor_protocol.dart';
import 'package:aiclass_pad/features/tutor/domain/tutor_session.dart';
import 'package:aiclass_pad/features/tutor/presentation/widgets/dialogue_view.dart';
import 'package:aiclass_pad/features/tutor/presentation/widgets/tutor_phase_bar.dart';
import 'package:aiclass_pad/l10n/generated/app_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../design_system/design_harness.dart' show disableAnimationsFor;

/// 讲题页顶栏的步骤条，和对话区新内容的入场动画。
void main() {
  testWidgets('layout rebuild does not force the dialogue back to the latest', (
    tester,
  ) async {
    Widget view(double height) => MaterialApp(
      theme: AppTheme.light(),
      locale: const Locale('zh', 'CN'),
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: [
        AppLocalizations.delegate,
        ...AppDesignScope.localizationsDelegates,
      ],
      builder: (context, child) => AppDesignScope(child: child!),
      home: Scaffold(
        body: SizedBox(
          height: height,
          child: DialogueView(
            padding: EdgeInsets.only(bottom: height),
            header: const SizedBox(height: 1000),
            turns: const [],
          ),
        ),
      ),
    );
    await tester.pumpWidget(view(400));
    await tester.pumpAndSettle();
    final scroll = tester.widget<ListView>(find.byType(ListView)).controller!;
    // Keep follow enabled: a pure rebuild must not enqueue another scroll.
    scroll.jumpTo(120);
    await tester.pumpWidget(view(360));
    await tester.pumpAndSettle();
    expect(scroll.offset, 120);
    expect(scroll.position.isScrollingNotifier.value, isFalse);
  });

  Future<void> pump(WidgetTester tester, Widget child) {
    tester.view
      ..physicalSize = const Size(800, 900)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    return tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        locale: const Locale('zh', 'CN'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: [
          AppLocalizations.delegate,
          ...AppDesignScope.localizationsDelegates,
        ],
        builder: (context, child) => AppDesignScope(child: child!),
        home: Scaffold(body: child),
      ),
    );
  }

  group('步骤条', () {
    List<SegmentState> segmentsOf(WidgetTester tester) => tester
        .widget<SegmentedProgress>(find.byType(SegmentedProgress))
        .segments;

    testWidgets('一开始：第 1 格是当前，其余没到；写着"理解题意"', (tester) async {
      await pump(tester, const TutorPhaseBar(phase: TutorPhase.understand));
      expect(find.text('理解题意'), findsOneWidget);
      expect(segmentsOf(tester), [
        SegmentState.current,
        ...List.filled(5, SegmentState.pending),
      ]);
    });

    testWidgets('走到哪一步，前面的格子就是成功色，当前格是"当前"', (tester) async {
      const expected = {
        TutorPhase.strategy: ('找思路', 1),
        TutorPhase.solve: ('分步做', 2),
        TutorPhase.answer: ('得出答案', 3),
        TutorPhase.summary: ('总结方法', 4),
        TutorPhase.variant: ('变式巩固', 5),
      };
      for (final entry in expected.entries) {
        final (label, index) = entry.value;
        await pump(tester, TutorPhaseBar(phase: entry.key));
        expect(find.text(label), findsOneWidget, reason: '${entry.key}');
        expect(segmentsOf(tester), [
          ...List.filled(index, SegmentState.success),
          SegmentState.current,
          ...List.filled(5 - index, SegmentState.pending),
        ], reason: '${entry.key}');
      }
    });

    testWidgets('讲完了：6 格全部填满，写着"讲完了"', (tester) async {
      await pump(tester, const TutorPhaseBar(phase: TutorPhase.completed));
      expect(find.text('讲完了'), findsOneWidget);
      expect(segmentsOf(tester), List.filled(6, SegmentState.success));
    });

    testWidgets('读屏读"讲题进度：第 3 步，共 6 步，分步做"', (tester) async {
      final handle = tester.ensureSemantics();
      await pump(tester, const TutorPhaseBar(phase: TutorPhase.solve));
      expect(find.bySemanticsLabel('讲题进度：第 3 步，共 6 步，分步做'), findsOneWidget);
      await pump(tester, const TutorPhaseBar(phase: TutorPhase.completed));
      expect(find.bySemanticsLabel('讲题进度：全部完成'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('六个阶段正好对应协议里除 completed 之外的所有阶段', (tester) async {
      expect(TutorPhaseBar.phases, [
        for (final p in TutorPhase.values)
          if (p != TutorPhase.completed) p,
      ]);
    });
  });

  group('步骤条（网关按证据报告的进度）', () {
    List<SegmentState> segmentsOf(WidgetTester tester) => tester
        .widget<SegmentedProgress>(find.byType(SegmentedProgress))
        .segments;

    TutorPhaseBar bar(
      TutorPhase phase, {
      int done = 0,
      int total = 4,
      bool study = false,
    }) => TutorPhaseBar(
      phase: phase,
      progress: TutorProgress(done: done, total: total),
      studyHeader: study,
    );

    testWidgets('格子数是备课的步骤数；一步都没做对时第 1 格是当前', (tester) async {
      await pump(tester, bar(TutorPhase.understand));
      expect(find.text('已完成 0 / 4 步'), findsOneWidget);
      expect(find.text('理解题意'), findsNothing);
      expect(segmentsOf(tester), [
        SegmentState.current,
        ...List.filled(3, SegmentState.pending),
      ]);
      await pump(tester, bar(TutorPhase.solve, total: 3));
      expect(segmentsOf(tester), hasLength(3));
    });

    testWidgets('做对几步，前几格就是成功色，下一格是当前', (tester) async {
      await pump(tester, bar(TutorPhase.solve, done: 2));
      expect(find.text('已完成 2 / 4 步'), findsOneWidget);
      expect(segmentsOf(tester), [
        SegmentState.success,
        SegmentState.success,
        SegmentState.current,
        SegmentState.pending,
      ]);
    });

    testWidgets('只看进度，不看阶段：AI 回退或跳过阶段，格子不变', (tester) async {
      final seen = <List<SegmentState>>[];
      for (final phase in [
        TutorPhase.understand,
        TutorPhase.strategy,
        TutorPhase.answer,
        TutorPhase.strategy, // 答错后 AI 改问一个小问题：阶段退回去了
      ]) {
        await pump(tester, bar(phase, done: 1));
        expect(find.text('已完成 1 / 4 步'), findsOneWidget, reason: '$phase');
        seen.add(segmentsOf(tester));
      }
      expect(seen.map((s) => s.join(',')).toSet(), hasLength(1));
    });

    testWidgets('原题做对进入变式：格子全满，写"变式巩固"；讲完写"讲完了"', (tester) async {
      await pump(tester, bar(TutorPhase.variant, done: 4));
      expect(find.text('变式巩固'), findsOneWidget);
      expect(segmentsOf(tester), List.filled(4, SegmentState.success));
      await pump(tester, bar(TutorPhase.completed, done: 2));
      expect(find.text('讲完了'), findsOneWidget);
      expect(segmentsOf(tester), List.filled(4, SegmentState.success));
    });

    testWidgets('异常数据不会画坏：做对的步骤数超过总数、总数为 0', (tester) async {
      await pump(tester, bar(TutorPhase.solve, done: 9, total: 3));
      expect(segmentsOf(tester), List.filled(3, SegmentState.success));
      await pump(tester, bar(TutorPhase.solve, total: 0));
      expect(segmentsOf(tester), [SegmentState.current]);
    });

    testWidgets('读屏读"讲题进度：已完成 2 步，共 4 步"', (tester) async {
      final handle = tester.ensureSemantics();
      await pump(tester, bar(TutorPhase.solve, done: 2));
      expect(find.bySemanticsLabel('讲题进度：已完成 2 步，共 4 步'), findsOneWidget);
      await pump(tester, bar(TutorPhase.completed, done: 4));
      expect(find.bySemanticsLabel('讲题进度：全部完成'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('主题蓝顶带上也用进度（白色文字）', (tester) async {
      await pump(tester, bar(TutorPhase.solve, done: 1, study: true));
      expect(find.text('已完成 1 / 4 步'), findsOneWidget);
      expect(segmentsOf(tester).first, SegmentState.success);
    });
  });

  group('对话区入场动画', () {
    TutorTurn aiTurn(String id, String text) => TutorTurn(
      id: id,
      role: TurnRole.tutor,
      blocks: [TutorBlock.text(id: 'b-$id', markdown: text)],
    );

    TutorTurn studentTurn(String id, String text) =>
        TutorTurn(id: id, role: TurnRole.student, displayText: text);

    /// 这段文字外面的透明度（所有祖先里最透明的那个，就是动画的当前进度）。
    double alphaOf(WidgetTester tester, String text) {
      final opacities = find.ancestor(
        of: find.textContaining(text),
        matching: find.byType(Opacity),
      );
      expect(opacities, findsWidgets, reason: text);
      return tester
          .widgetList<Opacity>(opacities)
          .map((o) => o.opacity)
          .reduce((a, b) => a < b ? a : b);
    }

    Widget dialogue(List<TutorTurn> turns) =>
        SizedBox(height: 700, child: DialogueView(turns: turns));

    testWidgets('恢复会话：已有的内容直接显示，不做动画', (tester) async {
      await pump(
        tester,
        dialogue([aiTurn('t1', '先读题'), studentTurn('s1', 'B 进价')]),
      );
      expect(alphaOf(tester, '先读题'), 1);
      expect(alphaOf(tester, 'B 进价'), 1);
    });

    testWidgets('新来的 AI 回复和学生的话：从透明开始，之后到位', (tester) async {
      final turns = [aiTurn('t1', '先读题')];
      await pump(tester, dialogue(turns));

      turns
        ..add(studentTurn('s1', '我选进价'))
        ..add(aiTurn('t2', '对，继续算'));
      await pump(tester, dialogue([...turns]));
      expect(alphaOf(tester, '先读题'), 1, reason: '原来的不动');
      expect(alphaOf(tester, '我选进价'), 0);
      expect(alphaOf(tester, '对，继续算'), 0);

      await tester.pump(const Duration(milliseconds: 1)); // 延迟到点，开始动画
      await tester.pump(const Duration(milliseconds: 120));
      expect(alphaOf(tester, '对，继续算'), allOf(greaterThan(0), lessThan(1)));
      await tester.pump(const Duration(seconds: 2));
      expect(alphaOf(tester, '我选进价'), 1);
      expect(alphaOf(tester, '对，继续算'), 1);
    });

    testWidgets('这一轮还在流式输出时更新内容，不会重播动画', (tester) async {
      await pump(tester, dialogue([aiTurn('t1', '先读题')]));
      await pump(tester, dialogue([aiTurn('t1', '先读题'), aiTurn('t2', '对，')]));
      await tester.pump(const Duration(milliseconds: 1));
      await tester.pump(const Duration(seconds: 2));
      expect(alphaOf(tester, '对，'), 1);

      // 同一轮多出了几个字
      await pump(
        tester,
        dialogue([aiTurn('t1', '先读题'), aiTurn('t2', '对，继续算')]),
      );
      expect(alphaOf(tester, '对，继续算'), 1);
      await tester.pump(const Duration(milliseconds: 100));
      expect(alphaOf(tester, '对，继续算'), 1);
    });

    testWidgets('往回滚动再看到刚来过的内容：不重播', (tester) async {
      final turns = [
        for (var i = 0; i < 20; i++) aiTurn('t$i', '第 $i 轮的讲解，比较长的一段文字'),
      ];
      await pump(tester, dialogue(turns));
      turns.add(aiTurn('latest', '最新的一轮'));
      await pump(tester, dialogue([...turns]));
      await tester.pump(const Duration(milliseconds: 1));
      await tester.pump(const Duration(seconds: 2));
      expect(alphaOf(tester, '最新的一轮'), 1);

      // 滚到最上面，最新的一轮被回收；再滚回来
      await tester.drag(find.byType(ListView), const Offset(0, 6000));
      await tester.pumpAndSettle();
      expect(find.textContaining('最新的一轮'), findsNothing);
      await tester.drag(find.byType(ListView), const Offset(0, -6000));
      await tester.pump();
      expect(find.textContaining('最新的一轮'), findsOneWidget);
      expect(alphaOf(tester, '最新的一轮'), 1, reason: '重新出现时直接显示');
    });

    testWidgets('"减少动态效果"：新内容直接出现', (tester) async {
      disableAnimationsFor(tester);
      await pump(tester, dialogue([aiTurn('t1', '先读题')]));
      await pump(
        tester,
        dialogue([aiTurn('t1', '先读题'), aiTurn('t2', '对，继续算')]),
      );
      await tester.pump();
      expect(alphaOf(tester, '对，继续算'), 1);
    });
  });

  group('对错标记（2026-11-05：对话里只有老师一个声音）', () {
    TutorTurn student(String id, String text) =>
        TutorTurn(id: id, role: TurnRole.student, displayText: text);

    TutorTurn tutor(String id, String text, {AnswerVerdict? verdict}) =>
        TutorTurn(
          id: id,
          role: TurnRole.tutor,
          blocks: [
            if (verdict != null)
              TutorBlock.verdict(id: 'v-$id', verdict: verdict),
            TutorBlock.text(id: 'b-$id', markdown: text),
          ],
        );

    Widget dialogue(List<TutorTurn> turns) =>
        SizedBox(height: 700, child: DialogueView(turns: turns));

    Finder icon(IconData data) =>
        find.byWidgetPredicate((w) => w is Icon && w.icon == data);

    testWidgets('判出对错的作答旁画标记，读屏念"答对了 / 还差一点"；老师的话里不出现', (tester) async {
      await pump(
        tester,
        dialogue([
          student('s1', '64'),
          tutor('t1', '八折是按标价算的。', verdict: AnswerVerdict.incorrect),
          student('s2', '160'),
          tutor('t2', '对，标价就是 160 元。', verdict: AnswerVerdict.correct),
        ]),
      );
      await tester.pumpAndSettle();
      expect(icon(AppIcons.corrective), findsOneWidget);
      expect(icon(AppIcons.success), findsOneWidget);
      // 读屏能念出来（标记和学生那一条可能合成一个节点，所以按包含查）
      final semantics = tester.ensureSemantics();
      expect(find.bySemanticsLabel(RegExp('还差一点')), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('答对了')), findsOneWidget);
      semantics.dispose();
      // 标记挨着学生那一条（同一行），不在老师的回复里另占一块
      final mark = tester.getCenter(icon(AppIcons.success));
      final bubble = tester.getCenter(find.text('160'));
      expect((mark.dy - bubble.dy).abs(), lessThan(4));
      expect(mark.dx, lessThan(bubble.dx));
    });

    testWidgets('没判出对错（没核验、读出来的）：不画标记', (tester) async {
      await pump(
        tester,
        dialogue([student('s1', '我选 a'), tutor('t1', '说说你是怎么想的。')]),
      );
      await tester.pumpAndSettle();
      expect(icon(AppIcons.success), findsNothing);
      expect(icon(AppIcons.corrective), findsNothing);
    });

    testWidgets('恢复会话：已有的标记直接显示，不再弹一次', (tester) async {
      await pump(
        tester,
        dialogue([
          student('s1', '160'),
          tutor('t1', '对。', verdict: AnswerVerdict.correct),
        ]),
      );
      await tester.pump();
      final opacities = find.ancestor(
        of: icon(AppIcons.success),
        matching: find.byType(Opacity),
      );
      expect(
        tester.widgetList<Opacity>(opacities).every((o) => o.opacity == 1),
        isTrue,
      );
    });
  });
}
