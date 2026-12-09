import 'package:sembast/sembast.dart';

import '../../../core/storage/app_database.dart';
import '../../../core/utils/clock.dart';

typedef LearningWipe = ({String accountId, int generation});

enum LearningRecordKind {
  practiceRecord('practiceRecord'),
  kpMastery('kpMastery'),
  mistake('mistake');

  const LearningRecordKind(this.wireName);

  final String wireName;

  static LearningRecordKind fromWire(String value) =>
      values.firstWhere((kind) => kind.wireName == value);
}

class LearningSyncChange {
  const LearningSyncChange({
    required this.kind,
    required this.id,
    required this.updatedAt,
    required this.deleted,
    required this.payload,
  });

  final LearningRecordKind kind;
  final String id;
  final DateTime updatedAt;
  final bool deleted;
  final Map<String, Object?>? payload;

  String get key => '${kind.wireName}/$id';

  Map<String, Object?> toWire() => {
    'kind': kind.wireName,
    'id': id,
    'updatedAt': updatedAt.toUtc().toIso8601String(),
    'deleted': deleted,
    if (!deleted) 'payload': payload,
  };

  static LearningSyncChange fromStorage(
    String key,
    Map<String, Object?> json,
  ) => LearningSyncChange(
    kind: LearningRecordKind.fromWire(json['kind']! as String),
    id: json['id']! as String,
    updatedAt: DateTime.parse(json['updatedAt']! as String).toUtc(),
    deleted: json['deleted'] == true,
    payload: switch (json['payload']) {
      final Map<Object?, Object?> value => value.cast<String, Object?>(),
      _ => null,
    },
  );
}

class RemoteLearningRecord {
  const RemoteLearningRecord({
    required this.kind,
    required this.id,
    required this.updatedAt,
    required this.deleted,
    required this.payload,
    required this.serverSeq,
  });

  final LearningRecordKind kind;
  final String id;
  final DateTime updatedAt;
  final bool deleted;
  final Map<String, Object?>? payload;
  final int serverSeq;

  factory RemoteLearningRecord.fromJson(Map<String, dynamic> json) =>
      RemoteLearningRecord(
        kind: LearningRecordKind.fromWire(json['kind']! as String),
        id: json['id']! as String,
        updatedAt: DateTime.fromMicrosecondsSinceEpoch(
          json['updatedAt']! as int,
          isUtc: true,
        ),
        deleted: json['deleted'] == true,
        payload: switch (json['payload']) {
          final Map<dynamic, dynamic> value => value.cast<String, Object?>(),
          _ => null,
        },
        serverSeq: json['serverSeq']! as int,
      );
}

class LearningPull {
  const LearningPull({
    required this.accountId,
    required this.generation,
    required this.records,
    required this.cursor,
    required this.hasMore,
  });

  final String accountId;
  final int generation;
  final List<RemoteLearningRecord> records;
  final int cursor;
  final bool hasMore;

  factory LearningPull.fromJson(Map<String, dynamic> json) => LearningPull(
    accountId: json['accountId']! as String,
    generation: json['generation'] as int? ?? 0,
    records: [
      for (final record in (json['records'] as List? ?? const []))
        RemoteLearningRecord.fromJson((record as Map).cast<String, dynamic>()),
    ],
    cursor: json['cursor']! as int,
    hasMore: json['hasMore'] == true,
  );
}

class LearningPushResult {
  const LearningPushResult({
    required this.accountId,
    required this.generation,
    required this.authoritative,
  });

  final String accountId;
  final int generation;
  final List<RemoteLearningRecord> authoritative;

  factory LearningPushResult.fromJson(Map<String, dynamic> json) =>
      LearningPushResult(
        accountId: json['accountId']! as String,
        generation: json['generation'] as int? ?? 0,
        authoritative: [
          for (final record in (json['authoritative'] as List? ?? const []))
            RemoteLearningRecord.fromJson(
              (record as Map).cast<String, dynamic>(),
            ),
        ],
      );
}

class LearningSyncJournal {
  LearningSyncJournal(this.database, this.clock);

  final AppDatabase database;
  final Clock clock;
  Future<void> _queue = Future.value();

  static const _accountIdKey = 'accountId';
  static const _generationKey = 'generation';
  static const _cursorKey = 'cursor';
  static const _seededAccountKey = 'seededAccountId';
  static const _lastMutationKey = 'lastMutationMicros';
  static const _wipePendingKey = 'wipePending';

  Future<T> runExclusive<T>(Future<T> Function() action) {
    final result = _queue.then((_) => action());
    _queue = result.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    return result;
  }

  Future<void> record(
    DatabaseClient client, {
    required LearningRecordKind kind,
    required String id,
    required Map<String, Object?> payload,
  }) => _write(client, kind: kind, id: id, deleted: false, payload: payload);

  Future<void> delete(
    DatabaseClient client, {
    required LearningRecordKind kind,
    required String id,
  }) => _write(client, kind: kind, id: id, deleted: true, payload: null);

  Future<void> _write(
    DatabaseClient client, {
    required LearningRecordKind kind,
    required String id,
    required bool deleted,
    required Map<String, Object?>? payload,
  }) async {
    final state = await AppDatabase.learningSyncState
        .record(_lastMutationKey)
        .get(client);
    final last = state?['value'] as int? ?? 0;
    final next = [
      clock.now().toUtc().microsecondsSinceEpoch,
      last + 1,
    ].reduce((a, b) => a > b ? a : b);
    await AppDatabase.learningSyncState.record(_lastMutationKey).put(client, {
      'value': next,
    });
    final change = LearningSyncChange(
      kind: kind,
      id: id,
      updatedAt: DateTime.fromMicrosecondsSinceEpoch(next, isUtc: true),
      deleted: deleted,
      payload: payload,
    );
    await AppDatabase.learningOutbox.record(change.key).put(client, {
      'kind': kind.wireName,
      'id': id,
      'updatedAt': change.updatedAt.toIso8601String(),
      'deleted': deleted,
      'payload': ?payload,
    });
  }

  Future<List<LearningSyncChange>> pending({int limit = 100}) async {
    final records = await AppDatabase.learningOutbox.find(
      database.db,
      finder: Finder(limit: limit),
    );
    return records
        .map(
          (record) => LearningSyncChange.fromStorage(record.key, record.value),
        )
        .toList(growable: false);
  }

  Future<int> pendingCount() => AppDatabase.learningOutbox.count(database.db);

  Stream<int> watchPendingCount() => AppDatabase.learningOutbox
      .query()
      .onSnapshots(database.db)
      .map((records) => records.length);

  Future<String?> accountId() async =>
      (await AppDatabase.learningSyncState
              .record(_accountIdKey)
              .get(database.db))?['value']
          as String?;

  Future<int> cursor() async =>
      (await AppDatabase.learningSyncState
              .record(_cursorKey)
              .get(database.db))?['value']
          as int? ??
      0;

  Future<int> generation() async =>
      (await AppDatabase.learningSyncState
              .record(_generationKey)
              .get(database.db))?['value']
          as int? ??
      0;

  Future<String?> seededAccountId() async =>
      (await AppDatabase.learningSyncState
              .record(_seededAccountKey)
              .get(database.db))?['value']
          as String?;

  Future<void> bindAccount(String accountId, int generation) async {
    await database.db.transaction((transaction) async {
      await AppDatabase.learningSyncState.record(_accountIdKey).put(
        transaction,
        {'value': accountId},
      );
      await AppDatabase.learningSyncState.record(_generationKey).put(
        transaction,
        {'value': generation},
      );
      await AppDatabase.learningSyncState.record(_cursorKey).put(transaction, {
        'value': 0,
      });
    });
  }

  Future<void> setCursor(int cursor) => AppDatabase.learningSyncState
      .record(_cursorKey)
      .put(database.db, {'value': cursor});

  Future<void> markSeeded(String accountId) => AppDatabase.learningSyncState
      .record(_seededAccountKey)
      .put(database.db, {'value': accountId});

  Future<LearningWipe?> pendingWipe() async {
    final stored = await AppDatabase.learningSyncState
        .record(_wipePendingKey)
        .get(database.db);
    if (stored?['accountId'] case final String owner) {
      return (accountId: owner, generation: stored!['generation']! as int);
    }
    if (stored?['value'] == true) {
      final owner = await accountId();
      if (owner != null) {
        return (accountId: owner, generation: await generation());
      }
    }
    return null;
  }

  Future<void> prepareWipe({required bool remoteEnabled}) =>
      database.clearLearningData(
        updateSync: (transaction) async {
          final state = AppDatabase.learningSyncState;
          await AppDatabase.learningOutbox.delete(transaction);
          final owner = (await state
              .record(_accountIdKey)
              .get(transaction))?['value'];
          if (!remoteEnabled || owner is! String) {
            await state.delete(transaction);
            return;
          }
          final generation = (await state
              .record(_generationKey)
              .get(transaction))?['value'];
          await state.record(_cursorKey).put(transaction, {'value': 0});
          await state.record(_wipePendingKey).put(transaction, {
            'accountId': owner,
            'generation': generation ?? 0,
          });
        },
      );

  Future<void> finishWipe(String accountId, int generation) async {
    await database.db.transaction((transaction) async {
      await AppDatabase.learningSyncState.record(_accountIdKey).put(
        transaction,
        {'value': accountId},
      );
      await AppDatabase.learningSyncState.record(_generationKey).put(
        transaction,
        {'value': generation},
      );
      await AppDatabase.learningSyncState.record(_seededAccountKey).put(
        transaction,
        {'value': accountId},
      );
      await AppDatabase.learningSyncState.record(_cursorKey).put(transaction, {
        'value': 0,
      });
      await AppDatabase.learningSyncState
          .record(_wipePendingKey)
          .delete(transaction);
    });
  }

  Future<void> seedExisting() async {
    await database.db.transaction((transaction) async {
      for (final record in await AppDatabase.practiceRecords.find(
        transaction,
      )) {
        await this.record(
          transaction,
          kind: LearningRecordKind.practiceRecord,
          id: record.key,
          payload: record.value,
        );
      }
      for (final record in await AppDatabase.kpMastery.find(transaction)) {
        await this.record(
          transaction,
          kind: LearningRecordKind.kpMastery,
          id: record.key,
          payload: record.value,
        );
      }
      for (final record in await AppDatabase.mistakes.find(transaction)) {
        await this.record(
          transaction,
          kind: LearningRecordKind.mistake,
          id: record.key,
          payload: record.value,
        );
      }
    });
  }

  Future<void> resetForAccount(String accountId, int generation) =>
      database.clearLearningData(
        updateSync: (transaction) async {
          await AppDatabase.learningOutbox.delete(transaction);
          await AppDatabase.learningSyncState.delete(transaction);
          await AppDatabase.learningSyncState.record(_accountIdKey).put(
            transaction,
            {'value': accountId},
          );
          await AppDatabase.learningSyncState.record(_generationKey).put(
            transaction,
            {'value': generation},
          );
          await AppDatabase.learningSyncState.record(_seededAccountKey).put(
            transaction,
            {'value': accountId},
          );
        },
      );

  Future<bool> acknowledge(
    LearningSyncChange sent,
    RemoteLearningRecord remote,
  ) => database.db.transaction((transaction) async {
    final current = await AppDatabase.learningOutbox
        .record(sent.key)
        .get(transaction);
    if (current == null) return false;
    final latest = LearningSyncChange.fromStorage(sent.key, current);
    if (!latest.updatedAt.isAtSameMomentAs(sent.updatedAt) ||
        latest.deleted != sent.deleted) {
      return false;
    }
    await _apply(transaction, remote);
    await AppDatabase.learningOutbox.record(sent.key).delete(transaction);
    return true;
  });

  Future<bool> applyPulled(RemoteLearningRecord remote) =>
      database.db.transaction((transaction) async {
        final key = '${remote.kind.wireName}/${remote.id}';
        if (await AppDatabase.learningOutbox.record(key).get(transaction) !=
            null) {
          return false;
        }
        await _apply(transaction, remote);
        return true;
      });

  Future<void> _apply(
    DatabaseClient client,
    RemoteLearningRecord remote,
  ) async {
    switch (remote.kind) {
      case LearningRecordKind.practiceRecord:
        if (remote.deleted) {
          await AppDatabase.practiceRecords.record(remote.id).delete(client);
          return;
        }
        final payload = remote.payload!;
        final at = DateTime.parse(payload['at']! as String);
        await AppDatabase.practiceRecords.record(remote.id).put(client, {
          ...payload,
          '_atMs': at.millisecondsSinceEpoch,
        });
      case LearningRecordKind.kpMastery:
        if (remote.deleted) {
          await AppDatabase.kpMastery.record(remote.id).delete(client);
          return;
        }
        await AppDatabase.kpMastery
            .record(remote.id)
            .put(client, remote.payload!);
      case LearningRecordKind.mistake:
        if (remote.deleted) {
          await AppDatabase.mistakes.record(remote.id).delete(client);
          return;
        }
        final payload = remote.payload!;
        final createdAt = DateTime.parse(payload['createdAt']! as String);
        await AppDatabase.mistakes.record(remote.id).put(client, {
          ...payload,
          '_createdAtMs': createdAt.millisecondsSinceEpoch,
        });
    }
  }
}
