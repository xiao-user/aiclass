import 'dart:async';

import 'package:aiclass_pad/core/storage/app_database.dart';
import 'package:aiclass_pad/core/utils/clock.dart';
import 'package:aiclass_pad/features/learning/data/learning_sync_journal.dart';
import 'package:aiclass_pad/features/learning/data/learning_sync_service.dart';
import 'package:aiclass_pad/features/learning/data/local_learning_repository.dart';
import 'package:aiclass_pad/features/learning/learning.dart';
import 'package:aiclass_pad/features/mistakes/data/local_mistake_repository.dart';
import 'package:aiclass_pad/features/mistakes/mistakes.dart';
import 'package:aiclass_pad/features/review/review.dart';
import 'package:aiclass_pad/shared/domain/enums.dart';
import 'package:aiclass_pad/shared/domain/problem.dart';
import 'package:flutter_test/flutter_test.dart';

class _MemoryRemote implements LearningSyncRemote {
  String accountId = 'student-a';
  bool failPush = false;
  bool failErase = false;
  bool loseEraseResponse = false;
  Future<void> Function()? beforePull;
  int _sequence = 0;
  final Map<String, Map<String, RemoteLearningRecord>> _records = {};
  final Map<String, int> _generations = {};

  int get generation => _generations[accountId] ?? 0;
  Map<String, RemoteLearningRecord> get records =>
      _records.putIfAbsent(accountId, () => {});

  @override
  Future<LearningPull> pull({required int after, required int limit}) async {
    await beforePull?.call();
    final all = records.values.toList()
      ..sort((a, b) => a.serverSeq.compareTo(b.serverSeq));
    final remaining = all.where((record) => record.serverSeq > after).toList();
    final page = remaining.take(limit).toList();
    return LearningPull(
      accountId: accountId,
      generation: generation,
      records: page,
      cursor: page.isEmpty ? after : page.last.serverSeq,
      hasMore: remaining.length > limit,
    );
  }

  @override
  Future<LearningPushResult> push(
    String expectedAccount,
    int expectedGeneration,
    List<LearningSyncChange> changes,
  ) async {
    if (failPush) throw StateError('offline');
    if (expectedAccount != accountId || expectedGeneration != generation) {
      throw StateError('account or generation changed');
    }
    final authoritative = <RemoteLearningRecord>[];
    for (final change in changes) {
      final key = change.key;
      final existing = records[key];
      if (existing == null || change.updatedAt.isAfter(existing.updatedAt)) {
        final stored = RemoteLearningRecord(
          kind: change.kind,
          id: change.id,
          updatedAt: change.updatedAt,
          deleted: change.deleted,
          payload: change.payload,
          serverSeq: ++_sequence,
        );
        records[key] = stored;
        authoritative.add(stored);
      } else {
        authoritative.add(existing);
      }
    }
    return LearningPushResult(
      accountId: accountId,
      generation: generation,
      authoritative: authoritative,
    );
  }

  @override
  Future<int> erase(LearningWipe wipe) async {
    if (failErase) throw StateError('offline');
    if (wipe.accountId != accountId || wipe.generation > generation) {
      throw StateError('account or generation changed');
    }
    if (wipe.generation < generation) return generation;
    records.clear();
    _generations[accountId] = generation + 1;
    if (loseEraseResponse) throw StateError('lost response');
    return generation;
  }
}

class _Device {
  _Device(this.database)
    : journal = LearningSyncJournal(database, const Clock()) {
    learning = LocalLearningRepository(database, sync: journal);
    mistakes = LocalMistakeRepository(database, sync: journal);
  }

  final AppDatabase database;
  final LearningSyncJournal journal;
  late final LocalLearningRepository learning;
  late final LocalMistakeRepository mistakes;

  LearningSyncService service(LearningSyncRemote remote) => LearningSyncService(
    journal: journal,
    remote: remote,
    remoteEnabled: true,
  );
}

PracticeRecord _practice(String id, {DateTime? at}) => PracticeRecord(
  id: id,
  problemId: 'problem-$id',
  kpIds: const ['m7a-rational'],
  outcome: PracticeOutcome.independent,
  difficulty: 2,
  type: ProblemType.choice,
  source: PracticeSource.recommend,
  at: at ?? DateTime.utc(2026, 12, 7, 8),
);

MistakeEntry _mistake(String id) => MistakeEntry(
  id: id,
  problem: Problem(id: 'problem-$id', stem: '计算 $id'),
  source: MistakeSource.practice,
  finalAnswer: '42',
  createdAt: DateTime.utc(2026, 12, 7, 9),
  review: ReviewState(dueAt: DateTime.utc(2026, 12, 8)),
);

void main() {
  test('练习、掌握度和错题写入会原子进入发件箱，删除保留墓碑', () async {
    final database = await AppDatabase.inMemory();
    addTearDown(database.db.close);
    final device = _Device(database);
    const mastery = KpMastery(kpId: 'm7a-rational', theta: 0.6, n: 2);
    final practice = _practice('practice-1');
    final mistake = _mistake('mistake-1');

    await device.learning.saveMastery([mastery]);
    await device.learning.addRecord(practice);
    await device.mistakes.save(mistake);

    final pending = await device.journal.pending();
    expect(pending, hasLength(3));
    expect(pending.map((change) => change.kind).toSet(), {
      LearningRecordKind.practiceRecord,
      LearningRecordKind.kpMastery,
      LearningRecordKind.mistake,
    });
    expect(pending.map((change) => change.updatedAt).toSet(), hasLength(3));

    await device.mistakes.delete(mistake.id);
    final deleted = (await device.journal.pending()).singleWhere(
      (change) => change.kind == LearningRecordKind.mistake,
    );
    expect(deleted.deleted, isTrue);
    expect(deleted.payload, isNull);
    expect(await device.mistakes.getById(mistake.id), isNull);
  });

  test('同一学生在第二台设备恢复，切换学生后严格隔离并可切回', () async {
    final first = _Device(await AppDatabase.inMemory());
    final second = _Device(await AppDatabase.inMemory());
    addTearDown(first.database.db.close);
    addTearDown(second.database.db.close);
    final remote = _MemoryRemote();
    final practice = _practice('shared');
    const mastery = KpMastery(kpId: 'm7a-rational', theta: 0.8, n: 3);
    await first.learning.saveActivity(practice, [mastery]);

    await first.service(remote).syncNow();
    expect(await first.journal.pendingCount(), 0);
    expect(remote.records, hasLength(2));

    await second.service(remote).syncNow();
    expect(await second.learning.recordById(practice.id), practice);
    expect((await second.learning.loadMastery())[mastery.kpId], mastery);

    remote.accountId = 'student-b';
    await second.service(remote).syncNow();
    expect(await second.learning.recordById(practice.id), isNull);
    expect(await second.learning.loadMastery(), isEmpty);

    remote.accountId = 'student-a';
    await second.service(remote).syncNow();
    expect(await second.learning.recordById(practice.id), practice);
    expect((await second.learning.loadMastery())[mastery.kpId], mastery);
  });

  test('上传失败保留本地发件箱，恢复联网后自动补交', () async {
    final device = _Device(await AppDatabase.inMemory());
    addTearDown(device.database.db.close);
    final remote = _MemoryRemote()..failPush = true;
    await device.learning.addRecord(_practice('offline'));

    await expectLater(device.service(remote).syncNow(), throwsStateError);
    expect(await device.journal.pendingCount(), 1);
    expect(await device.learning.recordById('offline'), isNotNull);

    remote.failPush = false;
    await device.service(remote).syncNow();
    expect(await device.journal.pendingCount(), 0);
    expect(remote.records, contains('practiceRecord/offline'));
  });

  test('错题删除通过墓碑同步，另一台设备不会重新出现', () async {
    final first = _Device(await AppDatabase.inMemory());
    final second = _Device(await AppDatabase.inMemory());
    addTearDown(first.database.db.close);
    addTearDown(second.database.db.close);
    final remote = _MemoryRemote();
    final mistake = _mistake('delete-me');
    await first.mistakes.save(mistake);
    await first.service(remote).syncNow();
    await second.service(remote).syncNow();
    expect(await second.mistakes.getById(mistake.id), mistake);

    await first.mistakes.delete(mistake.id);
    await first.service(remote).syncNow();
    await second.service(remote).syncNow();

    expect(await second.mistakes.getById(mistake.id), isNull);
    expect(remote.records['mistake/delete-me']!.deleted, isTrue);
  });

  test('断网清除先清本地并保留云端清除意图，联网后完成且不会回灌', () async {
    final device = _Device(await AppDatabase.inMemory());
    addTearDown(device.database.db.close);
    final remote = _MemoryRemote();
    final practice = _practice('wipe-me');
    await device.learning.addRecord(practice);
    await device.service(remote).syncNow();
    expect(remote.records, isNotEmpty);

    remote.failErase = true;
    await device.service(remote).eraseAccount();
    expect(await device.learning.recordById(practice.id), isNull);
    expect(await device.journal.pendingWipe(), isNotNull);
    expect(remote.records, isNotEmpty);

    remote.failErase = false;
    await device.service(remote).syncNow();
    expect(await device.journal.pendingWipe(), isNull);
    expect(remote.records, isEmpty);
    expect(await device.learning.recordById(practice.id), isNull);
  });

  test('账号清除推进同步代次，离线旧设备不能把已清除数据重新上传', () async {
    final first = _Device(await AppDatabase.inMemory());
    final second = _Device(await AppDatabase.inMemory());
    addTearDown(first.database.db.close);
    addTearDown(second.database.db.close);
    final remote = _MemoryRemote();
    final original = _practice('original');
    await first.learning.addRecord(original);
    await first.service(remote).syncNow();
    await second.service(remote).syncNow();

    await second.learning.addRecord(_practice('stale-offline'));
    await first.service(remote).eraseAccount();
    expect(await first.journal.pendingWipe(), isNull);
    expect(remote.records, isEmpty);

    await second.service(remote).syncNow();
    expect(await second.learning.recordById(original.id), isNull);
    expect(await second.learning.recordById('stale-offline'), isNull);
    expect(remote.records, isEmpty);
  });

  test('待清除请求只作用于原账号，且保留清除后的本机记录', () async {
    final first = _Device(await AppDatabase.inMemory());
    final second = _Device(await AppDatabase.inMemory());
    addTearDown(first.database.db.close);
    addTearDown(second.database.db.close);
    final remote = _MemoryRemote();
    await first.learning.addRecord(_practice('before-clear'));
    await first.service(remote).syncNow();
    remote.failErase = true;
    expect(await first.service(remote).eraseAccount(), isFalse);
    final fresh = _practice('after-clear');
    await first.learning.addRecord(fresh);

    remote.accountId = 'student-b';
    remote.failErase = false;
    await second.learning.addRecord(_practice('other-student'));
    await second.service(remote).syncNow();
    await expectLater(first.service(remote).syncNow(), throwsStateError);
    expect(remote.generation, 0);
    expect(remote.records.keys, ['practiceRecord/other-student']);
    expect(await first.learning.recordById(fresh.id), fresh);

    remote.accountId = 'student-a';
    await first.service(remote).syncNow();
    expect(remote.records.keys, ['practiceRecord/after-clear']);
    expect(await first.learning.recordById(fresh.id), fresh);
    expect(await first.journal.pendingWipe(), isNull);
    expect(await first.journal.pendingCount(), 0);
  });

  test('清空确认丢失后重试保留其他设备在清空后提交的记录', () async {
    final first = _Device(await AppDatabase.inMemory());
    final second = _Device(await AppDatabase.inMemory());
    addTearDown(first.database.db.close);
    addTearDown(second.database.db.close);
    final remote = _MemoryRemote();
    await first.service(remote).syncNow();
    remote.loseEraseResponse = true;
    expect(await first.service(remote).eraseAccount(), isFalse);
    await second.learning.addRecord(_practice('after-clear'));
    await second.service(remote).syncNow();

    await first.service(remote).syncNow();
    expect(remote.generation, 1);
    expect(await first.journal.pendingWipe(), isNull);
    expect(await first.learning.recordById('after-clear'), isNotNull);
  });

  test('清除等待旧凭据的同步结束，旧记录不会在之后回灌', () async {
    final device = _Device(await AppDatabase.inMemory());
    addTearDown(device.database.db.close);
    final remote = _MemoryRemote();
    await device.learning.addRecord(_practice('old'));
    await device.service(remote).syncNow();
    final entered = Completer<void>();
    final release = Completer<void>();
    remote.beforePull = () {
      remote.beforePull = null;
      entered.complete();
      return release.future;
    };
    final sync = device.service(remote).syncNow();
    await entered.future;
    final clear = device.service(remote).eraseAccount();
    release.complete();
    await sync;
    expect(await clear, isTrue);
    expect(await device.learning.recordById('old'), isNull);
    expect(remote.records, isEmpty);
  });
}
