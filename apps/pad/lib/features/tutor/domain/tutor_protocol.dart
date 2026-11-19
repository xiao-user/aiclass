import 'package:freezed_annotation/freezed_annotation.dart';

import '../../../shared/domain/enums.dart';
import '../../../shared/domain/problem.dart';
import 'tutor_block.dart';

part 'tutor_protocol.freezed.dart';
part 'tutor_protocol.g.dart';

enum TutorPhase {
  understand,
  strategy,
  solve,
  answer,
  summary,
  variant,
  completed,
}

@freezed
abstract class AwaitingInput with _$AwaitingInput {
  const factory AwaitingInput({
    @Default(AwaitingKind.none) AwaitingKind kind,
    @Default(<InputChoice>[]) List<InputChoice> choices,
    String? placeholder,

    String? unit,
  }) = _AwaitingInput;

  factory AwaitingInput.fromJson(Map<String, dynamic> json) =>
      _$AwaitingInputFromJson(json);
}

enum AwaitingKind { none, text, number, choice }

@freezed
abstract class InputChoice with _$InputChoice {
  const factory InputChoice({required String key, required String text}) =
      _InputChoice;

  factory InputChoice.fromJson(Map<String, dynamic> json) =>
      _$InputChoiceFromJson(json);
}

@freezed
abstract class HintState with _$HintState {
  const factory HintState({
    @Default(0) int usedLevel,
    @Default(1) int nextLevel,
    @Default(true) bool available,
    HintLockReason? lockedReason,

    int? attemptsNeeded,

    int? unlockAfterSeconds,
  }) = _HintState;

  const HintState._();

  factory HintState.fromJson(Map<String, dynamic> json) =>
      _$HintStateFromJson(json);

  bool get exhausted => lockedReason == HintLockReason.maxReached;
}

@JsonEnum(fieldRename: FieldRename.snake)
enum HintLockReason { tryFirst, needAttempts, maxReached }

@freezed
abstract class TutorProgress with _$TutorProgress {
  const factory TutorProgress({required int done, required int total}) =
      _TutorProgress;

  factory TutorProgress.fromJson(Map<String, dynamic> json) =>
      _$TutorProgressFromJson(json);
}

@freezed
abstract class SessionOutcome with _$SessionOutcome {
  const factory SessionOutcome({
    required bool solved,
    required int hintsUsed,
    required int maxHintLevel,
    required int wrongAttempts,
    bool? variantCorrect,

    String? finalAnswer,
    @Default(<String>[]) List<String> methodPoints,
    @Default(<String>[]) List<String> knowledgePointIds,
    ErrorCause? suggestedErrorCause,

    String? diagnosis,

    String? focusSkill,

    String? recap,
    @Default(true) bool evidenceEligible,

    @Default(false) bool independenceEligible,
    @Default('unverified') String answerStatus,
    @Default('legacy_or_missing') String answerSource,
    VariantOutcome? variantOutcome,
  }) = _SessionOutcome;

  const SessionOutcome._();

  factory SessionOutcome.fromJson(Map<String, dynamic> json) =>
      _$SessionOutcomeFromJson(json);

  bool get independent =>
      evidenceEligible &&
      independenceEligible &&
      solved &&
      maxHintLevel == 0 &&
      wrongAttempts == 0;
}

@freezed
abstract class VariantOutcome with _$VariantOutcome {
  const factory VariantOutcome({
    required Problem problem,
    bool? correct,
    @Default(0) int hintsUsed,
    @Default(0) int maxHintLevel,
    @Default(0) int wrongAttempts,
    String? finalAnswer,
    @Default(<String>[]) List<String> methodPoints,
    @Default(true) bool evidenceEligible,
    @Default(false) bool independenceEligible,
    @Default('unverified') String answerStatus,
  }) = _VariantOutcome;

  factory VariantOutcome.fromJson(Map<String, dynamic> json) =>
      _$VariantOutcomeFromJson(json);
}

@freezed
abstract class TutorKnowledgeState with _$TutorKnowledgeState {
  const factory TutorKnowledgeState({
    required String knowledgePointId,
    required double mastery,
    required double evidenceCount,
  }) = _TutorKnowledgeState;

  factory TutorKnowledgeState.fromJson(Map<String, dynamic> json) =>
      _$TutorKnowledgeStateFromJson(json);
}

@freezed
abstract class TutorConversationMessage with _$TutorConversationMessage {
  const factory TutorConversationMessage({
    required String role,
    required String content,
  }) = _TutorConversationMessage;
  factory TutorConversationMessage.fromJson(Map<String, dynamic> json) =>
      _$TutorConversationMessageFromJson(json);
}

@Freezed(unionKey: 'type', unionValueCase: FreezedUnionCase.snake)
sealed class StudentInput with _$StudentInput {
  const factory StudentInput.text({required String text}) = TextInput;

  const factory StudentInput.number({required String value}) = NumberInput;

  const factory StudentInput.choice({required String key}) = ChoiceInput;

  const factory StudentInput.hintRequest({required int level}) =
      HintRequestInput;

  const factory StudentInput.command({
    required TutorCommand command,
    String? focusText,
  }) = CommandInput;

  factory StudentInput.fromJson(Map<String, dynamic> json) =>
      _$StudentInputFromJson(json);
}

@JsonEnum(fieldRename: FieldRename.snake)
enum TutorCommand {
  dontUnderstand,
  rephrase,
  iSolvedIt,
  skipVariant,

  showExplanation,
}

@freezed
abstract class TutorActivity with _$TutorActivity {
  const factory TutorActivity({
    required String id,
    required String skill,
    required String operation,
    required String state,
    String? tool,
    String? summary,
  }) = _TutorActivity;
  factory TutorActivity.fromJson(Map<String, dynamic> json) =>
      _$TutorActivityFromJson(json);
}

@Freezed(
  unionKey: 'event',
  unionValueCase: FreezedUnionCase.snake,
  fallbackUnion: 'unknown',
)
sealed class TutorEvent with _$TutorEvent {
  const factory TutorEvent.turnStarted({
    required String turnId,
    TutorPhase? phase,

    String? status,
  }) = TurnStarted;

  const factory TutorEvent.status({
    required String turnId,
    required String text,
    TutorActivity? activity,
  }) = StatusEvent;

  const factory TutorEvent.blockStarted({
    required String turnId,
    required String blockId,
    required String blockType,
    int? level,
    FeedbackTone? tone,
  }) = BlockStarted;

  const factory TutorEvent.blockDelta({
    required String turnId,
    required String blockId,
    required String delta,
  }) = BlockDelta;

  const factory TutorEvent.blockCompleted({
    required String turnId,
    required TutorBlock block,
  }) = BlockCompleted;

  const factory TutorEvent.turnCompleted({
    required String turnId,
    required TutorPhase phase,
    required AwaitingInput awaiting,
    required HintState hint,
    TutorProgress? progress,
    SessionOutcome? outcome,
  }) = TurnCompleted;

  const factory TutorEvent.error({
    required String code,
    required String message,
    @Default(false) bool retryable,
  }) = TutorErrorEvent;

  const factory TutorEvent.unknown() = UnknownTutorEvent;

  factory TutorEvent.fromJson(Map<String, dynamic> json) =>
      _$TutorEventFromJson(json);
}
