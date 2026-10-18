import 'package:freezed_annotation/freezed_annotation.dart';

import '../../../shared/domain/problem.dart';

part 'tutor_block.freezed.dart';
part 'tutor_block.g.dart';

/// AI 回复中的一个结构化内容块。协议定义见 docs/tech/ai-protocol.md。
///
/// 客户端按类型渲染（见 presentation/widgets/block_views.dart）。服务端新增、
/// 老版本不认识的类型会解析为 [UnsupportedBlock]，界面提示升级，而不是崩溃。
@Freezed(
  unionKey: 'type',
  unionValueCase: FreezedUnionCase.snake,
  fallbackUnion: 'unsupported',
)
sealed class TutorBlock with _$TutorBlock {
  /// 讲解文字：支持 `**加粗**` 与行内公式 `$...$`。可流式输出。
  const factory TutorBlock.text({
    required String id,
    required String markdown,
  }) = TextBlock;

  /// 独立一行的公式（LaTeX）。
  const factory TutorBlock.math({required String id, required String latex}) =
      MathBlock;

  const factory TutorBlock.steps({
    required String id,
    String? title,
    required List<String> items,
  }) = StepsBlock;

  /// AI 向学生提出的问题。可流式输出。
  const factory TutorBlock.question({
    required String id,
    required String markdown,
  }) = QuestionBlock;

  /// 提示阶梯中的一级提示（level 1～4）。可流式输出。
  const factory TutorBlock.hint({
    required String id,
    required int level,
    required String markdown,
  }) = HintBlock;

  /// 对学生作答的反馈。可流式输出。
  const factory TutorBlock.feedback({
    required String id,
    required FeedbackTone tone,
    required String markdown,
  }) = FeedbackBlock;

  /// 函数图像，客户端原生绘制。
  const factory TutorBlock.functionPlot({
    required String id,
    required List<PlotSeries> series,
    @Default(-5.0) double xMin,
    @Default(5.0) double xMax,
    double? yMin,
    double? yMax,
    @Default(<PlotPoint>[]) List<PlotPoint> points,
    String? caption,
  }) = FunctionPlotBlock;

  /// 互动内容（几何演示、课件），在 WebView 中运行。
  const factory TutorBlock.interactive({
    required String id,
    required String html,
    @Default(320.0) double height,
    String? title,
  }) = InteractiveBlock;

  /// 方法总结卡。
  const factory TutorBlock.summary({
    required String id,
    required String title,
    required List<String> points,
  }) = SummaryBlock;

  /// 变式题。
  const factory TutorBlock.variant({
    required String id,
    required Problem problem,
  }) = VariantBlock;

  /// 「下一步」卡片（答疑，ai-protocol.md 4.12）：一个动作和它要的编号。
  /// 块里没有给学生看的文字：说明和按钮由客户端按动作和本地的知识点名字生成。
  const factory TutorBlock.nextStep({
    required String id,
    @JsonKey(unknownEnumValue: NextStepAction.unknown)
    required NextStepAction action,
    String? knowledgePointId,
    String? skillId,
    Problem? problem,
  }) = NextStepBlock;

  const factory TutorBlock.unsupported({@Default('') String id}) =
      UnsupportedBlock;

  factory TutorBlock.fromJson(Map<String, dynamic> json) =>
      _$TutorBlockFromJson(json);

  /// 可以边生成边显示的块类型（其余类型整块下发）。
  static const streamableTypes = {'text', 'question', 'hint', 'feedback'};
}

enum FeedbackTone { positive, neutral, corrective }

/// 「下一步」卡片的动作。不认识的动作（新版网关加的）解析成 [unknown]，不显示卡片。
@JsonEnum(fieldRename: FieldRename.snake)
enum NextStepAction { practiceKp, openMistakes, startTutor, capture, unknown }

@freezed
abstract class PlotSeries with _$PlotSeries {
  const factory PlotSeries({
    /// 以 x 为自变量的表达式，例如 `x^2 - 4*x + 3`。
    required String expression,
    String? label,
  }) = _PlotSeries;

  factory PlotSeries.fromJson(Map<String, dynamic> json) =>
      _$PlotSeriesFromJson(json);
}

@freezed
abstract class PlotPoint with _$PlotPoint {
  const factory PlotPoint({
    required double x,
    required double y,
    String? label,
  }) = _PlotPoint;

  factory PlotPoint.fromJson(Map<String, dynamic> json) =>
      _$PlotPointFromJson(json);
}
