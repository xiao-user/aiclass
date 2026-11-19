import 'package:freezed_annotation/freezed_annotation.dart';

import 'enums.dart';

part 'problem.freezed.dart';
part 'problem.g.dart';

@freezed
abstract class Problem with _$Problem {
  const factory Problem({
    required String id,
    @Default(Subject.math) Subject subject,
    Grade? grade,
    @Default(ProblemType.solve) ProblemType type,

    required String stem,
    @Default(<ProblemOption>[]) List<ProblemOption> options,
    @Default(<ProblemFigure>[]) List<ProblemFigure> figures,
    @Default(<String>[]) List<String> knowledgePointIds,

    String? imagePath,

    @Default(false) bool bankHit,

    @JsonKey(unknownEnumValue: ProblemOrigin.bank)
    @Default(ProblemOrigin.bank)
    ProblemOrigin origin,

    String? answerStatus,
  }) = _Problem;

  factory Problem.fromJson(Map<String, dynamic> json) =>
      _$ProblemFromJson(json);
}

extension ProblemPublicText on Problem {
  String get publicText => [
    stem,
    for (final option in options) '${option.key}. ${option.text}',
  ].join('\n');
}

@freezed
abstract class ProblemOption with _$ProblemOption {
  const factory ProblemOption({required String key, required String text}) =
      _ProblemOption;

  factory ProblemOption.fromJson(Map<String, dynamic> json) =>
      _$ProblemOptionFromJson(json);
}

@freezed
abstract class ProblemFigure with _$ProblemFigure {
  const factory ProblemFigure({
    required String id,
    String? url,
    String? localPath,
    String? caption,
  }) = _ProblemFigure;

  factory ProblemFigure.fromJson(Map<String, dynamic> json) =>
      _$ProblemFigureFromJson(json);
}
