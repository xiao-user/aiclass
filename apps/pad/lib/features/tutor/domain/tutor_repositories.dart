import '../../../shared/domain/enums.dart';
import '../../../shared/domain/problem.dart';
import '../../../shared/ink/ink_models.dart';
import 'tutor_protocol.dart';
import 'tutor_session.dart';

abstract interface class TutorRepository {
  Stream<TutorEvent> explainProblem({
    required String sessionId,
    required Problem problem,
    required TutorContext context,
  });

  Stream<TutorEvent> startSession({
    required String sessionId,
    required Problem problem,
    required TutorContext context,
  });

  Stream<TutorEvent> sendInput({
    required String sessionId,
    required StudentInput input,
    String? eventId,
  });

  Future<void> restore({
    required String sessionId,
    required Problem problem,
    required TutorContext context,
    required List<StudentInput> history,
    List<TutorConversationMessage> conversation = const [],
  });

  Future<void> cancel(String sessionId);

  Future<void> prepare({
    required Problem problem,
    required Grade grade,
    TutorContext? context,
  });
}

abstract interface class TutorSessionRepository {
  Future<TutorSession> create(Problem problem);

  Future<TutorSession?> get(String id);

  Future<void> save(TutorSession session);

  Stream<List<TutorSession>> watchRecent({int limit = 30});

  Future<List<TutorSession>> startedSince(DateTime since);

  Future<List<InkStroke>> loadScratch(String sessionId);

  Future<void> saveScratch(String sessionId, List<InkStroke> strokes);
}
