import 'package:sembast/sembast.dart';

import '../../../core/storage/app_database.dart';
import '../domain/practice_session.dart';
import '../domain/practice_session_repository.dart';

class LocalPracticeSessionRepository implements PracticeSessionRepository {
  LocalPracticeSessionRepository(this._database);

  final AppDatabase _database;

  static const _key = 'current';

  @override
  Future<PracticeSession?> loadCurrent() async {
    final json = await AppDatabase.practiceSessions
        .record(_key)
        .get(_database.db);
    if (json == null) return null;
    try {
      return PracticeSession.fromJson(json);
    } on Object {
      // 版本升级后读不懂的旧数据：丢掉，不让它卡住练习首页
      await clear();
      return null;
    }
  }

  @override
  Future<void> save(PracticeSession session) => AppDatabase.practiceSessions
      .record(_key)
      .put(_database.db, session.toJson());

  @override
  Future<void> clear() =>
      AppDatabase.practiceSessions.record(_key).delete(_database.db);
}
