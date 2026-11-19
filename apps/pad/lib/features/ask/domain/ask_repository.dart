import '../../tutor/domain/tutor_protocol.dart';
import 'ask_models.dart';

abstract interface class AskRepository {
  Future<bool> restore({
    required String sessionId,
    required String question,
    required AskContext context,
    required List<StudentInput> history,
  });

  Stream<TutorEvent> startSession({
    required String sessionId,
    required String question,
    required AskContext context,
  });

  Stream<TutorEvent> sendInput({
    required String sessionId,
    required StudentInput input,
    String? eventId,
  });

  Future<void> cancel(String sessionId);
}
