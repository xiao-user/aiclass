import 'package:sembast/sembast.dart';

import '../../../core/storage/app_database.dart';
import '../domain/kp_mastery.dart';
import '../domain/learning_repository.dart';
import '../domain/mastery_model.dart';
import '../domain/practice_record.dart';

class LocalLearningRepository implements LearningRepository {
  LocalLearningRepository(this._database);

  final AppDatabase _database;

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
        }
      });

  @override
  Future<void> addRecord(PracticeRecord record) =>
      AppDatabase.practiceRecords.record(record.id).put(_db, {
        ...record.toJson(),
        _sortField: record.at.millisecondsSinceEpoch,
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
  }) async {
    final count = await AppDatabase.practiceRecords.count(
      _db,
      filter: Filter.and([
        Filter.equals('problemId', problemId),
        Filter.greaterThanOrEquals(_sortField, since.millisecondsSinceEpoch),
        Filter.notEquals('outcome', PracticeOutcome.skipped.name),
      ]),
    );
    return count > 0;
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
