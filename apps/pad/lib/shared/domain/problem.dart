import 'package:freezed_annotation/freezed_annotation.dart';

import 'enums.dart';

part 'problem.freezed.dart';
part 'problem.g.dart';

/// 一道结构化的题目（来自识别、题库或变式生成）。
///
/// 注意：客户端模型里**没有标准答案**。答案只在网关内部用于引导和校验，
/// 讲题结束后才随 `SessionOutcome` 下发给客户端（用于错题本和复习）。
@freezed
abstract class Problem with _$Problem {
  const factory Problem({
    required String id,
    @Default(Subject.math) Subject subject,
    Grade? grade,
    @Default(ProblemType.solve) ProblemType type,

    /// 题干：文字 + 行内公式 `$...$`，格式见 rich_text_parser.dart。
    required String stem,
    @Default(<ProblemOption>[]) List<ProblemOption> options,
    @Default(<ProblemFigure>[]) List<ProblemFigure> figures,
    @Default(<String>[]) List<String> knowledgePointIds,

    /// 本地保存的题目图片（矫正后），用于错题本和复习时对照原题。
    String? imagePath,

    /// 是否命中题库。命中时网关以题库标准答案为准来讲解。
    @Default(false) bool bankHit,
  }) = _Problem;

  factory Problem.fromJson(Map<String, dynamic> json) =>
      _$ProblemFromJson(json);
}

@freezed
abstract class ProblemOption with _$ProblemOption {
  const factory ProblemOption({required String key, required String text}) =
      _ProblemOption;

  factory ProblemOption.fromJson(Map<String, dynamic> json) =>
      _$ProblemOptionFromJson(json);
}

/// 题目中的图（几何图、函数图等），识别时从原图中裁出来。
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
