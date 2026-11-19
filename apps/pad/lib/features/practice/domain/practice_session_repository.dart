import 'practice_session.dart';

abstract interface class PracticeSessionRepository {
  Future<PracticeSession?> loadCurrent();

  Future<void> save(PracticeSession session);

  Future<void> clear();
}
