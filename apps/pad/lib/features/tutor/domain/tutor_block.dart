import 'package:freezed_annotation/freezed_annotation.dart';

import '../../../shared/domain/problem.dart';

part 'tutor_block.freezed.dart';
part 'tutor_block.g.dart';

@Freezed(
  unionKey: 'type',
  unionValueCase: FreezedUnionCase.snake,
  fallbackUnion: 'unsupported',
)
sealed class TutorBlock with _$TutorBlock {
  const factory TutorBlock.text({
    required String id,
    required String markdown,
  }) = TextBlock;

  const factory TutorBlock.math({required String id, required String latex}) =
      MathBlock;

  const factory TutorBlock.steps({
    required String id,
    String? title,
    required List<String> items,
  }) = StepsBlock;

  const factory TutorBlock.question({
    required String id,
    required String markdown,
  }) = QuestionBlock;

  const factory TutorBlock.hint({
    required String id,
    required int level,
    required String markdown,
  }) = HintBlock;

  const factory TutorBlock.feedback({
    required String id,
    required FeedbackTone tone,
    required String markdown,
  }) = FeedbackBlock;

  const factory TutorBlock.verdict({
    required String id,
    @JsonKey(unknownEnumValue: AnswerVerdict.unknown)
    required AnswerVerdict verdict,
  }) = VerdictBlock;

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

  const factory TutorBlock.interactive({
    required String id,
    required String html,
    @Default(320.0) double height,
    String? title,
  }) = InteractiveBlock;

  const factory TutorBlock.summary({
    required String id,
    required String title,
    required List<String> points,
  }) = SummaryBlock;

  const factory TutorBlock.variant({
    required String id,
    required Problem problem,
  }) = VariantBlock;

  const factory TutorBlock.nextStep({
    required String id,
    @JsonKey(unknownEnumValue: NextStepAction.unknown)
    required NextStepAction action,
    String? knowledgePointId,
    String? skillId,
    Problem? problem,
  }) = NextStepBlock;

  const factory TutorBlock.beat({
    required String id,
    required String say,
    @Default(<BoardAct>[]) List<BoardAct> acts,
  }) = BeatBlock;

  const factory TutorBlock.unsupported({@Default('') String id}) =
      UnsupportedBlock;

  factory TutorBlock.fromJson(Map<String, dynamic> json) =>
      _$TutorBlockFromJson(json);

  static const streamableTypes = {'text', 'question', 'hint', 'feedback'};
}

enum FeedbackTone { positive, neutral, corrective }

enum AnswerVerdict { correct, incorrect, unknown }

@freezed
abstract class BoardAct with _$BoardAct {
  const factory BoardAct({
    @JsonKey(name: 'do', unknownEnumValue: BoardActKind.unknown)
    @Default(BoardActKind.unknown)
    BoardActKind act,
    @Default(0) int at,

    String? card,

    String? kind,
    String? title,

    String? line,
    String? content,

    String? quote,

    String? option,
  }) = _BoardAct;

  factory BoardAct.fromJson(Map<String, dynamic> json) =>
      _$BoardActFromJson(json);
}

@JsonEnum(fieldRename: FieldRename.snake)
enum BoardActKind { card, write, highlight, underline, circle, mark, unknown }

@JsonEnum(fieldRename: FieldRename.snake)
enum NextStepAction { practiceKp, openMistakes, startTutor, capture, unknown }

@freezed
abstract class PlotSeries with _$PlotSeries {
  const factory PlotSeries({required String expression, String? label}) =
      _PlotSeries;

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
