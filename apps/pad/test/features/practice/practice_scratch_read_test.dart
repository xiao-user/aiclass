import 'package:aiclass_pad/app/router/app_routes.dart';
import 'package:aiclass_pad/design_system/design_system.dart';
import 'package:aiclass_pad/features/practice/data/mock/mock_practice_bank.dart';
import 'package:aiclass_pad/features/practice/presentation/practice_flow_controller.dart';
import 'package:aiclass_pad/features/tutor/data/tutor_providers.dart';
import 'package:aiclass_pad/shared/domain/enums.dart';
import 'package:aiclass_pad/shared/ink/ink_controller.dart';
import 'package:aiclass_pad/shared/ink/ink_models.dart';
import 'package:aiclass_pad/shared/ink/ink_reading.dart';
import 'package:aiclass_pad/shared/ink/scratchpad_layer.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/app_harness.dart';
import '../../support/fake_ink_reader.dart';
import '../../support/pad_actions.dart';

/// 练习里的草稿纸识别和「带去讲题」（docs/product/features/practice.md、tutor.md「草稿纸识别」）。
void main() {
  late FakeInkReader reader;

  setUp(() => reader = FakeInkReader());

  Future<AppHarness> startSession(WidgetTester tester) async {
    final h = AppHarness(tester);
    await h.start(overrides: [inkReaderProvider.overrideWithValue(reader)]);
    h.go(AppRoutes.practice);
    await h.settle(20);
    await tester.tap(find.byType(HubHeroBlock).first);
    await h.settle(30);
    return h;
  }

  FlowActive flowOf(AppHarness h) =>
      h.container.read(practiceFlowProvider) as FlowActive;

  bool isChoice(AppHarness h) {
    final id = flowOf(h).planned.id;
    return mockBank.firstWhere((e) => e.id == id).type == ProblemType.choice;
  }

  InkController pad(WidgetTester tester) =>
      tester.widget<ScratchpadLayer>(find.byType(ScratchpadLayer)).controller!;

  /// 打开草稿纸，写一笔。
  Future<void> openAndWrite(AppHarness h) async {
    await h.tester.tap(find.byType(AppFab));
    await h.settle(10);
    pad(h.tester).commitStroke('s${DateTime.now().microsecondsSinceEpoch}', [
      const InkPoint(100, 100, 0.5),
      const InkPoint(260, 100, 0.5),
    ]);
    await h.tester.pump();
  }

  Future<void> collapse(AppHarness h) async {
    await h.tester.tap(find.text('收起'));
    await h.settle(10);
  }

  /// 作答当前这一题（用标准答案）并点「检查」，再点「继续」到下一题。
  Future<void> answerAndContinue(AppHarness h) async {
    final entry = mockBank.firstWhere((e) => e.id == flowOf(h).planned.id);
    if (entry.type == ProblemType.choice) {
      await h.tester.tap(find.text(entry.answer.toUpperCase()));
    } else {
      await h.tester.enterText(find.byType(EditableText).first, entry.answer);
    }
    await h.settle(4);
    await h.tester.tap(find.text('检查'));
    await h.settle(10);
    await h.tester.tap(find.text('继续'));
    await h.settle(20);
  }

  Finder readButton() => padAction('识别');

  testWidgets('填空 / 解答题：「识别」把草稿的最后一行放进作答框，「检查」亮起，学生点了才判分', (tester) async {
    reader.answer = InkReading('解：\$2x=4\$\n\$x=\\frac{1}{2}\$。');
    final h = await startSession(tester);
    // 往后做，直到遇到一道要打字的题
    for (var i = 0; i < flowOf(h).total && isChoice(h); i++) {
      await answerAndContinue(h);
    }
    expect(isChoice(h), isFalse, reason: '模拟题库的一组里有要打字的题');
    final before = flowOf(h);
    expect(before.canSubmit, isFalse);

    await openAndWrite(h);
    expect(readButton(), findsOneWidget);
    await tester.tap(readButton());
    await h.settle(10);

    // 只上传了一次，是点「识别」才传的
    expect(reader.requests, hasLength(1));
    // 草稿纸收起，作答框里是最后一行（句末的标点去掉、LaTeX 化成键盘写法）
    expect(find.byType(AppFloatingPanel), findsNothing);
    final field = tester.widget<EditableText>(find.byType(EditableText).first);
    expect(field.controller.text, 'x=1/2');
    expect(find.text('已把最后一行写进答案，核对后点「检查」'), findsOneWidget);
    // 和键盘输入走同一条路：「检查」可点；但还没有判分
    final after = flowOf(h);
    expect(after.draft?.value, 'x=1/2');
    expect(after.canSubmit, isTrue);
    expect(after.phase, QuestionPhase.answering);
    expect(find.text('答对了'), findsNothing);
    expect(find.text('还差一点'), findsNothing);
    await h.finish();
  });

  testWidgets('再识别一次：替换作答框里的字，不叠加', (tester) async {
    final h = await startSession(tester);
    for (var i = 0; i < flowOf(h).total && isChoice(h); i++) {
      await answerAndContinue(h);
    }
    await tester.enterText(find.byType(EditableText).first, '先随便打一点');
    await h.settle(4);

    await openAndWrite(h);
    await tester.tap(readButton());
    await h.settle(10);
    expect(
      tester
          .widget<EditableText>(find.byType(EditableText).first)
          .controller
          .text,
      'x=2',
    );

    reader.answer = InkReading('\$-5\$');
    await tester.tap(find.byType(AppFab));
    await h.settle(10);
    await tester.tap(readButton());
    await h.settle(10);
    expect(
      tester
          .widget<EditableText>(find.byType(EditableText).first)
          .controller
          .text,
      '-5',
    );
    expect(flowOf(h).draft?.value, '-5');
    await h.finish();
  });

  testWidgets('选择题没有作答框，不出现「识别」；打字题作答中有，判分后作答框锁定也没有', (tester) async {
    final h = await startSession(tester);
    var sawChoice = false;
    var sawText = false;
    for (var i = 0; i < flowOf(h).total; i++) {
      await h.tester.tap(find.byType(AppFab));
      await h.settle(10);
      if (isChoice(h)) {
        sawChoice = true;
        expect(padAction('识别'), findsNothing, reason: '选择题第 ${i + 1} 题');
      } else {
        sawText = true;
        expect(readButton(), findsOneWidget, reason: '打字题第 ${i + 1} 题');
      }
      await collapse(h);

      // 判分之后作答框锁定：翻开草稿纸也没有「识别」
      final entry = mockBank.firstWhere((e) => e.id == flowOf(h).planned.id);
      if (entry.type == ProblemType.choice) {
        await tester.tap(find.text(entry.answer.toUpperCase()));
      } else {
        await tester.enterText(find.byType(EditableText).first, entry.answer);
      }
      await h.settle(4);
      await tester.tap(find.text('检查'));
      await h.settle(10);
      await tester.tap(find.byType(AppFab));
      await h.settle(10);
      expect(padAction('识别'), findsNothing, reason: '判分后第 ${i + 1} 题');
      await collapse(h);
      // 最后一题的按钮是「看小结」
      final last = find.text('继续').evaluate().isEmpty;
      await tester.tap(last ? find.text('看小结') : find.text('继续'));
      await h.settle(20);
      if (last) break;
    }
    expect(sawChoice && sawText, isTrue, reason: '一组里两种题都见过才算数');
    expect(reader.requests, isEmpty, reason: '没点「识别」就没有上传');
    await h.finish();
  });

  testWidgets('没认出来：作答框不动，「检查」仍不可点', (tester) async {
    reader.answer = null;
    final h = await startSession(tester);
    for (var i = 0; i < flowOf(h).total && isChoice(h); i++) {
      await answerAndContinue(h);
    }
    await openAndWrite(h);
    await tester.tap(readButton());
    await h.settle(10);

    expect(find.text('没认出来，字写大一点、清楚一点再试一次'), findsOneWidget);
    expect(find.byType(AppFloatingPanel), findsOneWidget, reason: '草稿纸没有收起');
    expect(
      tester
          .widget<EditableText>(find.byType(EditableText).first)
          .controller
          .text,
      isEmpty,
    );
    expect(flowOf(h).canSubmit, isFalse);
    await h.finish();
  });

  testWidgets('答错后「AI 带我做这题」：练习里写的草稿一起带去讲题页', (tester) async {
    final h = await startSession(tester);
    await openAndWrite(h);
    final written = pad(tester).strokes.single;
    await collapse(h);

    final entry = mockBank.firstWhere((e) => e.id == flowOf(h).planned.id);
    if (entry.type == ProblemType.choice) {
      final wrong = ['a', 'b', 'c', 'd'].firstWhere((k) => k != entry.answer);
      await tester.tap(find.text(wrong.toUpperCase()));
    } else {
      await tester.enterText(find.byType(EditableText).first, '99999');
    }
    await h.settle(4);
    await tester.tap(find.text('检查'));
    await h.settle(10);
    await tester.tap(find.text('AI 带我做这题'));
    await h.settle(30);

    final repository = h.container.read(tutorSessionRepositoryProvider);
    final sessions = (await tester.runAsync(
      () => repository.startedSince(DateTime(2000)),
    ))!;
    final session = sessions.singleWhere((s) => s.fromPractice);
    expect(h.location, AppRoutes.tutor(session.id));
    final carried = (await tester.runAsync(
      () => repository.loadScratch(session.id),
    ))!;
    expect(carried, hasLength(1));
    expect(carried.single.id, written.id);
    expect(carried.single.points, hasLength(written.points.length));

    // 讲题页的草稿纸一打开就是这些笔迹
    await tester.tap(find.byType(AppFab));
    await h.settle(10);
    expect(pad(tester).strokes, hasLength(1));
    await h.finish();
  });

  testWidgets('没写过草稿就进讲题：讲题页的草稿纸是空的', (tester) async {
    final h = await startSession(tester);
    final entry = mockBank.firstWhere((e) => e.id == flowOf(h).planned.id);
    if (entry.type == ProblemType.choice) {
      final wrong = ['a', 'b', 'c', 'd'].firstWhere((k) => k != entry.answer);
      await tester.tap(find.text(wrong.toUpperCase()));
    } else {
      await tester.enterText(find.byType(EditableText).first, '99999');
    }
    await h.settle(4);
    await tester.tap(find.text('检查'));
    await h.settle(10);
    await tester.tap(find.text('AI 带我做这题'));
    await h.settle(30);

    final repository = h.container.read(tutorSessionRepositoryProvider);
    final sessions = (await tester.runAsync(
      () => repository.startedSince(DateTime(2000)),
    ))!;
    final session = sessions.singleWhere((s) => s.fromPractice);
    final carried = (await tester.runAsync(
      () => repository.loadScratch(session.id),
    ))!;
    expect(carried, isEmpty);
    await h.finish();
  });
}
