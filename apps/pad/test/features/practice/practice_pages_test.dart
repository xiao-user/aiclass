import 'package:aiclass_pad/app/router/app_routes.dart';
import 'package:aiclass_pad/design_system/design_system.dart';
import 'package:aiclass_pad/features/learning/learning.dart';
import 'package:aiclass_pad/features/mistakes/mistakes.dart';
import 'package:aiclass_pad/features/practice/data/mock/mock_practice_bank.dart';
import 'package:aiclass_pad/features/practice/presentation/practice_flow_controller.dart';
import 'package:aiclass_pad/shared/domain/enums.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/app_harness.dart';

/// 用模拟题库里的标准答案（或故意答错）作答当前这一题，然后点「检查」。
Future<void> answerCurrent(
  AppHarness h, {
  bool correct = true,
  bool check = true,
}) async {
  final flow = h.container.read(practiceFlowProvider) as FlowActive;
  final entry = mockBank.firstWhere((e) => e.id == flow.planned.id);
  if (entry.type == ProblemType.choice) {
    final keys = ['a', 'b', 'c', 'd'];
    final pick = correct
        ? entry.answer
        : keys.firstWhere((k) => k != entry.answer);
    await h.tester.tap(find.text(pick.toUpperCase()));
  } else {
    await h.tester.enterText(
      find.byType(EditableText).first,
      correct ? entry.answer : '99999',
    );
  }
  await h.settle(4);
  if (check) {
    await h.tester.tap(find.text('检查'));
    await h.settle(10);
  }
}

void main() {
  group('练习首页', () {
    testWidgets('新学生：只有一张摸底小测，点开始进入做题', (tester) async {
      final h = AppHarness(tester);
      await h.start();
      h.go(AppRoutes.practice);
      await h.settle(20);

      expect(find.text('摸底小测'), findsWidgets);
      expect(find.textContaining('先做一组'), findsOneWidget);
      expect(find.text('开始'), findsOneWidget);
      // 新学生没有挑战组
      expect(find.text('挑战一下'), findsNothing);

      await tester.tap(find.text('开始'));
      await h.settle(30);
      expect(find.text('检查'), findsOneWidget);
      expect(find.textContaining('第 1 /'), findsWidgets);
      await h.finish();
    });

    testWidgets('有了学情：为你精选 + 挑战；点「按章节」列出本年级的章', (tester) async {
      final h = AppHarness(tester);
      await h.start();
      await h.practiced({
        'm7a-rational': List.filled(6, PracticeOutcome.independent),
        'm7a-rational-ops': List.filled(6, PracticeOutcome.independent),
        'm8b-pythagorean': [PracticeOutcome.wrong, PracticeOutcome.wrong],
      }, difficulty: 3);
      h.go(AppRoutes.practice);
      await h.settle(24);

      expect(find.text('为你精选'), findsWidgets);
      // 最薄弱的是勾股定理（答错两次）
      expect(find.text('勾股定理'), findsWidgets);
      expect(find.text('挑战一下'), findsWidgets);
      expect(find.text('换一组'), findsOneWidget);

      await tester.tap(find.text('按章节'));
      await h.settle(20);
      expect(find.text('八年级上册'), findsOneWidget);
      expect(find.text('三角形'), findsOneWidget);
      // 默认是学生自己的年级
      expect(find.text('七年级上册'), findsNothing);
      await tester.tap(find.text('七年级').first);
      await h.settle(20);
      expect(find.text('七年级上册'), findsOneWidget);
      expect(find.text('有理数'), findsOneWidget);
      await h.finish();
    });

    testWidgets('学情变了之后，推荐跟着变，不会一直停在摸底上', (tester) async {
      final h = AppHarness(tester);
      await h.start();
      h.go(AppRoutes.practice);
      await h.settle(20);
      expect(find.textContaining('先做一组'), findsOneWidget);

      // 比如在别处讲完了一道题：学情有了
      await h.practiced({
        'm7a-rational': List.filled(3, PracticeOutcome.independent),
      });
      await h.settle(40);
      expect(find.textContaining('先做一组'), findsNothing);
      expect(find.text('为你精选'), findsWidgets);
      await h.finish();
    });

    testWidgets('错题复习：嵌在练习页里', (tester) async {
      final h = AppHarness(tester);
      await h.start();
      h.go(AppRoutes.practice);
      await h.settle(20);
      await tester.tap(find.textContaining('错题复习').first);
      await h.settle(20);
      expect(find.text('开始复习'), findsWidgets);
      expect(find.textContaining('未来 7 天'), findsOneWidget);
      await h.finish();
    });

    testWidgets('老的复习地址跳到练习页的「错题复习」', (tester) async {
      final h = AppHarness(tester);
      await h.start();
      h.go(AppRoutes.review);
      await h.settle(20);
      expect(find.textContaining('未来 7 天'), findsOneWidget);
      await h.finish();
    });
  });

  group('一组练习', () {
    testWidgets('从头做到尾：答题、反馈、小结，掌握度和错题本都更新了', (tester) async {
      final h = AppHarness(tester);
      await h.start();
      h.go(AppRoutes.practice);
      await h.settle(20);
      await tester.tap(find.text('开始'));
      await h.settle(30);

      final total =
          (h.container.read(practiceFlowProvider) as FlowActive).total;
      expect(total, greaterThanOrEqualTo(3));

      // 第 1 题答对：反馈条出现，选项锁住
      await answerCurrent(h);
      expect(find.text('答对了'), findsOneWidget);
      expect(find.text('继续'), findsOneWidget);
      expect(find.text('检查'), findsNothing);

      await tester.tap(find.text('继续'));
      await h.settle(20);
      // 第 2 题故意答错：还差一点 + 正确答案 + 加入错题本
      await answerCurrent(h, correct: false);
      expect(find.text('还差一点'), findsOneWidget);
      expect(find.textContaining('正确答案'), findsOneWidget);
      expect(find.text('已加入错题本，明天开始复习'), findsOneWidget);
      expect(find.text('AI 带我做这题'), findsOneWidget);

      var index = 2;
      while (index < total) {
        await tester.tap(find.text('继续'));
        await h.settle(20);
        await answerCurrent(h);
        index++;
      }
      await tester.tap(find.text('看小结'));
      await h.settle(40);

      expect(find.text('掌握度变化'), findsOneWidget);
      expect(
        find.textContaining('做对了 ${total - 1} / $total 题'),
        findsOneWidget,
      );
      expect(find.text('再来一组'), findsOneWidget);
      expect(find.text('看图谱'), findsOneWidget);
      expect(find.textContaining('1 题已加入错题本'), findsOneWidget);

      final mistakes = await tester.runAsync(
        () => h.container.read(mistakeRepositoryProvider).getAll(),
      );
      expect(
        mistakes!.where((m) => m.source == MistakeSource.practice),
        hasLength(1),
      );
      final snapshot = await tester.runAsync(
        () async =>
            (await h.container.read(learningServiceProvider.future)).snapshot(),
      );
      expect(snapshot!.isEmpty, isFalse);

      await tester.tap(find.text('完成'));
      await h.settle(30);
      // 回到练习首页：已经有学情，不再是摸底
      expect(find.text('为你精选'), findsWidgets);
      expect(find.textContaining('先做一组'), findsNothing);
      await h.finish();
    });

    testWidgets('作答时有回应：答对 correct、答错 wrong、做完 complete；读题时是安静的', (
      tester,
    ) async {
      final h = AppHarness(tester);
      await h.start();
      h.go(AppRoutes.practice);
      await h.settle(20);
      h.feedback.player.played.clear();
      h.feedback.haptics.performed.clear();

      await tester.tap(find.text('开始'));
      await h.settle(30);
      // 进入一组：一声"唰"；读题、选答案之前没有别的声音
      expect(h.feedback.player.sounds, contains(AppSound.whoosh));
      expect(h.feedback.player.sounds, isNot(contains(AppSound.correct)));
      final total =
          (h.container.read(practiceFlowProvider) as FlowActive).total;

      h.feedback.player.played.clear();
      h.feedback.haptics.performed.clear();
      await answerCurrent(h);
      h.feedback.advance(const Duration(seconds: 1));
      expect(h.feedback.player.sounds, contains(AppSound.correct));
      expect(h.feedback.haptics.performed, contains(AppHaptic.medium));

      await tester.tap(find.text('继续'));
      await h.settle(20);
      h.feedback.player.played.clear();
      h.feedback.haptics.performed.clear();
      h.feedback.advance(const Duration(seconds: 1));
      await answerCurrent(h, correct: false);
      expect(h.feedback.player.sounds, contains(AppSound.wrong));
      expect(h.feedback.player.sounds, isNot(contains(AppSound.correct)));
      expect(h.feedback.haptics.performed, contains(AppHaptic.lightTwice));

      for (var i = 2; i < total; i++) {
        await tester.tap(find.text('继续'));
        await h.settle(20);
        h.feedback.advance(const Duration(seconds: 1));
        await answerCurrent(h);
      }
      h.feedback.player.played.clear();
      h.feedback.advance(const Duration(seconds: 1));
      await tester.tap(find.text('看小结'));
      await h.settle(30);
      // 一组做完：complete（没有知识点真正掌握，所以不是 mastery）
      expect(h.feedback.player.sounds, contains(AppSound.complete));
      expect(h.feedback.player.sounds, isNot(contains(AppSound.mastery)));
      await h.finish();
    });

    testWidgets('一题没做就点 ×：直接退出；做了题再点 ×：要确认，之后可以接着做', (tester) async {
      final h = AppHarness(tester);
      await h.start();
      h.go(AppRoutes.practice);
      await h.settle(20);
      await tester.tap(find.text('开始'));
      await h.settle(30);

      // 一题没做：直接回到首页
      await tester.tap(find.byIcon(AppIcons.close));
      await h.settle(20);
      expect(find.text('检查'), findsNothing);
      expect(find.text('继续上次的练习'), findsNothing);

      await tester.tap(find.text('开始'));
      await h.settle(30);
      await answerCurrent(h);
      await tester.tap(find.text('继续'));
      await h.settle(20);

      await tester.tap(find.byIcon(AppIcons.close));
      await h.settle(10);
      expect(find.text('现在退出吗？'), findsOneWidget);
      // 先选"继续做题"
      await tester.tap(find.text('继续做题'));
      await h.settle(10);
      expect(find.text('检查'), findsOneWidget);

      await tester.tap(find.byIcon(AppIcons.close));
      await h.settle(10);
      await tester.tap(find.text('退出'));
      await h.settle(30);
      expect(find.text('继续上次的练习'), findsOneWidget);

      await tester.tap(find.text('继续').last);
      await h.settle(30);
      expect(find.textContaining('第 2 /'), findsWidgets);
      await h.finish();
    });

    testWidgets('选择题：不选就不能检查；选了才亮', (tester) async {
      final h = AppHarness(tester);
      await h.start();
      h.go(AppRoutes.practice);
      await h.settle(20);
      await tester.tap(find.text('开始'));
      await h.settle(30);

      final flow = h.container.read(practiceFlowProvider) as FlowActive;
      expect(flow.canSubmit, isFalse);
      await tester.tap(find.text('检查'), warnIfMissed: false);
      await h.settle(10);
      expect(
        (h.container.read(practiceFlowProvider) as FlowActive).phase,
        QuestionPhase.answering,
      );
      await answerCurrent(h, check: false);
      expect(
        (h.container.read(practiceFlowProvider) as FlowActive).canSubmit,
        isTrue,
      );
      await h.finish();
    });
  });

  group('知识点页', () {
    testWidgets('显示这一章的题目，「练这一章」开始一组', (tester) async {
      final h = AppHarness(tester);
      await h.start();
      h.go(AppRoutes.practiceKp('m7a-linear-eq'));
      await h.settle(30);

      expect(find.text('一元一次方程'), findsWidgets);
      expect(find.text('练这一章'), findsOneWidget);
      expect(find.text('先要学会'), findsOneWidget);
      expect(find.text('这一章的全部题目'), findsOneWidget);
      expect(find.textContaining('第 1 题'), findsOneWidget);

      await tester.tap(find.text('选择题').first);
      await h.settle(20);
      expect(find.textContaining('第 1 题'), findsOneWidget);

      await tester.tap(find.text('练这一章'));
      await h.settle(30);
      expect(find.text('检查'), findsOneWidget);
      await h.finish();
    });

    testWidgets('点其中一道题：只做这一道', (tester) async {
      final h = AppHarness(tester);
      await h.start();
      h.go(AppRoutes.practiceKp('m7a-linear-eq'));
      await h.settle(30);
      await tester.tap(find.textContaining('第 2 题'));
      await h.settle(30);
      expect(find.textContaining('第 1 / 1 题'), findsWidgets);
      expect(find.text('检查'), findsOneWidget);
      await h.finish();
    });
  });
}
