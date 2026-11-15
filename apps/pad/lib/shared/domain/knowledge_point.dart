import 'package:freezed_annotation/freezed_annotation.dart';

import 'enums.dart';

part 'knowledge_point.freezed.dart';
part 'knowledge_point.g.dart';

/// 知识点。[prerequisiteIds] 构成前置关系图，知识诊断（M2）沿着它追溯薄弱的根源。
@freezed
abstract class KnowledgePoint with _$KnowledgePoint {
  const factory KnowledgePoint({
    required String id,
    required String name,
    required Grade grade,
    required String chapter,
    @Default(<String>[]) List<String> prerequisiteIds,

    /// 哪一科。数学的目录文件里不写（默认数学）；别的科目来自 assets/data/subjects/<科目>.json。
    @JsonKey(unknownEnumValue: Subject.math)
    @Default(Subject.math)
    Subject subject,
  }) = _KnowledgePoint;

  factory KnowledgePoint.fromJson(Map<String, dynamic> json) =>
      _$KnowledgePointFromJson(json);
}
