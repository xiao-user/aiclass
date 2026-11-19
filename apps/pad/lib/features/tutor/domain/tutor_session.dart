import 'package:freezed_annotation/freezed_annotation.dart';

import '../../../shared/domain/enums.dart';
import '../../../shared/domain/problem.dart';
import 'tutor_block.dart';
import 'tutor_protocol.dart';

part 'tutor_session.freezed.dart';
part 'tutor_session.g.dart';

enum TurnRole { tutor, student }

@freezed
abstract class TutorTurn with _$TutorTurn {
  const factory TutorTurn({
    required String id,
    required TurnRole role,
    @Default(<TutorBlock>[]) List<TutorBlock> blocks,
    StudentInput? input,

    String? displayText,
    @Default(false) bool streaming,

    @Default(false) bool interrupted,
  }) = _TutorTurn;

  factory TutorTurn.fromJson(Map<String, dynamic> json) =>
      _$TutorTurnFromJson(json);
}

@freezed
abstract class TutorSession with _$TutorSession {
  const factory TutorSession({
    required String id,
    required Problem problem,
    @Default(<TutorTurn>[]) List<TutorTurn> turns,
    @Default(TutorPhase.understand) TutorPhase phase,
    @Default(AwaitingInput()) AwaitingInput awaiting,
    @Default(HintState()) HintState hint,

    TutorProgress? progress,
    SessionOutcome? outcome,

    String? mistakeId,
    @Default(false) bool fromPractice,
    required DateTime startedAt,
    DateTime? updatedAt,
    DateTime? completedAt,
    @Default(false) bool abandoned,
    TutorContext? context,
    @Default(false) bool completionRecorded,
  }) = _TutorSession;

  const TutorSession._();

  factory TutorSession.fromJson(Map<String, dynamic> json) =>
      _$TutorSessionFromJson(json);

  bool get isCompleted => outcome != null;

  bool get isStreaming => turns.isNotEmpty && turns.last.streaming;

  bool get hasReply => turns.any(
    (turn) => turn.role == TurnRole.tutor && turn.blocks.isNotEmpty,
  );

  bool get isResumable => !isCompleted && !abandoned && turns.isNotEmpty;

  List<StudentInput> get inputHistory => [
    for (var i = 0; i < turns.length - 1; i++)
      if (turns[i].role == TurnRole.student &&
          turns[i].input != null &&
          _isCompletedReply(turns[i + 1]))
        turns[i].input!,
  ];

  bool get lastReplyUnfinished =>
      turns.isNotEmpty && !_isCompletedReply(turns.last);

  StudentInput? get lastInput {
    for (final turn in turns.reversed) {
      if (turn.role == TurnRole.student) return turn.input;
    }
    return null;
  }

  List<TutorConversationMessage> get conversation {
    final messages = <TutorConversationMessage>[];
    for (var i = 0; i < turns.length; i++) {
      final turn = turns[i];
      if (turn.role == TurnRole.student) {
        if (i + 1 >= turns.length || !_isCompletedReply(turns[i + 1])) continue;
        final text =
            turn.displayText ??
            switch (turn.input) {
              TextInput(:final text) => text,
              NumberInput(:final value) => value,
              ChoiceInput(:final key) => key,
              CommandInput(:final command) => command.name,
              _ => '请求提示',
            };
        messages.add(
          TutorConversationMessage(role: 'student', content: _bounded(text)),
        );
      } else if (_isCompletedReply(turn)) {
        final text = turn.blocks
            .map(
              (b) => switch (b) {
                TextBlock(:final markdown) ||
                QuestionBlock(:final markdown) ||
                HintBlock(:final markdown) ||
                FeedbackBlock(:final markdown) => markdown,
                MathBlock(:final latex) => '\\($latex\\)',
                StepsBlock(:final items) => items.join('\n'),
                SummaryBlock(:final points) => points.join('\n'),
                _ => '',
              },
            )
            .where((s) => s.isNotEmpty)
            .join('\n');
        if (text.isNotEmpty) {
          messages.add(
            TutorConversationMessage(role: 'tutor', content: _bounded(text)),
          );
        }
      }
    }
    return messages
        .skip(messages.length > 12 ? messages.length - 12 : 0)
        .toList();
  }

  static String _bounded(String text) =>
      String.fromCharCodes(text.runes.take(1200));

  static bool _isCompletedReply(TutorTurn turn) =>
      turn.role == TurnRole.tutor && !turn.streaming && !turn.interrupted;
}

@freezed
abstract class TutorInitialAttempt with _$TutorInitialAttempt {
  const factory TutorInitialAttempt({
    required String kind,
    required String value,
    bool? reportedCorrect,
    @Default(0) int hintsUsed,
  }) = _TutorInitialAttempt;

  factory TutorInitialAttempt.fromJson(Map<String, dynamic> json) =>
      _$TutorInitialAttemptFromJson(json);
}

@freezed
abstract class TutorContext with _$TutorContext {
  const factory TutorContext({
    required Grade grade,
    required TextbookEdition textbook,
    required HintStrictness hintStrictness,
    @Default(0) int teachingPolicyVersion,
    TutorInitialAttempt? initialAttempt,
    @Default(0) int practiceHintsUsed,
    @Default(<String>[]) List<String> weakKnowledgePointIds,
    @Default(<TutorKnowledgeState>[]) List<TutorKnowledgeState> knowledgeStates,
    @Default(<ErrorCause>[]) List<ErrorCause> recentErrorCauses,
  }) = _TutorContext;

  factory TutorContext.fromJson(Map<String, dynamic> json) =>
      _$TutorContextFromJson(json);
}
