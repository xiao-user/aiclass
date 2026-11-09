import 'package:freezed_annotation/freezed_annotation.dart';

import '../../../shared/domain/enums.dart';
import '../../../shared/domain/problem.dart';
import 'tutor_block.dart';

part 'tutor_protocol.freezed.dart';
part 'tutor_protocol.g.dart';

/// 教学阶段，对应 docs/product/features/tutor.md 中的教学流程。
enum TutorPhase {
  understand,
  strategy,
  solve,
  answer,
  summary,
  variant,
  completed,
}

/// AI 当前在等学生输入什么；输入区据此切换成选项、数字框或文字框。
@freezed
abstract class AwaitingInput with _$AwaitingInput {
  const factory AwaitingInput({
    @Default(AwaitingKind.none) AwaitingKind kind,
    @Default(<InputChoice>[]) List<InputChoice> choices,
    String? placeholder,

    /// 数字答案的单位，例如"元"。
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

/// 提示阶梯的当前状态，由网关按家长设置的严格度计算后下发。
@freezed
abstract class HintState with _$HintState {
  const factory HintState({
    /// 这一步已经用到的最高级别（0 表示还没用）。
    @Default(0) int usedLevel,
    @Default(1) int nextLevel,
    @Default(true) bool available,
    HintLockReason? lockedReason,

    /// 还需要再尝试几次才能解锁（L4 完整讲解）。
    int? attemptsNeeded,

    /// 多少秒后自动解锁（学生停留过久时，L2/L3 会自动解锁）。
    int? unlockAfterSeconds,
  }) = _HintState;

  const HintState._();

  factory HintState.fromJson(Map<String, dynamic> json) =>
      _$HintStateFromJson(json);

  bool get exhausted => lockedReason == HintLockReason.maxReached;
}

@JsonEnum(fieldRename: FieldRename.snake)
enum HintLockReason { tryFirst, needAttempts, maxReached }

/// 讲题进度：学生做对了几个备课步骤（ai-protocol.md 4.3 的 progress）。
/// AI 中途插入的小问题不计；原题做对后 [done] 等于 [total]。
@freezed
abstract class TutorProgress with _$TutorProgress {
  const factory TutorProgress({required int done, required int total}) =
      _TutorProgress;

  factory TutorProgress.fromJson(Map<String, dynamic> json) =>
      _$TutorProgressFromJson(json);
}

/// 讲题结束时的结果，用于错题入本、复习调度和家长周报。
@freezed
abstract class SessionOutcome with _$SessionOutcome {
  const factory SessionOutcome({
    required bool solved,
    required int hintsUsed,
    required int maxHintLevel,
    required int wrongAttempts,
    bool? variantCorrect,

    /// 讲题结束后才下发的标准答案与方法要点。
    String? finalAnswer,
    @Default(<String>[]) List<String> methodPoints,
    @Default(<String>[]) List<String> knowledgePointIds,
    ErrorCause? suggestedErrorCause,

    /// 讲题中按答错推断的具体误解（不是审定的确认），一句学生听得懂的话（AI 生成）；只有答错过或看过 L3 以上提示时才有，
    /// [suggestedErrorCause] 是它的错因类别（ai-protocol.md 4.7）。
    String? diagnosis,

    /// 这条误解落在哪个细分知识点上（收尾时从这道题的章级知识点里选、网关已校验）；
    /// 客户端随错题存下，用来推一组针对这个误解的练习。
    String? focusSkill,

    /// 讲完时学生看到的那段收尾的话（AI 生成，两三句）：只有解出原题、收尾不是降级时才有；
    /// 常写着原题答案，客户端随错题存下、揭开答案后才显示（ai-protocol.md 4.7）。
    String? recap,
    @Default(true) bool evidenceEligible,

    /// 帮助记录完整且无帮助时才为真。旧协议缺字段时不能推断独立完成。
    @Default(false) bool independenceEligible,
    @Default('unverified') String answerStatus,
    @Default('legacy_or_missing') String answerSource,
    VariantOutcome? variantOutcome,
  }) = _SessionOutcome;

  const SessionOutcome._();

  factory SessionOutcome.fromJson(Map<String, dynamic> json) =>
      _$SessionOutcomeFromJson(json);

  /// 独立完成：做出来了，零提示、零错误尝试。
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

/// 学生的一次输入。
@Freezed(unionKey: 'type', unionValueCase: FreezedUnionCase.snake)
sealed class StudentInput with _$StudentInput {
  const factory StudentInput.text({required String text}) = TextInput;

  /// 保留学生输入的原样（如 `3/4`、`96元`），由网关解析。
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

  /// 主动查看当前题的完整板书讲解，不要求先完成一对一（ai-protocol.md 4.13）。
  showExplanation,
}

/// Public execution metadata only; never model reasoning, prompts or tool data.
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

/// 网关以 SSE 推送的事件。`event` 字段来自 SSE 的 event 行。
@Freezed(
  unionKey: 'event',
  unionValueCase: FreezedUnionCase.snake,
  fallbackUnion: 'unknown',
)
sealed class TutorEvent with _$TutorEvent {
  const factory TutorEvent.turnStarted({
    required String turnId,
    TutorPhase? phase,

    /// 给学生看的进度说明，例如"正在看题…"。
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
