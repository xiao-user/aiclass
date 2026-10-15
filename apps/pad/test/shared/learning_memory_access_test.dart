import 'dart:async';
import 'dart:typed_data';

import 'package:aiclass_pad/core/network/sse.dart';
import 'package:aiclass_pad/core/storage/secure_store.dart';
import 'package:aiclass_pad/features/tutor/data/remote_tutor_repository.dart';
import 'package:aiclass_pad/features/tutor/domain/tutor_protocol.dart';
import 'package:aiclass_pad/features/tutor/domain/tutor_session.dart';
import 'package:aiclass_pad/shared/data/learning_memory_access.dart';
import 'package:aiclass_pad/shared/domain/enums.dart';
import 'package:aiclass_pad/shared/domain/problem.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

class Network implements HttpClientAdapter {
  final requests = <RequestOptions>[];
  bool offline = false;
  Completer<void>? blocked;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    if (offline) {
      throw DioException.connectionError(
        requestOptions: options,
        reason: 'offline',
      );
    }
    await blocked?.future;
    if (options.responseType == ResponseType.stream) {
      return ResponseBody.fromString(
        'event: turn_started\ndata: {"turnId":"t1"}\n\n',
        200,
        headers: {
          Headers.contentTypeHeader: ['text/event-stream'],
        },
      );
    }
    return ResponseBody.fromString('', 204);
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  late InMemorySecureStore secure;
  late LearningScopeStore store;
  late Dio dio;
  late Network network;

  LearningMemoryAccess access({
    String profile = 'p1',
    String url = 'http://gateway',
    String? token,
  }) => LearningMemoryAccess(
    store: store,
    dio: dio,
    baseUrl: url,
    token: token,
    profileId: profile,
  );

  setUp(() {
    secure = InMemorySecureStore();
    store = LearningScopeStore(secure);
    network = Network();
    dio = Dio(BaseOptions(baseUrl: 'http://gateway'))
      ..httpClientAdapter = network;
  });

  test('stable random credential survives restart and simultaneous starts without a network round-trip', () async {
    final first = access();
    final headers = await Future.wait(
      List.generate(12, (_) => first.headers()),
    );
    expect(headers.map((h) => h['X-Learning-Key']).toSet(), hasLength(1));
    expect(
      headers.first['X-Learning-Key'],
      matches(
        RegExp(
          r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
        ),
      ),
    );
    await first.flushPending();
    expect(network.requests, isEmpty);
    store = LearningScopeStore(secure);
    expect(await access().headers(), headers.first);
    await access().flushPending();
  });

  test(
    'profile, gateway and authentication configuration are isolated',
    () async {
      final values = await Future.wait([
        access().headers(),
        access(profile: 'p2').headers(),
        access(url: 'http://other').headers(),
        access(token: 'another-client').headers(),
      ]);
      expect(values.map((h) => h['X-Learning-Key']).toSet(), hasLength(4));
    },
  );

  test('offline deletion is durable, rotates immediately and retries after restart', () async {
    final first = access();
    final old = await first.headers();
    await first.flushPending();
    network.offline = true;
    await first.forget();
    await first.flushPending();
    expect(await store.pending(first.binding), [old['X-Learning-Key']]);
    final current = await first.headers();
    expect(current, isNot(old));
    await first.flushPending();
    store = LearningScopeStore(secure);
    network.offline = false;
    final restarted = access();
    expect(await restarted.headers(), current);
    await restarted.flushPending();
    expect(await store.pending(first.binding), isEmpty);
    final deleted = network.requests.last;
    expect(deleted.method, 'DELETE');
    expect(deleted.path, '/v1/learning/memory');
    expect(deleted.headers['X-Learning-Key'], old['X-Learning-Key']);
  });

  test('forget never deletes another profile and does not wait for a blocked network', () async {
    final first = access(), second = access(profile: 'p2');
    await first.headers();
    final other = await second.headers();
    await first.flushPending();
    network.blocked = Completer<void>();
    await first.forget();
    expect(await second.headers(), other);
    network.blocked!.complete();
    await first.flushPending();
    expect(await store.pending(first.binding), isEmpty);
  });

  test('clearing while in mock mode still rotates remote identity without networking', () async {
    final remote = access();
    final before = await remote.headers();
    await remote.flushPending();
    final mock = LearningMemoryAccess(
      store: store,
      dio: dio,
      baseUrl: 'http://gateway',
      token: null,
      profileId: 'p1',
      remoteEnabled: false,
    );
    await mock.forget();
    await mock.flushPending();
    expect(network.requests, isEmpty);
    expect(await remote.headers(), isNot(before));
    await remote.flushPending();
    expect(
      network.requests.single.headers['X-Learning-Key'],
      before['X-Learning-Key'],
    );
  });

  test('all tutor HTTP and SSE requests use the same capability and preserve stream accept header', () async {
    final scope = access();
    final repository = RemoteTutorRepository(
      dio: dio,
      sse: SseClient(dio),
      headers: scope.headers,
    );
    const problem = Problem(id: 'q1', stem: '1+1');
    const context = TutorContext(
      grade: Grade.grade7,
      textbook: TextbookEdition.pep,
      hintStrictness: HintStrictness.standard,
    );
    final events = await repository
        .startSession(sessionId: 's1', problem: problem, context: context)
        .toList();
    expect(events, hasLength(1));
    await repository
        .sendInput(
          sessionId: 's1',
          input: const StudentInput.text(text: '2'),
        )
        .toList();
    await repository.restore(
      sessionId: 's1',
      problem: problem,
      context: context,
      history: [],
    );
    await repository.prepare(problem: problem, grade: Grade.grade7);
    await repository.cancel('s1');
    expect(network.requests, hasLength(5));
    expect(
      network.requests.map((r) => r.headers['X-Learning-Key']).toSet(),
      hasLength(1),
    );
    expect(network.requests.first.headers['Accept'], 'text/event-stream');
    expect(
      network.requests.first.data.toString(),
      isNot(contains('X-Learning-Key')),
    );
    await scope.flushPending();
  });
}
