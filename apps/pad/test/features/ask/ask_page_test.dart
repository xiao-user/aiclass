import 'package:aiclass_pad/app/router/app_routes.dart';
import 'package:aiclass_pad/core/storage/app_database.dart';
import 'package:aiclass_pad/design_system/design_system.dart';
import 'package:aiclass_pad/features/mistakes/presentation/mistake_book_controller.dart';
import 'package:aiclass_pad/features/tutor/domain/tutor_block.dart';
import 'package:aiclass_pad/features/tutor/presentation/widgets/block_views.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sembast/sembast.dart' hide Finder;

import '../../support/app_harness.dart';

/// 答疑页（docs/product/features/ask.md）：入口、追问不判对错、小题反馈、四种「下一步」卡片、
/// 收住后的输入区、转讲题。
void main() {
  testWidgets(
    'ask opens a new session and never creates tutor or learning records',
    (tester) async {
      final h = AppHarness(tester);
      await h.start(demoData: false);
      try {
        h.go(AppRoutes.ask);
        await h.settle();
        await tester.enterText(find.byType(EditableText), '为什么要先通分？');
        await tester.testTextInput.receiveAction(TextInputAction.send);
        await h.settle(30);
        expect(find.text('为什么要先通分？'), findsOneWidget);
        h.go(AppRoutes.home);
        await h.settle();
        h.go(AppRoutes.ask);
        await h.settle();
        expect(find.text('为什么要先通分？'), findsNothing);
        expect(find.text('为什么负负得正？'), findsOneWidget);
        for (final store in [
          AppDatabase.tutorSessions,
          AppDatabase.practiceRecords,
          AppDatabase.kpMastery,
          AppDatabase.mistakes,
        ]) {
          expect(await tester.runAsync(() => store.count(h.database.db)), 0);
        }
      } finally {
        await h.finish();
      }
    },
  );

  Future<AppHarness> open(WidgetTester tester) async {
    final h = AppHarness(tester);
    await h.start();
    h.go(AppRoutes.ask);
    await h.settle(12);
    return h;
  }

  /// 在输入框里打字发出去（第一个问题）。
  Future<void> ask(WidgetTester tester, AppHarness h, String text) async {
    await tester.enterText(find.byType(EditableText), text);
    await tester.testTextInput.receiveAction(TextInputAction.send);
    await h.settle(30);
  }

  Finder tile(String letter) => find.widgetWithText(AppOptionTile, letter);

  testWidgets('练习独立「问一问」卡片：一次点击到答疑页，先是说明和示例', (tester) async {
    final h = AppHarness(tester);
    await h.start();
    await h.settle(20);
    expect(find.text('拍题问 AI'), findsOneWidget);

    h.go(AppRoutes.practice);
    await h.settle(24);
    await tester.tap(find.text('问一问'));
    await h.settle(20);
    expect(h.location, AppRoutes.ask);
    expect(find.text('问 AI'), findsOneWidget);
    expect(find.text('为什么负负得正？'), findsOneWidget);
    expect(find.text('完全平方公式是怎么来的？'), findsOneWidget);
    await tester.tap(find.byIcon(AppIcons.arrowBack));
    await h.settle(24);
    expect(h.location, AppRoutes.practice);
    await h.finish();
  });

  testWidgets('点示例问题：AI 追问一次，选项不判对错（不响对 / 错的声音）', (tester) async {
    final h = await open(tester);
    h.feedback.player.played.clear();

    await tester.tap(find.text('为什么负负得正？'));
    await h.settle(40);
    expect(find.textContaining('先确认一下'), findsOneWidget);
    // 和讲题共用同一套动效：AI 的文字是逐字显现，不是整块蹦出来。
    // 答疑的回合会先以空内容建出来、块后到，这里守着当时那个"arriving 翻成 false"的坑。
    expect(
      tester
          .widgetList<TutorBlockView>(find.byType(TutorBlockView))
          .where((view) => view.reveal),
      isNotEmpty,
    );
    // 追问的选项：三个，点一个不发反馈块
    await tester.tap(tile('C'));
    await h.settle(40);

    final feedbackBlocks = tester
        .widgetList<TutorBlockView>(find.byType(TutorBlockView))
        .where((v) => v.block is FeedbackBlock)
        .length;
    expect(feedbackBlocks, 0, reason: '追问的选项不判对错');
    // 只有选项块自带的轻响，没有答对 / 答错的声音
    expect(h.feedback.player.sounds, everyElement(AppSound.select));
    await h.finish();
  });

  testWidgets('小题答错：反馈卡是"还差一点"，响纠正的声音', (tester) async {
    final h = await open(tester);
    await tester.tap(find.text('为什么负负得正？'));
    await h.settle(40);
    await tester.tap(tile('B'));
    await h.settle(40);
    // 小题：(-3)+(-5)（公式由 MathText 画，按块的类型找）
    final questions = tester
        .widgetList<TutorBlockView>(find.byType(TutorBlockView))
        .where((v) => v.block is QuestionBlock);
    expect(questions, isNotEmpty);
    h.feedback.player.played.clear();

    await tester.enterText(find.byType(EditableText), '8');
    await tester.testTextInput.receiveAction(TextInputAction.send);
    await h.settle(40);

    final feedback = tester
        .widgetList<TutorBlockView>(find.byType(TutorBlockView))
        .map((v) => v.block)
        .whereType<FeedbackBlock>()
        .toList();
    expect(feedback, isNotEmpty);
    expect(feedback.last.tone, FeedbackTone.corrective);
    expect(h.feedback.player.sounds, [AppSound.wrong]);
    await h.finish();
  });

  testWidgets('「下一步」卡片：练这个知识点 → 进入做题；看错题 → 错题列表带这个知识点的筛选', (tester) async {
    final h = await open(tester);
    await tester.tap(find.text('分式方程总出错怎么办？'));
    await h.settle(40);
    // 分式方程的例子：先答对，收尾给「看错题」卡片
    await tester.tap(tile('B'));
    await h.settle(40);
    await tester.tap(tile('B'));
    await h.settle(40);

    expect(find.textContaining('看「分式」的错题'), findsOneWidget);
    await tester.tap(find.text('看错题'));
    await h.settle(30);
    expect(h.location, AppRoutes.mistakeList);
    expect(
      h.container.read(mistakeFilterProvider).knowledgePointId,
      'm8a-fraction',
    );
    await h.finish();
  });

  testWidgets('「下一步」练知识点：卡片进到练习的做题页', (tester) async {
    final h = await open(tester);
    await tester.tap(find.text('为什么负负得正？'));
    await h.settle(40);
    await tester.tap(tile('C'));
    await h.settle(40);
    // 规律题：(-1)×(-2)=2
    await tester.enterText(find.byType(EditableText), '2');
    await tester.testTextInput.receiveAction(TextInputAction.send);
    await h.settle(40);

    expect(find.textContaining('练「'), findsOneWidget);
    await tester.tap(find.text('去练一组'));
    await h.settle(40);
    expect(h.location, AppRoutes.practiceSession);
    await h.finish();
  });

  testWidgets('转讲题：固定的一句 + 「开始讲题」，点进去是新的一次讲题', (tester) async {
    final h = await open(tester);
    await ask(tester, h, '3x+5=20 怎么解？');

    expect(find.textContaining('我们用讲题一步一步做'), findsOneWidget);
    await tester.tap(find.text('开始讲题'));
    await h.settle(40);
    expect(h.location, startsWith('/home/tutor/'));
    await h.finish();
  });

  testWidgets('「第 5 题怎么做」：请他拍下来', (tester) async {
    final h = await open(tester);
    await ask(tester, h, '第 5 题怎么做？');

    expect(find.textContaining('把它拍下来'), findsOneWidget);
    await tester.tap(find.text('去拍题'));
    await h.settle(20);
    expect(h.location, AppRoutes.capture);
    await h.finish();
  });

  testWidgets('会话收住后：输入区换成新的提问框；顶栏「问新问题」回到说明和示例', (tester) async {
    final h = await open(tester);
    await tester.tap(find.text('分式方程总出错怎么办？'));
    await h.settle(40);
    await tester.tap(tile('A'));
    await h.settle(40);
    // 这一轮 AI 给了「下一步」；再跟一句，脚本收住（phase 变成 completed）
    await ask(tester, h, '我懂了');

    expect(find.text('想问什么，写在这里'), findsOneWidget, reason: '收住后输入区换成新的提问框');
    await tester.tap(find.text('问新问题'));
    await h.settle(10);
    expect(find.text('为什么负负得正？'), findsOneWidget);
    await h.finish();
  });

  testWidgets('首页提问拆成独立卡后仍一屏展示，卡内不重复放行动胶囊', (tester) async {
    final h = AppHarness(tester);
    await h.start();
    await h.settle(20);
    expect(find.byType(HubActionPill), findsNothing);
    expect(tester.takeException(), isNull);
    await h.finish();
  });
}
