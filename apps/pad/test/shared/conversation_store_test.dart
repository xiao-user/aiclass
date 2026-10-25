import 'dart:io';
import 'dart:typed_data';

import 'package:aiclass_pad/core/storage/app_database.dart';
import 'package:aiclass_pad/core/utils/clock.dart';
import 'package:aiclass_pad/features/tutor/data/local_tutor_session_repository.dart';
import 'package:aiclass_pad/shared/data/problem_image_store.dart';
import 'package:aiclass_pad/shared/domain/problem.dart';
import 'package:aiclass_pad/shared/history/conversation_entry.dart';
import 'package:aiclass_pad/shared/history/conversation_store.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sembast/sembast.dart';

void main() {
  late AppDatabase database;
  late ConversationStore store;
  setUp(() async {
    database = await AppDatabase.inMemory();
    store = ConversationStore(database, binding: 'mock:one');
    addTearDown(database.db.close);
  });
  ConversationEntry entry(String id, {int minute = 0}) => ConversationEntry(
    id: id,
    kind: ConversationKind.ask,
    title: '问题 $id',
    startedAt: DateTime(2026, 10, 22),
    updatedAt: DateTime(2026, 10, 22, 0, minute),
    payload: const {},
    binding: 'mock:one',
  );

  test('a reopened database retains public content and legacy lessons stay read only', () async {
    final folder = await Directory.systemTemp.createTemp('history-reopen-');
    addTearDown(() => folder.delete(recursive: true));
    final path = '${folder.path}/data.db';
    final first = await AppDatabase.open(databasePath: path);
    final original = ConversationEntry(
      id: 'disk',
      kind: ConversationKind.circle,
      title: r'$x^2$',
      startedAt: DateTime(2026),
      updatedAt: DateTime(2026),
      payload: const {
        'turns': [
          {'id': 'input-event', 'displayText': '学生原话'},
        ],
      },
      context: const {
        'selection': {'text': r'$x^2$'},
      },
      origin: const {'imagePath': 'problems/history/disk.png'},
      binding: 'mock:one',
    );
    await ConversationStore(first).save(original, epoch: 0);
    await first.db.close();
    final second = await AppDatabase.open(databasePath: path);
    try {
      final reopened = ConversationStore(second, binding: 'mock:one');
      expect((await reopened.get('disk'))!.toJson(), original.toJson());
      final legacy = await LocalTutorSessionRepository(
        second,
        const Clock(),
      ).create(const Problem(id: 'p', stem: '旧题'));
      expect(reopened.canResume((await reopened.get(legacy.id))!), isFalse);
      expect(
        ConversationStore(second, binding: 'remote:other').canResume(original),
        isFalse,
      );
      expect(reopened.canResume(original), isTrue);
    } finally {
      await second.db.close();
    }
  });

  test(
    'history orders by latest activity and carries explicit links',
    () async {
      await store.save(entry('new', minute: 1), epoch: 0);
      await store.save(entry('older', minute: 3), epoch: 0);
      await store.link('older', 'new');
      final rows = await store.watch().first;
      expect(rows.map((e) => e.id), ['older', 'new']);
      expect(rows.first.origin['childId'], 'new');
      expect(rows.last.origin['parentId'], 'older');
    },
  );

  test('deletion revokes late archive, lesson and scratch writes without touching learning', () async {
    final lessons = LocalTutorSessionRepository(
      database,
      const Clock(),
      binding: 'mock:one',
    );
    final lesson = await lessons.create(const Problem(id: 'p', stem: '题目'));
    await AppDatabase.practiceRecords.record('evidence').put(database.db, {
      'id': 'evidence',
    });
    final archived = (await store.get(lesson.id))!;
    await store.delete(archived);
    expect(await store.save(archived, epoch: 0), isFalse);
    await lessons.save(lesson);
    await lessons.saveScratch(lesson.id, []);
    expect(await store.get(lesson.id), isNull);
    expect(await lessons.get(lesson.id), isNull);
    expect(await AppDatabase.scratchpads.count(database.db), 0);
    expect(await AppDatabase.practiceRecords.count(database.db), 1);
  });

  test('clearing learning data revokes in-flight leases but permits new conversations', () async {
    final lessons = LocalTutorSessionRepository(database, const Clock());
    final lesson = await lessons.create(const Problem(id: 'p', stem: '题目'));
    final old = entry('old');
    await store.save(old, epoch: 0);
    await database.clearLearningData();
    expect(await store.save(old, epoch: 0), isFalse);
    await lessons.save(lesson);
    expect(await lessons.get(lesson.id), isNull);
    expect(
      await store.save(entry('new'), epoch: database.learningEpoch),
      isTrue,
    );
  });

  test('删除一条会话同时清理关联运行，不删除其他会话', () async {
    final deleted = <String>[];
    final dio = Dio()
      ..interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            deleted.add(options.path);
            handler.resolve(
              Response<void>(requestOptions: options, statusCode: 204),
            );
          },
        ),
      );
    final remote = ConversationStore(
      database,
      dio: dio,
      binding: 'remote:one',
      remote: true,
    );
    final chat = ConversationEntry(
      id: 'thread',
      kind: ConversationKind.ask,
      title: '会话',
      startedAt: DateTime(2026),
      updatedAt: DateTime(2026),
      payload: const {},
      binding: 'remote:one',
      origin: const {
        'chatSessionId': 'run-2',
        'chatSessions': ['run-1', 'run-2'],
      },
    );
    await remote.save(chat, epoch: 0);
    await store.save(entry('other'), epoch: 0);
    await remote.delete(chat);
    expect(deleted.toSet(), {
      '/v1/ask/sessions/thread',
      '/v1/ask/sessions/run-1',
      '/v1/ask/sessions/run-2',
    });
    expect(await store.get('thread'), isNull);
    expect(await store.get('other'), isNotNull);
  });

  test('删除以存下来的记录为准：确认弹窗之后才接通的运行也要清理', () async {
    final deleted = <String>[];
    final dio = Dio()
      ..interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            deleted.add(options.path);
            handler.resolve(
              Response<void>(requestOptions: options, statusCode: 204),
            );
          },
        ),
      );
    final remote = ConversationStore(
      database,
      dio: dio,
      binding: 'remote:one',
      remote: true,
    );
    ConversationEntry chat(Map<String, dynamic> origin) => ConversationEntry(
      id: 'thread',
      kind: ConversationKind.ask,
      title: '会话',
      startedAt: DateTime(2026),
      updatedAt: DateTime(2026),
      payload: const {},
      binding: 'remote:one',
      origin: origin,
    );
    final opened = chat(const {});
    await remote.save(opened, epoch: 0);
    // 弹窗开着的时候，聊天又接通了新的后台运行
    await remote.save(
      chat(const {
        'chatSessionId': 'run-new',
        'chatSessions': ['run-new'],
      }),
      epoch: 0,
    );
    await remote.delete(opened);
    expect(deleted.toSet(), {
      '/v1/ask/sessions/thread',
      '/v1/ask/sessions/run-new',
    });
    expect(await remote.get('thread'), isNull);
    final tombstone = (await AppDatabase.conversations
        .record('thread')
        .get(database.db))!;
    expect(tombstone['pendingDelete'], isFalse, reason: '清理成功后不再重试');
    expect(tombstone['origin'], isEmpty, reason: '墓碑里不留来源和内容');
  });

  test('delete removes only exclusive circle files and retries remote deletion in original scope', () async {
    final folder = await Directory.systemTemp.createTemp('history-files-');
    addTearDown(() => folder.delete(recursive: true));
    final images = ProblemImageStore(() async => folder);
    final shared = await images.saveCached(
      'original.jpg',
      Uint8List.fromList([1, 2, 3]),
    );
    var offline = true;
    var requests = 0;
    final dio = Dio()
      ..interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            requests++;
            expect(options.path, '/v1/ask/sessions/circle');
            if (offline) {
              handler.reject(DioException(requestOptions: options));
            } else {
              handler.resolve(
                Response<void>(requestOptions: options, statusCode: 204),
              );
            }
          },
        ),
      );
    final remote = ConversationStore(
      database,
      images: images,
      dio: dio,
      binding: 'remote:one',
      remote: true,
    );
    final imagePath = await remote.saveImage(
      'circle',
      File((await images.resolve(shared)).path).readAsBytesSync(),
    );
    final circle = ConversationEntry(
      id: 'circle',
      kind: ConversationKind.circle,
      title: '圈选',
      startedAt: DateTime(2026),
      updatedAt: DateTime(2026),
      payload: const {},
      binding: 'remote:one',
      origin: {'imagePath': imagePath},
    );
    await remote.save(circle, epoch: 0);
    await remote.delete(circle);
    expect((await images.resolve(imagePath)).existsSync(), isFalse);
    expect((await images.resolve(shared)).existsSync(), isTrue);
    expect(
      (await AppDatabase.conversations
          .record('circle')
          .get(database.db))!['pendingDelete'],
      isTrue,
    );
    offline = false;
    await ConversationStore(
      database,
      dio: dio,
      binding: 'remote:other',
      remote: true,
    ).flushDeletes();
    expect(requests, 1, reason: 'never delete through a different scope');
    await remote.flushDeletes();
    expect(requests, 2);
    expect(
      (await AppDatabase.conversations
          .record('circle')
          .get(database.db))!['pendingDelete'],
      isFalse,
    );
    expect(await remote.get('circle'), isNull);
  });
}
