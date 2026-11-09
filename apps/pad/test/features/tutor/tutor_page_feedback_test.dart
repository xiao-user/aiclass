import 'dart:async';

import 'package:aiclass_pad/app/router/app_routes.dart';
import 'package:aiclass_pad/design_system/design_system.dart';
import 'package:aiclass_pad/features/learning/learning.dart';
import 'package:aiclass_pad/features/tutor/data/tutor_providers.dart';
import 'package:aiclass_pad/features/tutor/domain/tutor_block.dart';
import 'package:aiclass_pad/features/tutor/domain/tutor_protocol.dart';
import 'package:aiclass_pad/features/tutor/domain/tutor_repositories.dart';
import 'package:aiclass_pad/features/tutor/domain/tutor_session.dart';
import 'package:aiclass_pad/shared/domain/enums.dart';
import 'package:aiclass_pad/shared/domain/problem.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/app_harness.dart';

/// 由测试手动推送事件的讲题服务（和 tutor_controller_test 里的一样）。
class _ScriptedTutor implements TutorRepository {
  @override
  Stream<TutorEvent> explainProblem({
    required String sessionId,
    required Problem problem,
    required TutorContext context,
  }) => sendInput(
    sessionId: sessionId,
    input: const StudentInput.command(command: TutorCommand.showExplanation),
  );

  var events = StreamController<TutorEvent>();

  Stream<TutorEvent> _next() =>
      (events = StreamController<TutorEvent>()).stream;

  @override
  Stream<TutorEvent> startSession({
    required String sessionId,
    required Problem problem,
    required TutorContext context,
  }) => _next();

  @override
  Stream<TutorEvent> sendInput({
    required String sessionId,
    required StudentInput input,
    String? eventId,
  }) => _next();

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

void main() {
  Future<(AppHarness, _ScriptedTutor)> open(
    WidgetTester tester, {
    List<String> kps = const [],
  }) async {
    final tutor = _ScriptedTutor();
    final h = AppHarness(tester);
    await h.start(
      overrides: [tutorRepositoryProvider.overrideWithValue(tutor)],
    );
    final session = await tester.runAsync(
      () => h.container
          .read(tutorSessionRepositoryProvider)
          .create(Problem(id: 'p1', stem: '一道题', knowledgePointIds: kps)),
    );
    h.go(AppRoutes.tutor(session!.id));
    await h.settle(10);
    return (h, tutor);
  }

  void pushBlock(_ScriptedTutor tutor, TutorBlock block, {String turn = 't1'}) {
    tutor.events
      ..add(TutorEvent.turnStarted(turnId: turn))
      ..add(TutorEvent.blockCompleted(turnId: turn, block: block))
      ..add(
        TutorEvent.turnCompleted(
          turnId: turn,
          phase: TutorPhase.solve,
          awaiting: const AwaitingInput(kind: AwaitingKind.text),
          hint: const HintState(),
        ),
      );
  }

  testWidgets('顶栏是步骤条：一开始是"理解题意"，跟着 AI 报告的阶段走', (tester) async {
    final (h, tutor) = await open(tester);
    expect(find.text('理解题意'), findsOneWidget);
    expect(find.byType(SegmentedProgress), findsOneWidget);

    pushBlock(tutor, const TutorBlock.text(id: 'b0', markdown: '先读题。'));
    await h.settle(10); // pushBlock 报告的阶段是 solve
    expect(find.text('分步做'), findsOneWidget);
    expect(find.text('理解题意'), findsNothing);
    await h.finish();
  });

  testWidgets('提示出现："叮"一声；普通的讲解和读题时是安静的', (tester) async {
    final (h, tutor) = await open(tester);
    h.feedback.player.played.clear();

    pushBlock(tutor, const TutorBlock.text(id: 'b0', markdown: '先读题。'));
    await h.settle(10);
    expect(h.feedback.player.sounds, isEmpty);

    h.feedback.advance(const Duration(seconds: 2));
    pushBlock(
      tutor,
      const TutorBlock.hint(id: 'b1', level: 1, markdown: '想想单位。'),
      turn: 't2',
    );
    await h.settle(10);
    expect(h.feedback.player.sounds, [AppSound.hint]);
    await h.finish();
  });

  testWidgets('作答被判出对错：对是答对的声音，错是轻的那一声；老师的话和旧的反馈卡片都不响', (tester) async {
    final (h, tutor) = await open(tester);
    h.feedback.player.played.clear();

    // 2026-11-05 起对 / 错的声音跟着对错标记（verdict 块）响，不再跟着反馈卡片
    pushBlock(
      tutor,
      const TutorBlock.verdict(id: 'v1', verdict: AnswerVerdict.incorrect),
    );
    await h.settle(10);
    expect(h.feedback.player.sounds, [AppSound.wrong]);

    h.feedback.advance(const Duration(seconds: 2));
    pushBlock(
      tutor,
      const TutorBlock.text(id: 't2b', markdown: '再算一遍：八折是按标价算的。'),
      turn: 't2',
    );
    pushBlock(
      tutor,
      const TutorBlock.feedback(
        id: 'f2',
        tone: FeedbackTone.positive,
        markdown: '旧会话里的卡片。',
      ),
      turn: 't2',
    );
    await h.settle(10);
    expect(h.feedback.player.sounds, [AppSound.wrong]);

    h.feedback.advance(const Duration(seconds: 2));
    pushBlock(
      tutor,
      const TutorBlock.verdict(id: 'v3', verdict: AnswerVerdict.correct),
      turn: 't3',
    );
    await h.settle(10);
    expect(h.feedback.player.sounds, [AppSound.wrong, AppSound.correct]);
    await h.finish();
  });

  testWidgets('讲完并且做出来了：完成的一声；没做出来：不响', (tester) async {
    final (h, tutor) = await open(tester);
    h.feedback.player.played.clear();

    tutor.events
      ..add(const TutorEvent.turnStarted(turnId: 't1'))
      ..add(
        const TutorEvent.turnCompleted(
          turnId: 't1',
          phase: TutorPhase.completed,
          awaiting: AwaitingInput(),
          hint: HintState(),
          outcome: SessionOutcome(
            solved: false,
            hintsUsed: 4,
            maxHintLevel: 4,
            wrongAttempts: 3,
          ),
        ),
      );
    await h.settle(10);
    expect(h.feedback.player.sounds, isNot(contains(AppSound.complete)));
    expect(find.text('内容由AI生成'), findsOneWidget);
    await h.finish();

    final (h2, tutor2) = await open(tester);
    h2.feedback.player.played.clear();
    tutor2.events
      ..add(const TutorEvent.turnStarted(turnId: 't1'))
      ..add(
        const TutorEvent.turnCompleted(
          turnId: 't1',
          phase: TutorPhase.completed,
          awaiting: AwaitingInput(),
          hint: HintState(),
          outcome: SessionOutcome(
            solved: true,
            independenceEligible: true,
            hintsUsed: 0,
            maxHintLevel: 0,
            wrongAttempts: 0,
          ),
        ),
      );
    await h2.settle(10);
    expect(h2.feedback.player.sounds, contains(AppSound.complete));
    expect(find.text('内容由AI生成'), findsOneWidget);
    await h2.finish();
  });

  group('讲题的结果也是学情的证据', () {
    Future<LearningSnapshot> finishWith(
      WidgetTester tester,
      SessionOutcome outcome,
    ) async {
      final (h, tutor) = await open(tester, kps: ['m7a-linear-eq']);
      tutor.events
        ..add(const TutorEvent.turnStarted(turnId: 't1'))
        ..add(
          TutorEvent.turnCompleted(
            turnId: 't1',
            phase: TutorPhase.completed,
            awaiting: const AwaitingInput(),
            hint: const HintState(),
            outcome: outcome,
          ),
        );
      await h.settle(20);
      final snapshot = await tester.runAsync(
        () async =>
            (await h.container.read(learningServiceProvider.future)).snapshot(),
      );
      await h.finish();
      return snapshot!;
    }

    testWidgets('一个提示都没用就做出来：掌握度上升', (tester) async {
      final snapshot = await finishWith(
        tester,
        const SessionOutcome(
          solved: true,
          independenceEligible: true,
          hintsUsed: 0,
          maxHintLevel: 0,
          wrongAttempts: 0,
        ),
      );
      expect(snapshot.hasEvidence('m7a-linear-eq'), isTrue);
      // 八年级学生的七年级知识点，先验约 69%
      expect(snapshot.masteryOf('m7a-linear-eq')!, greaterThan(0.69));
    });

    testWidgets('没讲出来：掌握度下降，也会留下记录', (tester) async {
      final snapshot = await finishWith(
        tester,
        const SessionOutcome(
          solved: false,
          hintsUsed: 4,
          maxHintLevel: 4,
          wrongAttempts: 3,
        ),
      );
      expect(snapshot.masteryOf('m7a-linear-eq')!, lessThan(0.69));
    });

    testWidgets('题目没有知识点：只讲题，不记学情', (tester) async {
      final (h, tutor) = await open(tester);
      tutor.events
        ..add(const TutorEvent.turnStarted(turnId: 't1'))
        ..add(
          const TutorEvent.turnCompleted(
            turnId: 't1',
            phase: TutorPhase.completed,
            awaiting: AwaitingInput(),
            hint: HintState(),
            outcome: SessionOutcome(
              solved: true,
              independenceEligible: true,
              hintsUsed: 0,
              maxHintLevel: 0,
              wrongAttempts: 0,
            ),
          ),
        );
      await h.settle(20);
      final snapshot = await tester.runAsync(
        () async =>
            (await h.container.read(learningServiceProvider.future)).snapshot(),
      );
      expect(snapshot!.isEmpty, isTrue);
      await h.finish();
    });
  });
}
