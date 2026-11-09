import 'dart:async';

import 'package:aiclass_pad/core/error/app_exception.dart';
import 'package:aiclass_pad/core/storage/app_database.dart';
import 'package:aiclass_pad/core/utils/clock.dart';
import 'package:aiclass_pad/features/learning/learning.dart';
import 'package:aiclass_pad/features/mistakes/mistakes.dart';
import 'package:aiclass_pad/features/tutor/data/local_tutor_session_repository.dart';
import 'package:aiclass_pad/features/tutor/data/tutor_providers.dart';
import 'package:aiclass_pad/features/tutor/domain/tutor_block.dart';
import 'package:aiclass_pad/features/tutor/domain/tutor_protocol.dart';
import 'package:aiclass_pad/features/tutor/domain/tutor_repositories.dart';
import 'package:aiclass_pad/features/tutor/domain/tutor_session.dart';
import 'package:aiclass_pad/features/tutor/presentation/tutor_controller.dart';
import 'package:aiclass_pad/shared/data/profile_repository.dart';
import 'package:aiclass_pad/shared/domain/enums.dart';
import 'package:aiclass_pad/shared/domain/problem.dart';
import 'package:aiclass_pad/shared/domain/student_profile.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../learning/kp_graph_test.dart' show smallGraph;

class _Tutor implements TutorRepository {
  @override
  Stream<TutorEvent> explainProblem({
    required String sessionId,
    required Problem problem,
    required TutorContext context,
  }) => sendInput(
    sessionId: sessionId,
    input: const StudentInput.command(command: TutorCommand.showExplanation),
  );

  final events = StreamController<TutorEvent>.broadcast();
  TutorContext? startedContext;
  TutorContext? restoredContext;
  List<TutorConversationMessage>? restoredConversation;
  bool expired = false;
  @override
  Stream<TutorEvent> startSession({
    required String sessionId,
    required Problem problem,
    required TutorContext context,
  }) {
    startedContext = context;
    return events.stream;
  }

  @override
  Stream<TutorEvent> sendInput({
    required String sessionId,
    required StudentInput input,
    String? eventId,
  }) => events.stream;
  @override
  Future<void> cancel(String sessionId) async {}
  @override
  Future<void> prepare({
    required Problem problem,
    required Grade grade,
    TutorContext? context,
  }) async {}
  @override
  Future<void> restore({
    required String sessionId,
    required Problem problem,
    required TutorContext context,
    required List<StudentInput> history,
    List<TutorConversationMessage> conversation = const [],
  }) async {
    if (expired) throw const ServerException('gone', code: 'session_not_found');
    restoredContext = context;
    restoredConversation = conversation;
  }
}

void main() {
  late ProviderContainer container;
  late LocalTutorSessionRepository sessions;
  late _Tutor tutor;
  final now = DateTime(2026, 10, 15, 12);
  const original = Problem(
    id: 'original',
    stem: '2+3是多少？',
    knowledgePointIds: ['C'],
  );
  const variant = Problem(
    id: 'variant',
    stem: '3+4是多少？',
    knowledgePointIds: ['C'],
  );
  const originalOutcome = SessionOutcome(
    solved: true,
    independenceEligible: true,
    hintsUsed: 0,
    maxHintLevel: 0,
    wrongAttempts: 0,
    finalAnswer: '5',
    knowledgePointIds: ['C'],
  );

  setUp(() async {
    final database = await AppDatabase.inMemory();
    tutor = _Tutor();
    sessions = LocalTutorSessionRepository(database, const Clock());
    container = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(database),
        tutorRepositoryProvider.overrideWithValue(tutor),
        kpGraphProvider.overrideWith((ref) async => smallGraph()),
        initialProfileProvider.overrideWithValue(
          StudentProfile(
            id: 'student',
            nickname: '同学',
            grade: Grade.grade8,
            textbook: TextbookEdition.pep,
            createdAt: now,
          ),
        ),
      ],
      retry: (_, _) => null,
    );
    addTearDown(() async {
      container.dispose();
      await tutor.events.close();
      await database.db.close();
    });
  });

  Future<void> open(TutorSession session) async {
    final sub = container.listen(
      tutorControllerProvider(session.id),
      (_, _) {},
    );
    addTearDown(sub.close);
    await pumpEventQueue(times: 40);
  }

  Future<void> finish(TutorSession session, SessionOutcome outcome) async {
    tutor.events
      ..add(const TutorEvent.turnStarted(turnId: 'finish'))
      ..add(
        TutorEvent.turnCompleted(
          turnId: 'finish',
          phase: TutorPhase.completed,
          awaiting: const AwaitingInput(),
          hint: const HintState(),
          outcome: outcome,
        ),
      );
    await pumpEventQueue(times: 60);
    expect((await sessions.get(session.id))!.completionRecorded, isTrue);
  }

  test(
    'expired lesson restore cannot silently restart or append student inputs',
    () async {
      final session = await sessions.create(original);
      await sessions.save(
        session.copyWith(
          turns: const [TutorTurn(id: 'first', role: TurnRole.tutor)],
        ),
      );
      tutor.expired = true;
      await open(session);
      final provider = tutorControllerProvider(session.id);
      expect(container.read(provider).error, isA<ServerException>());
      final controller = container.read(provider.notifier);
      controller.retry();
      controller.send(const StudentInput.text(text: '继续'), displayText: '继续');
      await pumpEventQueue();
      expect(tutor.startedContext, isNull);
      expect(container.read(provider).session!.turns, hasLength(1));
    },
  );

  test('备课失败只记活动，不更新掌握或自动入本', () async {
    final session = await sessions.create(original);
    await open(session);
    await finish(
      session,
      originalOutcome.copyWith(
        solved: false,
        evidenceEligible: false,
        finalAnswer: null,
      ),
    );
    final repository = container.read(learningRepositoryProvider);
    expect(await repository.loadMastery(), isEmpty);
    final activity = await repository.recordById('tutor:${session.id}');
    expect(activity!.evidenceApplied, isFalse);
    expect(activity.evidenceKind, EvidenceKind.activityOnly);
    expect(await container.read(mistakeRepositoryProvider).getAll(), isEmpty);
  });

  test('变式失败单独入本，原题与变式分别记证据', () async {
    final session = await sessions.create(original);
    await open(session);
    await finish(
      session,
      originalOutcome.copyWith(
        variantCorrect: false,
        variantOutcome: const VariantOutcome(
          problem: variant,
          correct: false,
          wrongAttempts: 2,
          finalAnswer: '7',
          methodPoints: ['3+4=7'],
        ),
      ),
    );
    final all = await container.read(mistakeRepositoryProvider).getAll();
    expect(all, hasLength(1));
    expect(all.single.id, 'tutor:${session.id}:variant');
    expect(all.single.problem, variant);
    expect(all.single.finalAnswer, '7');
    expect(all.single.canReview, isTrue);
    final repository = container.read(learningRepositoryProvider);
    expect(
      (await repository.recordById('tutor:${session.id}'))!.outcome,
      PracticeOutcome.independent,
    );
    expect(
      (await repository.recordById('tutor:${session.id}:variant'))!.outcome,
      PracticeOutcome.wrong,
    );
    expect((await repository.loadMastery())['C']!.n, 2);
  });

  test('跳过变式入复习，但不当成答错证据', () async {
    final session = await sessions.create(original);
    await open(session);
    await finish(
      session,
      originalOutcome.copyWith(
        variantOutcome: const VariantOutcome(
          problem: variant,
          finalAnswer: '7',
        ),
      ),
    );
    final all = await container.read(mistakeRepositoryProvider).getAll();
    expect(all.single.problem, variant);
    expect(all.single.canReview, isTrue);
    final repository = container.read(learningRepositoryProvider);
    expect(
      (await repository.recordById('tutor:${session.id}:variant'))!
          .evidenceApplied,
      isFalse,
    );
    expect((await repository.loadMastery())['C']!.n, 1);
  });

  test('变式深层提示后的正确不算独立完成', () async {
    final session = await sessions.create(original);
    await open(session);
    await finish(
      session,
      originalOutcome.copyWith(
        variantOutcome: const VariantOutcome(
          problem: variant,
          correct: true,
          hintsUsed: 3,
          maxHintLevel: 3,
          finalAnswer: '7',
        ),
      ),
    );
    final repository = container.read(learningRepositoryProvider);
    expect(
      (await repository.recordById('tutor:${session.id}:variant'))!.outcome,
      PracticeOutcome.tutored,
    );
    expect(
      (await container.read(mistakeRepositoryProvider).getAll()).single.problem,
      variant,
    );
  });

  test('完成回调重复不会重复累计原题或变式', () async {
    final session = await sessions.create(original);
    await open(session);
    final outcome = originalOutcome.copyWith(
      variantOutcome: const VariantOutcome(
        problem: variant,
        correct: false,
        wrongAttempts: 2,
        finalAnswer: '7',
      ),
    );
    await finish(session, outcome);
    await finish(session, outcome);
    expect(
      await container.read(mistakeRepositoryProvider).getAll(),
      hasLength(1),
    );
    final records = await container
        .read(learningRepositoryProvider)
        .recentRecords();
    expect(records, hasLength(2));
    expect(
      (await container.read(learningRepositoryProvider).loadMastery())['C']!.n,
      2,
    );
  });

  test('完成结果已保存但落库未完成，重新打开会补记', () async {
    var session = await sessions.create(original);
    session = session.copyWith(
      outcome: originalOutcome,
      completedAt: now,
      turns: [const TutorTurn(id: 'finished', role: TurnRole.tutor)],
    );
    await sessions.save(session);
    await open(session);
    expect((await sessions.get(session.id))!.completionRecorded, isTrue);
    expect(
      await container
          .read(learningRepositoryProvider)
          .recordById('tutor:${session.id}'),
      isNotNull,
    );
  });

  test('reopening an already recorded lesson does not write learning evidence again', () async {
    final session = await sessions.create(original);
    await open(session);
    await finish(session, originalOutcome);
    final learning = container.read(learningRepositoryProvider);
    final before = await learning.recentRecords();
    final mastery = await learning.loadMastery();
    final mistakes = await container.read(mistakeRepositoryProvider).getAll();
    expect(before, hasLength(1));
    for (var i = 0; i < 3; i++) {
      container.invalidate(tutorControllerProvider(session.id));
      await pumpEventQueue(times: 60);
      expect(await learning.recentRecords(), before);
      expect(await learning.loadMastery(), mastery);
      expect(
        await container.read(mistakeRepositoryProvider).getAll(),
        mistakes,
      );
    }
  });

  test('开始使用本题与薄弱前置学情，恢复沿用原始背景', () async {
    final service = await container.read(learningServiceProvider.future);
    for (var i = 0; i < 3; i++) {
      await service.record(
        PracticeRecord(
          id: 'prior$i',
          problemId: 'prior$i',
          kpIds: ['A'],
          outcome: PracticeOutcome.wrong,
          difficulty: 2,
          type: ProblemType.solve,
          source: PracticeSource.recommend,
          at: now,
        ),
      );
    }
    final session = await sessions.create(original);
    await open(session);
    final context = tutor.startedContext!;
    expect(context.weakKnowledgePointIds, contains('A'));
    expect(context.knowledgeStates.single.knowledgePointId, 'A');
    expect(context.knowledgeStates.single.evidenceCount, 3);
    expect((await sessions.get(session.id))!.context, context);
    // 与当前画像无关的固定背景，也必须在恢复时原样发送。
    final frozen = context.copyWith(textbook: TextbookEdition.bnu);
    final saved = (await sessions.get(session.id))!.copyWith(
      context: frozen,
      turns: [
        const TutorTurn(
          id: 'intro',
          role: TurnRole.tutor,
          blocks: [TutorBlock.question(id: 'q', markdown: '当前问题')],
        ),
      ],
    );
    await sessions.save(saved);
    // 同一 provider 需要销毁后重建，而不是复用活动会话。
    container.invalidate(tutorControllerProvider(session.id));
    await pumpEventQueue(times: 40);
    expect(tutor.restoredContext, frozen);
    expect(tutor.restoredConversation!.single.content, '当前问题');
  });

  test('网关讲题结果里的诊断随错题存下，错因用它的类别', () async {
    final outcome = SessionOutcome.fromJson({
      'solved': true,
      'hintsUsed': 1,
      'maxHintLevel': 2,
      'wrongAttempts': 1,
      'finalAnswer': '5',
      'knowledgePointIds': ['C'],
      'suggestedErrorCause': 'concept',
      'diagnosis': '把“加”当成了“乘”',
      'recap': '你一开始把加法当成了乘法，后来改对了，结果是 5。',
    });
    final session = await sessions.create(original);
    await open(session);
    await finish(session, outcome);
    final entry =
        (await container.read(mistakeRepositoryProvider).getAll()).single;
    expect(entry.id, 'tutor:${session.id}');
    expect(entry.diagnosis, '把“加”当成了“乘”');
    expect(entry.errorCause, ErrorCause.concept);
    // 讲完时的点评（收尾的话）也随错题存下
    expect(entry.tutorRecap, '你一开始把加法当成了乘法，后来改对了，结果是 5。');
    expect((await sessions.get(session.id))!.outcome!.diagnosis, isNotNull);
  });

  test('序列化兼容旧结果，新结果保留变式与证据资格', () {
    final old = SessionOutcome.fromJson({
      'solved': true,
      'hintsUsed': 0,
      'maxHintLevel': 0,
      'wrongAttempts': 0,
    });
    expect(old.evidenceEligible, isTrue);
    expect(old.diagnosis, isNull);
    expect(old.recap, isNull);
    final result = originalOutcome.copyWith(
      recap: '最后选对了 C。',
      evidenceEligible: false,
      variantOutcome: const VariantOutcome(
        problem: variant,
        correct: false,
        finalAnswer: '7',
      ),
    );
    expect(SessionOutcome.fromJson(result.toJson()), result);
    expect(result.independent, isFalse);
  });
}
