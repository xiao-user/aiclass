import 'dart:async';

import 'package:aiclass_pad/features/tutor/data/tutor_providers.dart';
import 'package:aiclass_pad/features/tutor/domain/tutor_protocol.dart';
import 'package:aiclass_pad/features/tutor/domain/tutor_repositories.dart';
import 'package:aiclass_pad/features/tutor/domain/tutor_session.dart';
import 'package:aiclass_pad/features/tutor/presentation/tutor_controller.dart';
import 'package:aiclass_pad/shared/domain/enums.dart';
import 'package:aiclass_pad/shared/domain/problem.dart';
import 'package:aiclass_pad/shared/ink/ink_models.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

const context = TutorContext(
  grade: Grade.grade8,
  textbook: TextbookEdition.pep,
  hintStrictness: HintStrictness.standard,
);
Future<void> flush() async {
  for (var i = 0; i < 100; i++) {
    await Future<void>.value();
  }
}

class Store implements TutorSessionRepository {
  TutorSession session = TutorSession(
    id: 's',
    problem: const Problem(id: 'p', stem: '原题'),
    startedAt: DateTime(2026),
  );
  Completer<TutorSession?>? gate;
  Completer<void>? saveGate;
  final saves = <TutorSession>[];
  @override
  Future<TutorSession?> get(String id) async =>
      gate == null ? session : gate!.future;
  @override
  Future<void> save(TutorSession value) async {
    session = value;
    saves.add(value);
    await saveGate?.future;
  }

  @override
  Future<TutorSession> create(Problem problem) async => session;
  @override
  Stream<List<TutorSession>> watchRecent({int limit = 30}) =>
      const Stream.empty();
  @override
  Future<List<TutorSession>> startedSince(DateTime since) async => [session];
  @override
  Future<List<InkStroke>> loadScratch(String sessionId) async => [];
  @override
  Future<void> saveScratch(String sessionId, List<InkStroke> strokes) async {}
}

class Tutor implements TutorRepository {
  @override
  Stream<TutorEvent> explainProblem({
    required String sessionId,
    required Problem problem,
    required TutorContext context,
  }) => sendInput(
    sessionId: sessionId,
    input: const StudentInput.command(command: TutorCommand.showExplanation),
  );

  final starts = <Problem>[];
  final events = StreamController<TutorEvent>();
  @override
  Stream<TutorEvent> startSession({
    required String sessionId,
    required Problem problem,
    required TutorContext context,
  }) {
    starts.add(problem);
    return events.stream;
  }

  @override
  Stream<TutorEvent> sendInput({
    required String sessionId,
    required StudentInput input,
    String? eventId,
  }) => const Stream.empty();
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
  late Store store;
  late Tutor tutor;
  late ProviderContainer container;
  setUp(() {
    store = Store();
    tutor = Tutor();
    container = ProviderContainer(
      overrides: [
        tutorSessionRepositoryProvider.overrideWithValue(store),
        tutorRepositoryProvider.overrideWithValue(tutor),
        tutorContextProvider.overrideWithValue((_) async => context),
      ],
    );
    addTearDown(() => container.dispose());
  });
  final provider = tutorControllerProvider('s');
  TutorController listen() {
    container.listen(provider, (_, _) {});
    return container.read(provider.notifier);
  }

  test('已载入：补图立即持久化，不重开讲、不改其它字段和轮次', () async {
    final controller = listen();
    await flush();
    tutor.events.add(const TutorEvent.turnStarted(turnId: 'live-turn'));
    await flush();
    final before = container.read(provider).session!;
    expect(before.turns, hasLength(1));
    controller.attachProblemImage('crop.jpg');
    await flush();
    expect(
      container.read(provider).session,
      before.copyWith(problem: before.problem.copyWith(imagePath: 'crop.jpg')),
    );
    expect(store.session.problem.imagePath, 'crop.jpg');
    expect(tutor.starts, hasLength(1));
  });
  for (final path in ['original.jpg', 'other.jpg']) {
    test('已有图不覆盖：$path', () async {
      store.session = store.session.copyWith(
        problem: store.session.problem.copyWith(imagePath: 'original.jpg'),
      );
      final controller = listen();
      await flush();
      final saves = store.saves.length;
      controller.attachProblemImage(path);
      await flush();
      expect(
        container.read(provider).session!.problem.imagePath,
        'original.jpg',
      );
      expect(store.session.problem.imagePath, 'original.jpg');
      expect(store.saves, hasLength(saves));
    });
  }
  for (final loadingAt in ['get', 'context']) {
    test('载入 $loadingAt 期间补图，第一次保存和开讲均带图', () async {
      final contextGate = Completer<TutorContext>();
      if (loadingAt == 'get') {
        store.gate = Completer<TutorSession?>();
      }
      if (loadingAt == 'context') {
        container.updateOverrides([
          tutorSessionRepositoryProvider.overrideWithValue(store),
          tutorRepositoryProvider.overrideWithValue(tutor),
          tutorContextProvider.overrideWithValue((_) => contextGate.future),
        ]);
      }
      final controller = listen();
      await flush();
      expect(container.read(provider).session, isNull);
      controller.attachProblemImage('late.jpg');
      if (loadingAt == 'get') {
        store.gate!.complete(store.session);
      } else {
        contextGate.complete(context);
      }
      await flush();
      expect(container.read(provider).session!.problem.imagePath, 'late.jpg');
      expect(store.saves.first.problem.imagePath, 'late.jpg');
      expect(tutor.starts.single.imagePath, 'late.jpg');
    });
  }
  test('保存会话的期间补图：开讲之前应用并再存一次', () async {
    store.saveGate = Completer<void>();
    final controller = listen();
    await flush();
    expect(container.read(provider).session, isNull);
    expect(store.saves, hasLength(1));
    controller.attachProblemImage('late.jpg');
    store.saveGate!.complete();
    await flush();
    expect(container.read(provider).session!.problem.imagePath, 'late.jpg');
    expect(store.session.problem.imagePath, 'late.jpg');
    expect(tutor.starts.single.imagePath, 'late.jpg');
  });
  test('载入期间补了两次图：先到的算数，不被后到的覆盖', () async {
    store.gate = Completer<TutorSession?>();
    final controller = listen();
    await flush();
    controller
      ..attachProblemImage('first.jpg')
      ..attachProblemImage('second.jpg');
    store.gate!.complete(store.session);
    await flush();
    expect(container.read(provider).session!.problem.imagePath, 'first.jpg');
    expect(tutor.starts.single.imagePath, 'first.jpg');
  });
  test('恢复有轮次的会话：载入时补图也持久化', () async {
    store.session = store.session.copyWith(
      abandoned: true,
      turns: [const TutorTurn(id: 't', role: TurnRole.tutor)],
    );
    store.gate = Completer<TutorSession?>();
    final controller = listen();
    await flush();
    controller.attachProblemImage('restore.jpg');
    store.gate!.complete(store.session);
    await flush();
    expect(store.session.problem.imagePath, 'restore.jpg');
    expect(container.read(provider).session!.problem.imagePath, 'restore.jpg');
    expect(tutor.starts, isEmpty);
  });
  test('销毁后补图无副作用、不抛异常', () async {
    final controller = listen();
    await flush();
    container.dispose();
    expect(() => controller.attachProblemImage('ignored.jpg'), returnsNormally);
    expect(store.session.problem.imagePath, isNull);
    // 已主动销毁，换个空容器供 tearDown。
    container = ProviderContainer();
  });
}
