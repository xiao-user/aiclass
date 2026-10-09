import 'practice_session.dart';

/// 进行中那一组练习的本地存储（最多一条）。
abstract interface class PracticeSessionRepository {
  Future<PracticeSession?> loadCurrent();

  Future<void> save(PracticeSession session);

  Future<void> clear();
}
