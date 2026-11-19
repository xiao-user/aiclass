import 'package:freezed_annotation/freezed_annotation.dart';

import '../../../shared/domain/enums.dart';
import '../../tutor/domain/tutor_protocol.dart';

part 'ask_models.freezed.dart';
part 'ask_models.g.dart';

@freezed
abstract class AskContext with _$AskContext {
  const factory AskContext({
    required Grade grade,
    required TextbookEdition textbook,

    @Default(<AskKnowledgeState>[]) List<AskKnowledgeState> knowledgeStates,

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

    @Default(<String, int>{}) Map<String, int> causes,
  }) = _AskMistakeSummary;

  factory AskMistakeSummary.fromJson(Map<String, dynamic> json) =>
      _$AskMistakeSummaryFromJson(json);
}
