import 'package:sembast/sembast.dart';

import '../../../core/storage/app_database.dart';
import '../../learning/learning.dart';
import '../domain/mistake_entry.dart';
import '../domain/mistake_repository.dart';

class LocalMistakeRepository implements MistakeRepository {
  LocalMistakeRepository(this._database, {this.sync});

  final AppDatabase _database;
  final LearningSyncJournal? sync;

  static const _sortField = '_createdAtMs';

  Database get _db => _database.db;

  static MistakeEntry _decode(RecordSnapshot<String, Map<String, Object?>> r) =>
      MistakeEntry.fromJson(r.value);

  @override
  Stream<List<MistakeEntry>> watchAll() => AppDatabase.mistakes
      .query(finder: Finder(sortOrders: [SortOrder(_sortField, false)]))
      .onSnapshots(_db)
      .map((records) => records.map(_decode).toList(growable: false));

  @override
  Future<List<MistakeEntry>> getAll() async {
    final records = await AppDatabase.mistakes.find(
      _db,
      finder: Finder(sortOrders: [SortOrder(_sortField, false)]),
    );
    return records.map(_decode).toList(growable: false);
  }

  @override
  Stream<MistakeEntry?> watchById(String id) => AppDatabase.mistakes
      .record(id)
      .onSnapshot(_db)
      .map((r) => r == null ? null : _decode(r));

  @override
  Future<MistakeEntry?> getById(String id) async {
    final json = await AppDatabase.mistakes.record(id).get(_db);
    return json == null ? null : MistakeEntry.fromJson(json);
  }

  @override
  Future<void> save(MistakeEntry entry) => _db.transaction((txn) async {
    final json = entry.toJson();
    await AppDatabase.mistakes.record(entry.id).put(txn, {
      ...json,
      _sortField: entry.createdAt.millisecondsSinceEpoch,
    });
    await sync?.record(
      txn,
      kind: LearningRecordKind.mistake,
      id: entry.id,
      payload: json,
    );
  });

  @override
  Future<void> delete(String id) => _db.transaction((txn) async {
    await AppDatabase.mistakes.record(id).delete(txn);
    await sync?.delete(txn, kind: LearningRecordKind.mistake, id: id);
  });
}
