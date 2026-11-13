import 'package:aiclass_pad/app/router/app_routes.dart';
import 'package:aiclass_pad/core/utils/clock.dart';
import 'package:aiclass_pad/design_system/design_system.dart';
import 'package:aiclass_pad/features/tutor/data/mock/mock_tutor_engine.dart';
import 'package:aiclass_pad/features/tutor/data/mock/mock_tutor_repository.dart';
import 'package:aiclass_pad/features/tutor/data/tutor_providers.dart';
import 'package:aiclass_pad/features/tutor/domain/tutor_protocol.dart';
import 'package:aiclass_pad/features/tutor/presentation/explain_controller.dart';
import 'package:aiclass_pad/features/tutor/presentation/tutor_controller.dart';
import 'package:aiclass_pad/features/tutor/presentation/widgets/session_complete_card.dart';
import 'package:aiclass_pad/shared/domain/problem.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../design_system/design_harness.dart' show shapeOf;
import '../../helpers.dart';
import '../../support/app_harness.dart';

/// 题目旁即可看板书；一对一结束卡不再承载入口。
void main() {
  Future<(AppHarness, String)> finishedDiscount(
    WidgetTester tester, {
    List<StudentInput> inputs = const [
      StudentInput.number(value: '96'),
      StudentInput.choice(key: 'a'),
      StudentInput.number(value: '120'),
      StudentInput.number(value: '200'),
    ],
    Size size = const Size(1180, 820),
  }) async {
    final demo = loadDemoContent();
    final h = AppHarness(tester);
    await h.start(
      size: size,
      overrides: [
        tutorRepositoryProvider.overrideWithValue(
          MockTutorRepository(
            loadDemo: () async => demo,
            clock: const Clock(),
            timing: MockTiming.instant,
          ),
        ),
      ],
    );
    final session = await tester.runAsync(
      () => h.container
          .read(tutorSessionRepositoryProvider)
          .create(demo.byId('demo-discount')!.problem),
    );
    final id = session!.id;
    h.go(AppRoutes.tutor(id));
    await h.settle(20);
    final controller = h.container.read(tutorControllerProvider(id).notifier);
    for (final input in inputs) {
      controller.send(input, displayText: '');
      await h.settle(12);
    }
    return (h, id);
  }

  testWidgets('一题未答时题目旁即可看板书，返回后仍等待原来的作答', (tester) async {
    final (h, id) = await finishedDiscount(tester, inputs: []);
    final before = h.container.read(tutorControllerProvider(id)).session!;
    expect(before.outcome, isNull);
    expect(find.byType(SessionCompleteCard), findsNothing);
    await tester.tap(find.text('看板书讲解'));
    await h.settle(20);
    final board = h.container.read(explainControllerProvider(id));
    expect(board.beats, isNotEmpty);
    expect(board.complete, isTrue);
    final after = h.container.read(tutorControllerProvider(id)).session!;
    expect(after.turns, before.turns);
    expect(after.outcome, isNull);
    expect(tester.takeException(), isNull);
    await h.finish();
  });

  testWidgets('结束卡上带语气的标签（独立完成、已加入复习）用语气的淡底', (tester) async {
    final (h, _) = await finishedDiscount(tester);
    final chips = find.descendant(
      of: find.byType(SessionCompleteCard),
      matching: find.byType(TagChip),
    );
    var checked = 0;
    for (var i = 0; i < chips.evaluate().length; i++) {
      final chip = tester.widget<TagChip>(chips.at(i));
      if (chip.tone == AppTone.neutral) continue;
      final tone = tester.element(chips.at(i)).tone(chip.tone);
      expect(chip.subtle, isTrue, reason: chip.label);
      expect(
        shapeOf(tester, chips.at(i)).color,
        tone.subtle,
        reason: chip.label,
      );
      checked++;
    }
    expect(checked, greaterThan(0), reason: '这一轮独立完成，应有一个带语气的标签');
    await h.finish();
  });

  testWidgets('题目旁的入口可打开板书，结束卡没有重复入口，讲题对话不变', (tester) async {
    final (h, id) = await finishedDiscount(tester);
    final before = h.container
        .read(tutorControllerProvider(id))
        .session!
        .turns
        .length;
    expect(find.byType(SessionCompleteCard), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(SessionCompleteCard),
        matching: find.text('看板书讲解'),
      ),
      findsNothing,
    );
    expect(find.text('看板书讲解'), findsOneWidget);

    await tester.tap(find.text('看板书讲解'));
    await h.settle(20);
    expect(h.location, AppRoutes.explain(id));
    expect(find.text('思路分析'), findsOneWidget);
    // 原题是独立的一栏；第一拍讲已知条件时，在题目的原话上标出来（不再抄到板上）。
    expect(
      find.byKey(const ValueKey('explain-problem-scroll')),
      findsOneWidget,
    );
    expect(_markedQuotes(tester), contains('进价为 80 元'));
    expect(find.byKey(const ValueKey('explain-board-scroll')), findsOneWidget);
    final view = h.container.read(explainControllerProvider(id));
    expect(view.complete, isTrue);
    expect(view.beats.length, greaterThan(3));
    expect(view.beats.last.say, '所以，标价是 120 元。');

    expect(
      h.container.read(tutorControllerProvider(id)).session!.turns.length,
      before,
      reason: '看板书不是讲题里的一次输入，不进对话',
    );
    expect(tester.takeException(), isNull);
    await h.finish();
  });

  testWidgets('没有完整解法时题目入口仍可用，点击后如实显示暂未准备好', (tester) async {
    final demo = loadDemoContent();
    final h = AppHarness(tester);
    await h.start(
      overrides: [
        tutorRepositoryProvider.overrideWithValue(
          MockTutorRepository(
            loadDemo: () async => demo,
            clock: const Clock(),
            timing: MockTiming.instant,
          ),
        ),
      ],
    );
    final session = await tester.runAsync(
      () => h.container
          .read(tutorSessionRepositoryProvider)
          .create(const Problem(id: 'photo-1', stem: '一道拍下来的题')),
    );
    h.go(AppRoutes.tutor(session!.id));
    await h.settle(20);
    h.container
        .read(tutorControllerProvider(session.id).notifier)
        .send(const StudentInput.text(text: '随便说一句'), displayText: '');
    await h.settle(12);
    expect(find.byType(SessionCompleteCard), findsOneWidget);
    expect(find.text('看板书讲解'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(SessionCompleteCard),
        matching: find.text('看板书讲解'),
      ),
      findsNothing,
    );
    expect(find.text('回到首页'), findsOneWidget);
    await tester.tap(find.text('看板书讲解'));
    await h.settle(20);
    expect(find.text('这道题的完整讲解暂时没准备好。'), findsOneWidget);
    await h.finish();
  });

  testWidgets('一直播到底：结论卡写上并圈起来，最后是「看完了」和「再看一遍」', (tester) async {
    final (h, id) = await finishedDiscount(tester);
    await tester.tap(find.text('看板书讲解'));
    await h.settle(20);

    final beats = h.container.read(explainControllerProvider(id)).beats;
    // 每个字 0.1 秒，每拍后停 0.4 秒；一帧最多推进 0.1 秒
    final chars = beats.fold<int>(0, (sum, b) => sum + b.say.runes.length);
    final steps = ((chars * 100 + beats.length * 400) / 100).ceil() + 30;
    for (var i = 0; i < steps; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('看完了'), findsOneWidget);
    expect(
      find.byWidgetPredicate(
        (w) => w is AppIconButton && w.tooltip == '再看一遍',
      ),
      findsOneWidget,
    );
    expect(find.text('结论'), findsOneWidget);
    final last = tester
        .widgetList<AppBoardLine>(find.byType(AppBoardLine))
        .last;
    expect(last.content, '标价是 120 元');
    expect(last.circled, isTrue);
    expect(tester.takeException(), isNull);
    await h.finish();
  });

  testWidgets('窄屏题目旁可看板书，结束后的主操作保留', (tester) async {
    final (h, id) = await finishedDiscount(
      tester,
      size: const Size(390, 844),
      inputs: [
        for (var i = 0; i < 5; i++) const StudentInput.number(value: '1'),
        const StudentInput.choice(key: 'stop'),
      ],
    );
    expect(
      h.container.read(tutorControllerProvider(id)).session!.outcome!.solved,
      isFalse,
    );
    expect(find.text('看板书讲解'), findsOneWidget);
    expect(find.text('回到首页'), findsOneWidget);
    expect(find.text('再拍一道'), findsOneWidget);
    await tester.ensureVisible(find.text('看板书讲解'));
    await tester.tap(find.text('看板书讲解'));
    await h.settle(20);
    expect(h.location, AppRoutes.explain(id));
    expect(find.byKey(const ValueKey('explain-stacked')), findsOneWidget);
    expect(_markedQuotes(tester), contains('进价为 80 元'));
    expect(tester.takeException(), isNull);
    await h.finish();
  });
}

/// 题目上正亮着的原话（板书讲解的题目协同标注）。
List<String> _markedQuotes(WidgetTester tester) => [
  for (final text in tester.widgetList<AppMarkedText>(
    find.byType(AppMarkedText),
  ))
    for (final mark in text.marks) text.source.substring(mark.start, mark.end),
];
