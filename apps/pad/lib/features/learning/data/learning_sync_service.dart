import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/config/app_config.dart';
import '../../../core/logging/app_logger.dart';
import '../../../core/network/api_client.dart';
import 'learning_providers.dart';
import 'learning_sync_journal.dart';

abstract interface class LearningSyncRemote {
  Future<LearningPull> pull({required int after, required int limit});

  Future<LearningPushResult> push(
    String accountId,
    int generation,
    List<LearningSyncChange> changes,
  );

  Future<int> erase(LearningWipe wipe);
}

class DioLearningSyncRemote implements LearningSyncRemote {
  DioLearningSyncRemote(this._dio);

  final Dio _dio;
  static const _root = '/v1/learning/records';

  @override
  Future<LearningPull> pull({required int after, required int limit}) async {
    final response = await _dio.get<Map<String, dynamic>>(
      _root,
      queryParameters: {'after': after, 'limit': limit},
      options: Options(
        headers: {'Cache-Control': 'no-cache'},
        receiveTimeout: const Duration(seconds: 15),
      ),
    );
    return LearningPull.fromJson(response.data!);
  }

  @override
  Future<LearningPushResult> push(
    String accountId,
    int generation,
    List<LearningSyncChange> changes,
  ) async {
    final response = await _dio.post<Map<String, dynamic>>(
      _root,
      data: {
        'accountId': accountId,
        'generation': generation,
        'records': [for (final change in changes) change.toWire()],
      },
      options: Options(
        sendTimeout: const Duration(seconds: 15),
        receiveTimeout: const Duration(seconds: 15),
      ),
    );
    return LearningPushResult.fromJson(response.data!);
  }

  @override
  Future<int> erase(LearningWipe wipe) async {
    final response = await _dio.post<Map<String, dynamic>>(
      '$_root/clear',
      data: {'accountId': wipe.accountId, 'generation': wipe.generation},
      options: Options(receiveTimeout: const Duration(seconds: 15)),
    );
    return response.data!['generation'] as int;
  }
}

class LearningSyncService {
  LearningSyncService({
    required this.journal,
    required this.remote,
    required this.remoteEnabled,
  });

  final LearningSyncJournal journal;
  final LearningSyncRemote remote;
  final bool remoteEnabled;
  final _log = AppLogger.get('learning-sync');

  Future<void>? _running;

  Future<void> syncNow() {
    if (!remoteEnabled) return Future.value();
    final running = _running;
    if (running != null) return running;
    final next = journal.runExclusive(_run).whenComplete(() => _running = null);
    _running = next;
    return next;
  }

  Future<void> _run() async {
    try {
      final cursor = await journal.cursor();
      final handshake = await remote.pull(after: cursor, limit: 1);
      final wipe = await journal.pendingWipe();
      if (wipe != null) {
        if (handshake.accountId != wipe.accountId) {
          throw StateError('请重新连接发起清除的学习账号');
        }
        final generation = await remote.erase(wipe);
        if (generation == wipe.generation + 1) {
          await journal.finishWipe(wipe.accountId, generation);
        } else if (generation > wipe.generation + 1) {
          await journal.resetForAccount(wipe.accountId, generation);
        } else {
          throw StateError('云端没有确认清除学习数据');
        }
        await _pushPending(wipe.accountId, generation);
        await _pullChanges(wipe.accountId, generation);
        return;
      }
      await _reconcileAccount(handshake.accountId, handshake.generation);
      await _pushPending(handshake.accountId, handshake.generation);
      await _pullChanges(handshake.accountId, handshake.generation);
    } on Object catch (error, stack) {
      _log.warning('学习记录同步失败，保留本地发件箱稍后重试', error, stack);
      rethrow;
    }
  }

  Future<void> _reconcileAccount(String accountId, int generation) async {
    final current = await journal.accountId();
    if (current == null) {
      await journal.bindAccount(accountId, generation);
      await journal.seedExisting();
      await journal.markSeeded(accountId);
      return;
    }
    if (current != accountId || await journal.generation() != generation) {
      await journal.resetForAccount(accountId, generation);
      return;
    }
    if (await journal.seededAccountId() != accountId) {
      await journal.seedExisting();
      await journal.markSeeded(accountId);
    }
  }

  Future<void> _pushPending(String accountId, int generation) async {
    for (var round = 0; round < 20; round++) {
      final pending = await journal.pending();
      if (pending.isEmpty) return;
      final result = await remote.push(accountId, generation, pending);
      if (result.accountId != accountId) {
        throw StateError('学习账号在同步期间发生变化');
      }
      if (result.generation != generation) {
        throw StateError('学习数据在同步期间已被其他设备清除');
      }
      final byKey = {
        for (final record in result.authoritative)
          '${record.kind.wireName}/${record.id}': record,
      };
      for (final sent in pending) {
        final remoteRecord = byKey[sent.key];
        if (remoteRecord == null) {
          throw StateError('云端没有确认发送的学习记录');
        }
        await journal.acknowledge(sent, remoteRecord);
      }
    }
    throw StateError('本地学习记录持续变化，暂时无法完成一轮同步');
  }

  Future<void> _pullChanges(String accountId, int generation) async {
    var cursor = await journal.cursor();
    var hasMore = true;
    while (hasMore) {
      final page = await remote.pull(after: cursor, limit: 200);
      if (page.accountId != accountId) {
        throw StateError('学习账号在同步期间发生变化');
      }
      if (page.generation != generation) {
        throw StateError('学习数据在同步期间已被其他设备清除');
      }
      for (final record in page.records) {
        await journal.applyPulled(record);
      }
      await journal.setCursor(page.cursor);
      cursor = page.cursor;
      hasMore = page.hasMore;
    }
  }

  Future<bool> eraseAccount() => journal.runExclusive(() async {
    await journal.prepareWipe(remoteEnabled: remoteEnabled);
    if (await journal.pendingWipe() == null) return true;
    try {
      await _run();
    } on Object catch (error, stack) {
      _log.warning('云端学习记录待联网清除', error, stack);
    }
    return await journal.pendingWipe() == null;
  });
}

final learningSyncOutboxCountProvider = StreamProvider<int>(
  (ref) => ref.watch(learningSyncJournalProvider).watchPendingCount(),
);

final learningSyncServiceProvider = Provider<LearningSyncService>((ref) {
  return LearningSyncService(
    journal: ref.watch(learningSyncJournalProvider),
    remote: DioLearningSyncRemote(ref.watch(dioProvider)),
    remoteEnabled: ref.watch(serviceModeProvider) == ServiceMode.remote,
  );
});
