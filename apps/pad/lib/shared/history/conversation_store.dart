import 'dart:async';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sembast/sembast.dart';

import '../../core/config/app_config.dart';
import '../../core/connectivity/connectivity.dart';
import '../../core/network/api_client.dart';
import '../../core/storage/app_database.dart';
import '../data/learning_memory_access.dart';
import '../data/problem_image_store.dart';
import 'conversation_entry.dart';

final conversationBindingProvider = Provider<String>(
  (ref) =>
      '${ref.watch(serviceModeProvider).name}:${ref.watch(learningMemoryAccessProvider)?.binding ?? 'local'}',
);

final conversationStoreProvider = Provider<ConversationStore>((ref) {
  final access = ref.watch(learningMemoryAccessProvider);
  return ConversationStore(
    ref.watch(appDatabaseProvider),
    images: ref.watch(problemImageStoreProvider),
    dio: ref.watch(dioProvider),
    headers: access?.headers,
    binding: ref.watch(conversationBindingProvider),
    remote: ref.watch(serviceModeProvider) == ServiceMode.remote,
  );
});

final conversationsProvider = StreamProvider<List<ConversationEntry>>((ref) {
  final store = ref.watch(conversationStoreProvider);
  ref.listen(isOnlineProvider, (_, online) {
    if (online) unawaited(store.flushDeletes());
  });
  unawaited(store.flushDeletes());
  return store.watch();
});

class ConversationStore {
  ConversationStore(
    this.database, {
    this.images,
    this.dio,
    this.headers,
    this.binding,
    this.remote = false,
  });
  final AppDatabase database;
  final ProblemImageStore? images;
  final Dio? dio;
  final Future<Map<String, dynamic>> Function()? headers;
  final String? binding;
  final bool remote;
  Future<void>? _flushing;

  Future<ConversationEntry?> get(String id) async {
    final json = await AppDatabase.conversations.record(id).get(database.db);
    if (json != null) {
      final entry = ConversationEntry.fromJson(json);
      return entry.deleted ? null : entry;
    }
    final tutor = await AppDatabase.tutorSessions.record(id).get(database.db);
    return tutor == null ? null : ConversationEntry.legacyTutor(tutor);
  }

  /// 租约在控制器创建时固定；全量清除和单条墓碑都使旧写入失效。
  Future<bool> save(ConversationEntry entry, {required int epoch}) =>
      database.db.transaction((txn) async {
        if (epoch != database.learningEpoch) return false;
        final record = AppDatabase.conversations.record(entry.id);
        final old = await record.get(txn);
        if (old?['deleted'] == true) return false;
        await record.put(txn, {
          ...entry.toJson(),
          'origin': {...?old?['origin'] as Map?, ...entry.origin},
          'binding': old?['binding'] ?? entry.binding,
        });
        return true;
      });

  Future<void> link(String parent, String child) async {
    await database.db.transaction((txn) async {
      for (final pair in [
        (parent, 'childId', child),
        (child, 'parentId', parent),
      ]) {
        final record = AppDatabase.conversations.record(pair.$1);
        final json = await record.get(txn);
        if (json == null || json['deleted'] == true) continue;
        await record.put(txn, {
          ...json,
          'origin': {...?json['origin'] as Map?, pair.$2: pair.$3},
        });
      }
    });
  }

  Stream<List<ConversationEntry>> watch() {
    late StreamController<List<ConversationEntry>> controller;
    final subscriptions = <StreamSubscription<dynamic>>[];
    var generation = 0;
    Future<void> refresh() async {
      final version = ++generation;
      try {
        final archives = await AppDatabase.conversations.find(database.db);
        final tutors = await AppDatabase.tutorSessions.find(database.db);
        final entries = {
          for (final row in tutors)
            row.key: ConversationEntry.legacyTutor(row.value),
        };
        for (final row in archives) {
          entries[row.key] = ConversationEntry.fromJson(row.value);
        }
        final visible = entries.values.where((e) => !e.deleted).toList()
          ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
        if (!controller.isClosed && version == generation) {
          controller.add(visible);
        }
      } catch (error, stack) {
        if (!controller.isClosed) controller.addError(error, stack);
      }
    }

    controller = StreamController(
      onListen: () {
        subscriptions.add(
          AppDatabase.conversations
              .query()
              .onSnapshots(database.db)
              .listen((_) => unawaited(refresh())),
        );
        subscriptions.add(
          AppDatabase.tutorSessions
              .query()
              .onSnapshots(database.db)
              .listen((_) => unawaited(refresh())),
        );
      },
      onCancel: () async {
        generation++;
        for (final sub in subscriptions) {
          await sub.cancel();
        }
      },
    );
    return controller.stream;
  }

  Future<String> saveImage(String id, Uint8List bytes) async {
    final path = 'problems/history/$id.png';
    final file = await images!.resolve(path);
    await file.parent.create(recursive: true);
    await file.writeAsBytes(bytes, flush: true);
    return path;
  }

  Future<void> discardImage(String? path) async {
    if (path == null || !path.startsWith('problems/history/')) return;
    final file = await images?.resolve(path);
    if (file != null && file.existsSync()) await file.delete();
  }

  static Set<String> _runtimes(Map<String, dynamic> origin) => {
    ...List<String>.from(origin['chatSessions'] as List? ?? const []),
    if (origin['chatSessionId'] is String) origin['chatSessionId'] as String,
  };

  Future<void> delete(ConversationEntry entry) async {
    // 确认弹窗是用打开时的记录问的；聊天可能在这之后又接通了新的后台运行。
    // 真正删除以这一刻存下来的记录为准，再并上传进来的那份。
    var imagePath = entry.origin['imagePath'] as String?;
    await database.db.transaction((txn) async {
      final record = AppDatabase.conversations.record(entry.id);
      final stored = await record.get(txn);
      final latest = stored == null
          ? entry
          : ConversationEntry.fromJson(stored);
      imagePath = latest.origin['imagePath'] as String? ?? imagePath;
      final binding = latest.binding ?? entry.binding;
      await record.put(txn, {
        ...?stored,
        ...latest.toJson(),
        'title': '',
        'payload': <String, dynamic>{},
        'context': <String, dynamic>{},
        'origin': <String, dynamic>{},
        'deleted': true,
        'pendingDelete':
            binding?.startsWith('remote:') == true ||
            stored?['pendingDelete'] == true,
        'pendingChatSessions': {
          ..._runtimes(entry.origin),
          ..._runtimes(latest.origin),
          ...List<String>.from(
            stored?['pendingChatSessions'] as List? ?? const [],
          ),
        }.toList(),
      });
      if (latest.kind == ConversationKind.tutor) {
        await AppDatabase.tutorSessions.record(entry.id).delete(txn);
        await AppDatabase.scratchpads.record(entry.id).delete(txn);
      }
    });
    try {
      await discardImage(imagePath);
    } on Object {
      // 保留附件清理路径，稍后重试；本机墓碑已生效。
      await AppDatabase.conversations.record(entry.id).update(database.db, {
        'pendingImage': imagePath,
      });
    }
    await flushDeletes();
  }

  Future<void> flushDeletes() =>
      _flushing ??= _flushDeletes().whenComplete(() => _flushing = null);

  Future<void> _flushDeletes() async {
    for (final row in await AppDatabase.conversations.find(database.db)) {
      if (row.value['deleted'] == true && row.value['pendingImage'] is String) {
        try {
          await discardImage(row.value['pendingImage'] as String);
          await AppDatabase.conversations.record(row.key).update(database.db, {
            'pendingImage': null,
          });
        } on Object {
          /* 下次进入历史或网络恢复时再清理。 */
        }
      }
      if (!remote || dio == null) continue;
      if (row.value['pendingDelete'] != true ||
          row.value['binding'] != binding) {
        continue;
      }
      final kind = row.value['kind'] == 'tutor' ? 'tutor' : 'ask';
      try {
        final runtimes = List<String>.from(
          row.value['pendingChatSessions'] as List? ?? const [],
        );
        final paths = {
          '/v1/$kind/sessions/${row.key}',
          for (final runtime in runtimes) '/v1/ask/sessions/$runtime',
        };
        for (final path in paths) {
          await dio!.delete<void>(
            path,
            options: Options(
              headers: await headers?.call(),
              sendTimeout: const Duration(seconds: 5),
              receiveTimeout: const Duration(seconds: 5),
            ),
          );
        }
        await database.db.transaction((txn) async {
          final record = AppDatabase.conversations.record(row.key);
          final current = await record.get(txn);
          if (current?['deleted'] == true) {
            await record.put(txn, {...current!, 'pendingDelete': false});
          }
        });
      } on Object {
        /* 离线保留清除意图；绝不撤销本机删除。 */
      }
    }
  }

  /// 能不能在这条记录上接着问：只有能证明属于当前服务（binding 一致）的记录才可以。
  /// 没有服务归属的旧记录（这个功能之前的讲题）和归属不同的记录只读：
  /// 不能把旧材料发给不知道是谁的服务（docs/product/features/conversation-history.md）。
  /// 运行还在不在是另一回事，发送时由 `restore` 判断，不在就带原题和对话承接新的运行。
  bool canResume(ConversationEntry entry) =>
      entry.binding != null && entry.binding == binding;
}
