import 'package:sembast/sembast.dart';

import '../../../core/storage/app_database.dart';
import '../domain/kp_mastery.dart';
import '../domain/learning_repository.dart';
import '../domain/mastery_model.dart';
import '../domain/practice_record.dart';
import 'learning_sync_journal.dart';

class LocalLearningRepository implements LearningRepository {
  LocalLearningRepository(this._database, {this.sync});

  final AppDatabase _database;
  final LearningSyncJournal? sync;

  static const _sortField = '_atMs';

  Database get _db => _database.db;

  static Map<String, KpMastery> _toMap(
    List<RecordSnapshot<String, Map<String, Object?>>> records,
  ) => {for (final r in records) r.key: KpMastery.fromJson(r.value)};

  @override
  Stream<Map<String, KpMastery>> watchMastery() =>
      AppDatabase.kpMastery.query().onSnapshots(_db).map(_toMap);

  @override
  Future<Map<String, KpMastery>> loadMastery() async =>
      _toMap(await AppDatabase.kpMastery.find(_db));

  @override
  Future<void> saveMastery(Iterable<KpMastery> items) =>
      _db.transaction((txn) async {
        for (final m in items) {
          await AppDatabase.kpMastery.record(m.kpId).put(txn, m.toJson());
          await sync?.record(
            txn,
            kind: LearningRecordKind.kpMastery,
            id: m.kpId,
            payload: m.toJson(),
          );
        }
      });

  @override
  Future<void> addRecord(PracticeRecord record) => _db.transaction((txn) async {
    final json = record.toJson();
    await AppDatabase.practiceRecords.record(record.id).put(txn, {
      ...json,
      _sortField: record.at.millisecondsSinceEpoch,
    });
    await sync?.record(
      txn,
      kind: LearningRecordKind.practiceRecord,
      id: record.id,
      payload: json,
    );
  });

  @override
  Future<PracticeRecord?> recordById(String id) async {
    final json = await AppDatabase.practiceRecords.record(id).get(_db);
    return json == null ? null : PracticeRecord.fromJson(json);
  }

  @override
  Future<void> saveActivity(
    PracticeRecord record,
    Iterable<KpMastery> changes,
  ) => _db.transaction((txn) async {
    final json = record.toJson();
    await AppDatabase.practiceRecords.record(record.id).put(txn, {
      ...json,
      _sortField: record.at.millisecondsSinceEpoch,
    });
    await sync?.record(
      txn,
      kind: LearningRecordKind.practiceRecord,
      id: record.id,
      payload: json,
    );
    for (final m in changes) {
      await AppDatabase.kpMastery.record(m.kpId).put(txn, m.toJson());
      await sync?.record(
        txn,
        kind: LearningRecordKind.kpMastery,
        id: m.kpId,
        payload: m.toJson(),
      );
    }
  });

  Finder _latest(int limit) =>
      Finder(sortOrders: [SortOrder(_sortField, false)], limit: limit);

  @override
  Future<List<PracticeRecord>> recentRecords({int limit = 100}) async {
    final records = await AppDatabase.practiceRecords.find(
      _db,
      finder: _latest(limit),
    );
    return records
        .map((r) => PracticeRecord.fromJson(r.value))
        .toList(growable: false);
  }

  @override
  Future<bool> hasEvidenceFor(
    String problemId, {
    required DateTime since,
    EvidenceKind kind = EvidenceKind.objective,
  }) async {
    final count = await AppDatabase.practiceRecords.count(
      _db,
      filter: Filter.and([
        Filter.equals('problemId', problemId),
        Filter.greaterThanOrEquals(_sortField, since.millisecondsSinceEpoch),
        Filter.notEquals('outcome', PracticeOutcome.skipped.name),
        Filter.notEquals('evidenceApplied', false),
        Filter.notEquals('evidenceKind', EvidenceKind.activityOnly.name),
        if (kind == EvidenceKind.objective)
          Filter.notEquals('evidenceKind', EvidenceKind.selfAssessment.name),
      ]),
    );
    return count > 0;
  }

  @override
  Future<List<PracticeRecord>> skillRecords() async {
    final records = await AppDatabase.practiceRecords.find(
      _db,
      finder: Finder(
        filter: Filter.custom((r) {
          final skills = (r.value as Map?)?['skills'];
          return skills is List && skills.isNotEmpty;
        }),
        sortOrders: [SortOrder(_sortField)],
      ),
    );
    return records
        .map((r) => PracticeRecord.fromJson(r.value))
        .toList(growable: false);
  }

  @override
  Future<Set<String>> recentProblemIds({int limit = 500}) async {
    final records = await AppDatabase.practiceRecords.find(
      _db,
      finder: _latest(limit),
    );
    return {for (final r in records) r.value['problemId']! as String};
  }
}
