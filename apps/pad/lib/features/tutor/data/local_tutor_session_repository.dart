import 'package:sembast/sembast.dart';

import '../../../core/storage/app_database.dart';
import '../../../core/utils/clock.dart';
import '../../../core/utils/ids.dart';
import '../../../shared/domain/problem.dart';
import '../../../shared/ink/ink_controller.dart';
import '../../../shared/ink/ink_models.dart';
import '../domain/tutor_repositories.dart';
import '../domain/tutor_session.dart';

/// 讲题会话保存在本地 sembast。额外写入 `_startedAtMs` 字段用于排序和按时间查询。
class LocalTutorSessionRepository implements TutorSessionRepository {
  LocalTutorSessionRepository(this._database, this._clock);

  final AppDatabase _database;
  final Clock _clock;

  static const _sortField = '_startedAtMs';

  Database get _db => _database.db;

  @override
  Future<TutorSession> create(Problem problem) async {
    final now = _clock.now();
    final session = TutorSession(
      id: newId(),
      problem: problem,
      startedAt: now,
      updatedAt: now,
    );
    await save(session);
    return session;
  }

  @override
  Future<TutorSession?> get(String id) async {
    final json = await AppDatabase.tutorSessions.record(id).get(_db);
    return json == null ? null : TutorSession.fromJson(json);
  }

  @override
  Future<void> save(TutorSession session) =>
      AppDatabase.tutorSessions.record(session.id).put(_db, {
        ...session.toJson(),
        _sortField: session.startedAt.millisecondsSinceEpoch,
      });

  @override
  Stream<List<TutorSession>> watchRecent({int limit = 30}) => AppDatabase
      .tutorSessions
      .query(
        finder: Finder(
          sortOrders: [SortOrder(_sortField, false)],
          limit: limit,
        ),
      )
      .onSnapshots(_db)
      .map(
        (records) => [for (final r in records) TutorSession.fromJson(r.value)],
      );

  @override
  Future<List<TutorSession>> startedSince(DateTime since) async {
    final records = await AppDatabase.tutorSessions.find(
      _db,
      finder: Finder(
        filter: Filter.greaterThanOrEquals(
          _sortField,
          since.millisecondsSinceEpoch,
        ),
      ),
    );
    return [for (final r in records) TutorSession.fromJson(r.value)];
  }

  @override
  Future<List<InkStroke>> loadScratch(String sessionId) async {
    final json = await AppDatabase.scratchpads.record(sessionId).get(_db);
    final strokes = json?['strokes'] as List<dynamic>?;
    return strokes == null ? const [] : InkController.strokesFromJson(strokes);
  }

  @override
  Future<void> saveScratch(String sessionId, List<InkStroke> strokes) =>
      AppDatabase.scratchpads.record(sessionId).put(_db, {
        'strokes': [for (final s in strokes) s.toJson()],
      });
}
