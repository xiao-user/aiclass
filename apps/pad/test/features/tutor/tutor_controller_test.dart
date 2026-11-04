import 'dart:async';

import 'package:aiclass_pad/core/storage/app_database.dart';
import 'package:aiclass_pad/core/utils/clock.dart';
import 'package:aiclass_pad/features/mistakes/mistakes.dart';
import 'package:aiclass_pad/features/review/domain/review_scheduler.dart';
import 'package:aiclass_pad/features/tutor/data/local_tutor_session_repository.dart';
import 'package:aiclass_pad/features/tutor/data/tutor_providers.dart';
import 'package:aiclass_pad/features/tutor/domain/tutor_block.dart';
import 'package:aiclass_pad/features/tutor/domain/tutor_protocol.dart';
import 'package:aiclass_pad/features/tutor/domain/tutor_repositories.dart';
import 'package:aiclass_pad/features/tutor/domain/tutor_session.dart';
import 'package:aiclass_pad/features/tutor/presentation/tutor_controller.dart';
import 'package:aiclass_pad/shared/domain/enums.dart';
import 'package:aiclass_pad/shared/domain/problem.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// 由测试手动推送事件的讲题服务。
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

  /// 最近一次请求的事件流：每次开始讲题或发送输入都换一个新的。
  var events = StreamController<TutorEvent>();
  final sent = <StudentInput>[];
  final eventIds = <String?>[];
  List<StudentInput>? restoredHistory;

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
  }) {
    sent.add(input);
    eventIds.add(eventId);
    return _next();
  }

  @override
  Future<void> restore({
    required String sessionId,
    required Problem problem,
    required TutorContext context,
    required List<StudentInput> history,
    List<TutorConversationMessage> conversation = const [],
  }) async => restoredHistory = history;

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
  late LocalTutorSessionRepository store;
  late _ScriptedTutor tutor;
  late ProviderContainer container;

  setUp(() async {
    final database = await AppDatabase.inMemory();
    store = LocalTutorSessionRepository(database, const Clock());
    tutor = _ScriptedTutor();
    container = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(database),
        tutorRepositoryProvider.overrideWithValue(tutor),
      ],
      retry: (_, _) => null,
    );
    addTearDown(container.dispose);
  });

  test('真实运行进度按活动ID更新，不作为正文或对话证据', () async {
    final session = await store.create(const Problem(id: 'p1', stem: '题目'));
    final provider = tutorControllerProvider(session.id);
    final sub = container.listen(provider, (_, _) {});
    await pumpEventQueue();
    const started = TutorActivity(
      id: 'a',
      skill: 'tutor.decide',
      operation: 'model',
      state: 'running',
    );
    tutor.events.add(
      const TutorEvent.status(
        turnId: 'pending',
        text: '旧客户端兼容文字',
        activity: started,
      ),
    );
    await pumpEventQueue();
    expect(container.read(provider).activities, [started]);
    expect(container.read(provider).statusText, isNull);
    expect(container.read(provider).session!.turns, isEmpty);
    tutor.events.add(
      TutorEvent.status(
        turnId: 'pending',
        text: '',
        activity: started.copyWith(state: 'completed'),
      ),
    );
    tutor.events.add(const TutorEvent.turnStarted(turnId: 't1', status: '旧占位'));
    await pumpEventQueue();
    expect(container.read(provider).activities.single.state, 'completed');
    expect(container.read(provider).statusText, isNull);
    expect(container.read(provider).session!.conversation, isEmpty);
    container.read(provider.notifier).stop();
    sub.close();
    await pumpEventQueue();
  });

  test('AI 回复到一半时离开讲题页：补存已收到的内容，且不抛异常', () async {
    final session = await store.create(const Problem(id: 'p1', stem: '题目'));
    final provider = tutorControllerProvider(session.id);
    final subscription = container.listen(provider, (_, _) {});
    await pumpEventQueue();
    expect(container.read(provider).responding, isTrue);

    tutor.events
      ..add(const TutorEvent.turnStarted(turnId: 't1'))
      ..add(
        const TutorEvent.blockStarted(
          turnId: 't1',
          blockId: 'b1',
          blockType: 'text',
        ),
      )
      ..add(
        const TutorEvent.blockDelta(turnId: 't1', blockId: 'b1', delta: '先读题。'),
      );
    await pumpEventQueue();

    // 页面关闭后控制器随即销毁，此时 600 ms 的节流写入还没到时间
    subscription.close();
    await pumpEventQueue();

    final saved = await store.get(session.id);
    final block = saved!.turns.single.blocks.single as TextBlock;
    expect(block.markdown, '先读题。');
  });

  test('停止回复后，输入区仍按上一步等待输入（被打断的一轮不生效）', () async {
    const choices = AwaitingInput(
      kind: AwaitingKind.choice,
      choices: [
        InputChoice(key: 'a', text: '标价'),
        InputChoice(key: 'b', text: '进价'),
      ],
    );
    final session = await store.create(const Problem(id: 'p1', stem: '题目'));
    final provider = tutorControllerProvider(session.id);
    final subscription = container.listen(provider, (_, _) {});
    addTearDown(subscription.close);
    await pumpEventQueue();
    tutor.events
      ..add(const TutorEvent.turnStarted(turnId: 't1'))
      ..add(
        const TutorEvent.turnCompleted(
          turnId: 't1',
          phase: TutorPhase.understand,
          awaiting: choices,
          hint: HintState(),
        ),
      );
    await pumpEventQueue();

    final controller = container.read(provider.notifier)
      ..send(const StudentInput.choice(key: 'b'), displayText: 'B. 进价');
    tutor.events.add(const TutorEvent.turnStarted(turnId: 't2'));
    await pumpEventQueue();
    controller.stop();
    final firstId = tutor.eventIds.single;
    controller.retry();
    expect(firstId, isNotEmpty);
    expect(tutor.eventIds, [firstId, firstId]);
    controller.stop();

    final vm = container.read(provider);
    expect(vm.responding, isFalse);
    expect(vm.session!.turns.last.interrupted, isTrue);
    expect(vm.session!.awaiting, choices);
  });

  test('恢复时上次的回复被中断：提示重试，重试时重发最后一次输入', () async {
    const answer = StudentInput.choice(key: 'b');
    final created = await store.create(const Problem(id: 'p1', stem: '题目'));
    await store.save(
      created.copyWith(
        turns: const [
          TutorTurn(
            id: 't1',
            role: TurnRole.tutor,
            blocks: [TutorBlock.text(id: 'b1', markdown: '先读题。')],
          ),
          TutorTurn(id: 's1', role: TurnRole.student, input: answer),
          // 退出 App 时这一轮还在输出
          TutorTurn(id: 't2', role: TurnRole.tutor, streaming: true),
        ],
      ),
    );
    final provider = tutorControllerProvider(created.id);
    final subscription = container.listen(provider, (_, _) {});
    addTearDown(subscription.close);
    await pumpEventQueue();

    final restored = container.read(provider);
    expect(restored.resumeInterrupted, isTrue);
    expect(restored.session!.turns.last.interrupted, isTrue);
    // 被打断的那次输入没有生效，不重放
    expect(tutor.restoredHistory, isEmpty);

    container.read(provider.notifier).retry();
    expect(tutor.sent, [answer]);
    expect(tutor.eventIds, ['s1']);
    expect(container.read(provider).resumeInterrupted, isFalse);
    expect(container.read(provider).responding, isTrue);
  });

  group('讲完时记错题', () {
    // 没做出来：按规则要进错题本
    const unsolved = SessionOutcome(
      solved: false,
      hintsUsed: 0,
      maxHintLevel: 0,
      wrongAttempts: 0,
    );

    /// 开讲、收到讲完的最后一轮（带结果），等记错题的异步写入做完。
    Future<TutorViewState> finish(
      String sessionId, {
      SessionOutcome outcome = unsolved,
    }) async {
      final provider = tutorControllerProvider(sessionId);
      final subscription = container.listen(provider, (_, _) {});
      addTearDown(subscription.close);
      await pumpEventQueue();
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
      await pumpEventQueue();
      return container.read(provider);
    }

    test('没做出来：自动加入错题本，记下是哪次讲题', () async {
      final session = await store.create(const Problem(id: 'p1', stem: '题目'));

      final vm = await finish(session.id);

      final all = await container.read(mistakeRepositoryProvider).getAll();
      expect(all.map((entry) => entry.sessionId), [session.id]);
      expect(all.single.source, MistakeSource.tutor);
      expect(vm.recordedMistake, isTrue);
    });

    test('学生已经把这次讲题的题存入错题本（拍题讲题页「存入错题本」）：不再重复加一条', () async {
      final session = await store.create(const Problem(id: 'p1', stem: '题目'));
      final now = DateTime(2026, 10, 11, 9);
      await container
          .read(mistakeRepositoryProvider)
          .save(
            MistakeEntry(
              id: 'm-manual',
              problem: session.problem,
              source: MistakeSource.manual,
              sessionId: session.id,
              createdAt: now,
              review: const ReviewScheduler().initial(now),
            ),
          );

      final vm = await finish(
        session.id,
        outcome: const SessionOutcome(
          solved: true,
          hintsUsed: 0,
          maxHintLevel: 0,
          wrongAttempts: 0,
          finalAnswer: '5',
          methodPoints: ['要点'],
          knowledgePointIds: ['m7a-rational'],
        ),
      );

      final all = await container.read(mistakeRepositoryProvider).getAll();
      expect(all.map((entry) => entry.id), ['m-manual']);
      expect(all.single.finalAnswer, '5');
      expect(all.single.methodPoints, ['要点']);
      expect(all.single.knowledgePointIds, ['m7a-rational']);
      // 界面上仍然显示"已记入错题本"
      expect(vm.recordedMistake, isTrue);
    });

    test('从旧收藏重做讲题：显式补齐原记录，不重复创建', () async {
      final now = DateTime(2026, 10, 11, 9);
      const problem = Problem(id: 'p1', stem: '题目');
      final original = MistakeEntry(
        id: 'm-original',
        problem: problem,
        source: MistakeSource.manual,
        sessionId: 'old-session',
        createdAt: now,
        masteredAt: now,
        review: const ReviewScheduler().initial(now),
      );
      await container.read(mistakeRepositoryProvider).save(original);
      final session = await store.create(problem);
      await store.save(session.copyWith(mistakeId: original.id));
      final vm = await finish(
        session.id,
        outcome: const SessionOutcome(
          solved: true,
          hintsUsed: 0,
          maxHintLevel: 0,
          wrongAttempts: 0,
          finalAnswer: '5',
          methodPoints: ['要点'],
        ),
      );
      final all = await container.read(mistakeRepositoryProvider).getAll();
      expect(all, hasLength(1));
      expect(
        all.single,
        original.copyWith(finalAnswer: '5', methodPoints: ['要点']),
      );
      expect(vm.recordedMistake, isTrue);
    });

    test('错题本里有别的讲题存的同一道题：这次照常记', () async {
      final session = await store.create(const Problem(id: 'p1', stem: '题目'));
      final now = DateTime(2026, 10, 11, 9);
      await container
          .read(mistakeRepositoryProvider)
          .save(
            MistakeEntry(
              id: 'm-other',
              problem: session.problem,
              source: MistakeSource.manual,
              sessionId: 'another-session',
              createdAt: now,
              review: const ReviewScheduler().initial(now),
            ),
          );

      await finish(session.id);

      final all = await container.read(mistakeRepositoryProvider).getAll();
      expect(all.map((entry) => entry.sessionId).toSet(), {
        'another-session',
        session.id,
      });
    });
  });
}
