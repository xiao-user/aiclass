import 'package:freezed_annotation/freezed_annotation.dart';

import '../../../shared/domain/enums.dart';
import '../../../shared/domain/problem.dart';
import 'tutor_block.dart';
import 'tutor_protocol.dart';

part 'tutor_session.freezed.dart';
part 'tutor_session.g.dart';

enum TurnRole { tutor, student }

/// 对话中的一轮：AI 的一轮包含若干内容块；学生的一轮是一次输入。
@freezed
abstract class TutorTurn with _$TutorTurn {
  const factory TutorTurn({
    required String id,
    required TurnRole role,
    @Default(<TutorBlock>[]) List<TutorBlock> blocks,
    StudentInput? input,

    /// 学生这一轮在界面上显示的文字（例如选项的完整内容）。
    String? displayText,
    @Default(false) bool streaming,

    /// 回复中途被打断（断网、退出 App）。
    @Default(false) bool interrupted,
  }) = _TutorTurn;

  factory TutorTurn.fromJson(Map<String, dynamic> json) =>
      _$TutorTurnFromJson(json);
}

/// 一次讲题会话。整份保存在本地，退出后可以原样恢复。
@freezed
abstract class TutorSession with _$TutorSession {
  const factory TutorSession({
    required String id,
    required Problem problem,
    @Default(<TutorTurn>[]) List<TutorTurn> turns,
    @Default(TutorPhase.understand) TutorPhase phase,
    @Default(AwaitingInput()) AwaitingInput awaiting,
    @Default(HintState()) HintState hint,
    SessionOutcome? outcome,

    /// 从错题详情重做时关联原收藏；仅本地使用，不参与网关协议。
    String? mistakeId,
    required DateTime startedAt,
    DateTime? updatedAt,
    DateTime? completedAt,
    @Default(false) bool abandoned,
  }) = _TutorSession;

  const TutorSession._();

  factory TutorSession.fromJson(Map<String, dynamic> json) =>
      _$TutorSessionFromJson(json);

  bool get isCompleted => outcome != null;

  bool get isStreaming => turns.isNotEmpty && turns.last.streaming;

  /// 可以在首页"继续上次"中恢复的会话。
  bool get isResumable => !isCompleted && !abandoned && turns.isNotEmpty;

  /// 已经生效的学生输入，恢复会话时按顺序重放。
  /// 只算得到完整回复的输入：被打断的一轮不生效（ai-protocol.md 4.8）。
  List<StudentInput> get inputHistory => [
    for (var i = 0; i < turns.length - 1; i++)
      if (turns[i].role == TurnRole.student &&
          turns[i].input != null &&
          _isCompletedReply(turns[i + 1]))
        turns[i].input!,
  ];

  /// 最后一轮不是完整的 AI 回复：回复被打断，或学生发出输入后还没收到回复。
  bool get lastReplyUnfinished =>
      turns.isNotEmpty && !_isCompletedReply(turns.last);

  /// 最近一次学生输入；还没有输入过时为 null。
  StudentInput? get lastInput {
    for (final turn in turns.reversed) {
      if (turn.role == TurnRole.student) return turn.input;
    }
    return null;
  }

  static bool _isCompletedReply(TutorTurn turn) =>
      turn.role == TurnRole.tutor && !turn.streaming && !turn.interrupted;
}

/// 开始讲题时发给网关的学生背景，用于个性化讲解。
@freezed
abstract class TutorContext with _$TutorContext {
  const factory TutorContext({
    required Grade grade,
    required TextbookEdition textbook,
    required HintStrictness hintStrictness,
    @Default(<String>[]) List<String> weakKnowledgePointIds,
  }) = _TutorContext;

  factory TutorContext.fromJson(Map<String, dynamic> json) =>
      _$TutorContextFromJson(json);
}
