import 'dart:async';

import 'package:aiclass_pad/core/storage/app_database.dart';
import 'package:aiclass_pad/core/utils/clock.dart';
import 'package:aiclass_pad/features/tutor/data/local_tutor_session_repository.dart';
import 'package:aiclass_pad/features/tutor/data/tutor_providers.dart';
import 'package:aiclass_pad/features/tutor/domain/tutor_block.dart';
import 'package:aiclass_pad/features/tutor/domain/tutor_protocol.dart';
import 'package:aiclass_pad/features/tutor/domain/tutor_repositories.dart';
import 'package:aiclass_pad/features/tutor/domain/tutor_session.dart';
import 'package:aiclass_pad/features/tutor/presentation/tutor_controller.dart';
import 'package:aiclass_pad/shared/domain/problem.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// 由测试手动推送事件的讲题服务。
class _ScriptedTutor implements TutorRepository {
  final events = StreamController<TutorEvent>();
  final sent = <StudentInput>[];
  List<StudentInput>? restoredHistory;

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
  }) {
    sent.add(input);
    return events.stream;
  }

  @override
  Future<void> restore({
    required String sessionId,
    required Problem problem,
    required TutorContext context,
    required List<StudentInput> history,
  }) async => restoredHistory = history;

  @override
  Future<void> cancel(String sessionId) async {}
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
    expect(container.read(provider).resumeInterrupted, isFalse);
    expect(container.read(provider).responding, isTrue);
  });
}
