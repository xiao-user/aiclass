import 'dart:async';

import 'package:aiclass_pad/app/router/app_routes.dart';
import 'package:aiclass_pad/design_system/design_system.dart';
import 'package:aiclass_pad/features/tutor/data/tutor_providers.dart';
import 'package:aiclass_pad/features/tutor/domain/tutor_block.dart';
import 'package:aiclass_pad/features/tutor/domain/tutor_protocol.dart';
import 'package:aiclass_pad/features/tutor/domain/tutor_repositories.dart';
import 'package:aiclass_pad/features/tutor/domain/tutor_session.dart';
import 'package:aiclass_pad/shared/domain/enums.dart';
import 'package:aiclass_pad/shared/domain/problem.dart';
import 'package:aiclass_pad/shared/ink/ink_controller.dart';
import 'package:aiclass_pad/shared/ink/ink_models.dart';
import 'package:aiclass_pad/shared/ink/ink_reading.dart';
import 'package:aiclass_pad/shared/ink/scratchpad_layer.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/app_harness.dart';
import '../../support/fake_ink_reader.dart';
import '../../support/pad_actions.dart';

class _QuietTutor implements TutorRepository {
  @override
  Stream<TutorEvent> explainProblem({
    required String sessionId,
    required Problem problem,
    required TutorContext context,
  }) => sendInput(
    sessionId: sessionId,
    input: const StudentInput.command(command: TutorCommand.showExplanation),
  );

  final inputs = <StudentInput>[];
  final events = StreamController<TutorEvent>.broadcast();

  @override
  Stream<TutorEvent> startSession({
    required String sessionId,
    required Problem problem,
    required TutorContext context,
  }) => events.stream;

  @override
  Stream<TutorEvent> sendInput({
    required String sessionId,
    required StudentInput input,
    String? eventId,
  }) {
    inputs.add(input);
    return events.stream;
  }

  @override
  Future<void> restore({
    required String sessionId,
    required Problem problem,
    required TutorContext context,
    required List<StudentInput> history,
    List<TutorConversationMessage> conversation = const [],
  }) async {}

  @override
  Future<void> cancel(String sessionId) async {}

  @override
  Future<void> prepare({
    required Problem problem,
    required Grade grade,
    TutorContext? context,
  }) async {}
}

/// 讲题页里的草稿纸识别（docs/product/features/tutor.md「草稿纸识别」）：文字放进输入框，
/// 学生看过再发；发出去和手打的一样；讲完以后没有输入框也就没有「识别」。
void main() {
  late FakeInkReader reader;
  late _QuietTutor tutor;

  setUp(() {
    reader = FakeInkReader(text: '\$2x+3=7\$\n\$2x=4\$\n\$x=2\$');
    tutor = _QuietTutor();
  });

  Future<AppHarness> open(
    WidgetTester tester, {
    required Size size,
    bool finished = false,
  }) async {
    final h = AppHarness(tester);
    await h.start(
      size: size,
      overrides: [
        tutorRepositoryProvider.overrideWithValue(tutor),
        inkReaderProvider.overrideWithValue(reader),
      ],
    );
    final repository = h.container.read(tutorSessionRepositoryProvider);
    final session = await tester.runAsync(() async {
      final created = await repository.create(
        const Problem(id: 'scratch-read', stem: '解方程 2x+3=7'),
      );
      final waiting = created.copyWith(
        turns: const [
          TutorTurn(
            id: 'question',
            role: TurnRole.tutor,
            blocks: [
              TutorBlock.question(id: 'q', markdown: '先把 3 移到右边，写下这一步。'),
            ],
          ),
        ],
        awaiting: const AwaitingInput(kind: AwaitingKind.text),
        phase: finished ? TutorPhase.completed : created.phase,
        outcome: finished
            ? const SessionOutcome(
                solved: true,
                hintsUsed: 0,
                maxHintLevel: 0,
                wrongAttempts: 0,
              )
            : null,
      );
      await repository.save(waiting);
      return waiting;
    });
    h.go(AppRoutes.tutor(session!.id));
    await h.settle(24);
    return h;
  }

  InkController pad(WidgetTester tester) =>
      tester.widget<ScratchpadLayer>(find.byType(ScratchpadLayer)).controller!;

  Future<void> openAndWrite(AppHarness h) async {
    await h.tester.tap(find.byType(AppFab));
    await h.settle(10);
    pad(h.tester).commitStroke('s1', [
      const InkPoint(100, 100, 0.5),
      const InkPoint(260, 100, 0.5),
    ]);
    await h.tester.pump();
  }

  String inputText(WidgetTester tester) => tester
      .widget<EditableText>(find.byType(EditableText).last)
      .controller
      .text;

  for (final size in [const Size(1180, 820), const Size(834, 1194)]) {
    testWidgets('$size：「识别」把全部行连成一行放进输入框，草稿纸收起；点发送才发出去，和手打的一样', (tester) async {
      final h = await open(tester, size: size);
      await openAndWrite(h);
      expect(padAction('识别'), findsOneWidget);

      await tester.tap(padAction('识别'));
      await h.settle(10);

      expect(reader.requests, hasLength(1));
      expect(find.byType(AppFloatingPanel), findsNothing);
      expect(inputText(tester), '2x+3=7；2x=4；x=2');
      expect(find.text('已写进输入框，核对后再发送'), findsOneWidget);
      expect(tutor.inputs, isEmpty, reason: '识别不会替学生发送');

      // 学生看过，点发送按钮，走原来的路
      await tester.tap(
        find.byWidgetPredicate((w) => w is AppTutorComposerButton && w.primary),
      );
      await h.settle(10);
      expect(tutor.inputs, [const StudentInput.text(text: '2x+3=7；2x=4；x=2')]);
      expect(inputText(tester), isEmpty, reason: '发出去以后输入框清空');
      await h.finish();
    });
  }

  testWidgets('学生改过输入框里的字再发，发的是改过的', (tester) async {
    final h = await open(tester, size: const Size(1180, 820));
    await openAndWrite(h);
    await tester.tap(padAction('识别'));
    await h.settle(10);

    await tester.enterText(find.byType(EditableText).last, 'x=2');
    await tester.testTextInput.receiveAction(TextInputAction.send);
    await h.settle(10);
    expect(tutor.inputs, [const StudentInput.text(text: 'x=2')]);
    await h.finish();
  });

  testWidgets('没认出来：输入框不动，草稿纸还开着', (tester) async {
    reader.answer = null;
    final h = await open(tester, size: const Size(1180, 820));
    await tester.enterText(find.byType(EditableText).last, '先打了一半');
    await openAndWrite(h);
    await tester.tap(padAction('识别'));
    await h.settle(10);

    expect(find.text('没认出来，字写大一点、清楚一点再试一次'), findsOneWidget);
    expect(find.byType(AppFloatingPanel), findsOneWidget);
    // 横屏草稿纸盖着输入区：收起后看，原来的字还在
    await tester.tap(find.text('收起'));
    await h.settle(10);
    expect(inputText(tester), '先打了一半');
    await h.finish();
  });

  testWidgets('讲完了没有输入框：草稿纸里没有「识别」', (tester) async {
    final h = await open(tester, size: const Size(1180, 820), finished: true);
    await tester.tap(find.bySemanticsLabel('拖动调整讲题结束面板高度'));
    await h.settle(6);
    await tester.tap(find.byType(AppFab));
    await h.settle(10);
    expect(find.byType(AppFloatingPanel), findsOneWidget);
    expect(padAction('识别'), findsNothing);
    expect(find.byType(AppToolTray), findsOneWidget);
    await h.finish();
  });
}
