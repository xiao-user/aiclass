import 'package:freezed_annotation/freezed_annotation.dart';

import 'enums.dart';

part 'knowledge_point.freezed.dart';
part 'knowledge_point.g.dart';

@freezed
abstract class KnowledgePoint with _$KnowledgePoint {
  const factory KnowledgePoint({
    required String id,
    required String name,
    required Grade grade,
    required String chapter,
    @Default(<String>[]) List<String> prerequisiteIds,

    @JsonKey(unknownEnumValue: Subject.math)
    @Default(Subject.math)
    Subject subject,
  }) = _KnowledgePoint;

  factory KnowledgePoint.fromJson(Map<String, dynamic> json) =>
      _$KnowledgePointFromJson(json);
}
