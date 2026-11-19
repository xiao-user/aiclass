import 'dart:async';

import 'package:aiclass_pad/features/tutor/domain/tutor_protocol.dart';
import 'package:aiclass_pad/features/tutor/domain/tutor_repositories.dart';
import 'package:aiclass_pad/features/tutor/domain/tutor_session.dart';
import 'package:aiclass_pad/shared/domain/enums.dart';
import 'package:aiclass_pad/shared/domain/problem.dart';

class FakeTutor implements TutorRepository {
  final explanationProblems = <Problem>[];
  @override
  Stream<TutorEvent> explainProblem({
    required String sessionId,
    required Problem problem,
    required TutorContext context,
  }) {
    explanationProblems.add(problem);
    return sendInput(
      sessionId: sessionId,
      input: const StudentInput.command(command: TutorCommand.showExplanation),
    );
  }

  final requests = <StudentInput>[];
  final streams = <StreamController<TutorEvent>>[];

  final cancelled = <int>[];

  StreamController<TutorEvent> get last => streams.last;

  @override
  Stream<TutorEvent> sendInput({
    required String sessionId,
    required StudentInput input,
    String? eventId,
  }) {
    requests.add(input);
    final index = streams.length;
    final controller = StreamController<TutorEvent>(
      onCancel: () => cancelled.add(index),
    );
    streams.add(controller);
    return controller.stream;
  }

  @override
  Stream<TutorEvent> startSession({
    required String sessionId,
    required Problem problem,
    required TutorContext context,
  }) => const Stream.empty();

  @override
  Future<void> cancel(String sessionId) async {}

  @override
  Future<void> prepare({
    required Problem problem,
    required Grade grade,
    TutorContext? context,
  }) async {}

  @override
  Future<void> restore({
    required String sessionId,
    required Problem problem,
    required TutorContext context,
    required List<StudentInput> history,
    List<TutorConversationMessage> conversation = const [],
  }) async {}
}
