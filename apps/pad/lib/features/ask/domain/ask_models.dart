import 'package:freezed_annotation/freezed_annotation.dart';

import '../../../shared/domain/enums.dart';
import '../../tutor/domain/tutor_protocol.dart';

part 'ask_models.freezed.dart';
part 'ask_models.g.dart';

/// 答疑开始时带给网关的学情快照（docs/tech/ai-protocol.md 4.12）。
///
/// 只有知识点编号和数：没有题目文字、作答原文、个人信息（和练习推题发的是同一类数据）。
@freezed
abstract class AskContext with _$AskContext {
  const factory AskContext({
    required Grade grade,
    required TextbookEdition textbook,

    /// 有作答证据的章级知识点，最多 31 个。
    @Default(<AskKnowledgeState>[]) List<AskKnowledgeState> knowledgeStates,

    /// 错题本里每个章级知识点还没掌握的错题，最多 31 个。
    @Default(<AskMistakeSummary>[]) List<AskMistakeSummary> mistakes,
    AskSelection? selection,
    @Default(<TutorConversationMessage>[])
    List<TutorConversationMessage> conversation,
    @Default('') String material,
  }) = _AskContext;

  factory AskContext.fromJson(Map<String, dynamic> json) =>
      _$AskContextFromJson(json);
}

@freezed
abstract class AskSelection with _$AskSelection {
  const factory AskSelection({
    required String text,
    @Default('') String contextText,
    @Default('') String source,
  }) = _AskSelection;
  factory AskSelection.fromJson(Map<String, dynamic> json) =>
      _$AskSelectionFromJson(json);
}

@freezed
abstract class AskKnowledgeState with _$AskKnowledgeState {
  const factory AskKnowledgeState({
    required String knowledgePointId,
    required double mastery,
    required double evidenceCount,

    /// 客户端算的状态（和图谱的颜色一致），写成协议里的 snake_case：learning、due_review……
    String? status,
  }) = _AskKnowledgeState;

  factory AskKnowledgeState.fromJson(Map<String, dynamic> json) =>
      _$AskKnowledgeStateFromJson(json);
}

@freezed
abstract class AskMistakeSummary with _$AskMistakeSummary {
  const factory AskMistakeSummary({
    required String knowledgePointId,
    required int count,

    /// 错因 → 道数（键是 ErrorCause 的名字）。
    @Default(<String, int>{}) Map<String, int> causes,
  }) = _AskMistakeSummary;

  factory AskMistakeSummary.fromJson(Map<String, dynamic> json) =>
      _$AskMistakeSummaryFromJson(json);
}
