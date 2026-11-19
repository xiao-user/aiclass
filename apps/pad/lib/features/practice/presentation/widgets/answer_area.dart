import '../../domain/practice_models.dart';

export '../../../../shared/widgets/answer_area.dart';

AnswerKind answerKindOfText(String raw) =>
    RegExp(r'^[-−+]?[\d.,/\s]+[^\d]{0,3}$').hasMatch(raw.trim())
    ? AnswerKind.number
    : AnswerKind.expression;
