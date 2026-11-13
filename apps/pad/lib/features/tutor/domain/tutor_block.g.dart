// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'tutor_block.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

TextBlock _$TextBlockFromJson(Map<String, dynamic> json) => TextBlock(
  id: json['id'] as String,
  markdown: json['markdown'] as String,
  $type: json['type'] as String?,
);

Map<String, dynamic> _$TextBlockToJson(TextBlock instance) => <String, dynamic>{
  'id': instance.id,
  'markdown': instance.markdown,
  'type': instance.$type,
};

MathBlock _$MathBlockFromJson(Map<String, dynamic> json) => MathBlock(
  id: json['id'] as String,
  latex: json['latex'] as String,
  $type: json['type'] as String?,
);

Map<String, dynamic> _$MathBlockToJson(MathBlock instance) => <String, dynamic>{
  'id': instance.id,
  'latex': instance.latex,
  'type': instance.$type,
};

StepsBlock _$StepsBlockFromJson(Map<String, dynamic> json) => StepsBlock(
  id: json['id'] as String,
  title: json['title'] as String?,
  items: (json['items'] as List<dynamic>).map((e) => e as String).toList(),
  $type: json['type'] as String?,
);

Map<String, dynamic> _$StepsBlockToJson(StepsBlock instance) =>
    <String, dynamic>{
      'id': instance.id,
      'title': ?instance.title,
      'items': instance.items,
      'type': instance.$type,
    };

QuestionBlock _$QuestionBlockFromJson(Map<String, dynamic> json) =>
    QuestionBlock(
      id: json['id'] as String,
      markdown: json['markdown'] as String,
      $type: json['type'] as String?,
    );

Map<String, dynamic> _$QuestionBlockToJson(QuestionBlock instance) =>
    <String, dynamic>{
      'id': instance.id,
      'markdown': instance.markdown,
      'type': instance.$type,
    };

HintBlock _$HintBlockFromJson(Map<String, dynamic> json) => HintBlock(
  id: json['id'] as String,
  level: (json['level'] as num).toInt(),
  markdown: json['markdown'] as String,
  $type: json['type'] as String?,
);

Map<String, dynamic> _$HintBlockToJson(HintBlock instance) => <String, dynamic>{
  'id': instance.id,
  'level': instance.level,
  'markdown': instance.markdown,
  'type': instance.$type,
};

FeedbackBlock _$FeedbackBlockFromJson(Map<String, dynamic> json) =>
    FeedbackBlock(
      id: json['id'] as String,
      tone: $enumDecode(_$FeedbackToneEnumMap, json['tone']),
      markdown: json['markdown'] as String,
      $type: json['type'] as String?,
    );

Map<String, dynamic> _$FeedbackBlockToJson(FeedbackBlock instance) =>
    <String, dynamic>{
      'id': instance.id,
      'tone': _$FeedbackToneEnumMap[instance.tone]!,
      'markdown': instance.markdown,
      'type': instance.$type,
    };

const _$FeedbackToneEnumMap = {
  FeedbackTone.positive: 'positive',
  FeedbackTone.neutral: 'neutral',
  FeedbackTone.corrective: 'corrective',
};

VerdictBlock _$VerdictBlockFromJson(Map<String, dynamic> json) => VerdictBlock(
  id: json['id'] as String,
  verdict: $enumDecode(
    _$AnswerVerdictEnumMap,
    json['verdict'],
    unknownValue: AnswerVerdict.unknown,
  ),
  $type: json['type'] as String?,
);

Map<String, dynamic> _$VerdictBlockToJson(VerdictBlock instance) =>
    <String, dynamic>{
      'id': instance.id,
      'verdict': _$AnswerVerdictEnumMap[instance.verdict]!,
      'type': instance.$type,
    };

const _$AnswerVerdictEnumMap = {
  AnswerVerdict.correct: 'correct',
  AnswerVerdict.incorrect: 'incorrect',
  AnswerVerdict.unknown: 'unknown',
};

FunctionPlotBlock _$FunctionPlotBlockFromJson(Map<String, dynamic> json) =>
    FunctionPlotBlock(
      id: json['id'] as String,
      series: (json['series'] as List<dynamic>)
          .map((e) => PlotSeries.fromJson(e as Map<String, dynamic>))
          .toList(),
      xMin: (json['xMin'] as num?)?.toDouble() ?? -5.0,
      xMax: (json['xMax'] as num?)?.toDouble() ?? 5.0,
      yMin: (json['yMin'] as num?)?.toDouble(),
      yMax: (json['yMax'] as num?)?.toDouble(),
      points:
          (json['points'] as List<dynamic>?)
              ?.map((e) => PlotPoint.fromJson(e as Map<String, dynamic>))
              .toList() ??
          const <PlotPoint>[],
      caption: json['caption'] as String?,
      $type: json['type'] as String?,
    );

Map<String, dynamic> _$FunctionPlotBlockToJson(FunctionPlotBlock instance) =>
    <String, dynamic>{
      'id': instance.id,
      'series': instance.series.map((e) => e.toJson()).toList(),
      'xMin': instance.xMin,
      'xMax': instance.xMax,
      'yMin': ?instance.yMin,
      'yMax': ?instance.yMax,
      'points': instance.points.map((e) => e.toJson()).toList(),
      'caption': ?instance.caption,
      'type': instance.$type,
    };

InteractiveBlock _$InteractiveBlockFromJson(Map<String, dynamic> json) =>
    InteractiveBlock(
      id: json['id'] as String,
      html: json['html'] as String,
      height: (json['height'] as num?)?.toDouble() ?? 320.0,
      title: json['title'] as String?,
      $type: json['type'] as String?,
    );

Map<String, dynamic> _$InteractiveBlockToJson(InteractiveBlock instance) =>
    <String, dynamic>{
      'id': instance.id,
      'html': instance.html,
      'height': instance.height,
      'title': ?instance.title,
      'type': instance.$type,
    };

SummaryBlock _$SummaryBlockFromJson(Map<String, dynamic> json) => SummaryBlock(
  id: json['id'] as String,
  title: json['title'] as String,
  points: (json['points'] as List<dynamic>).map((e) => e as String).toList(),
  $type: json['type'] as String?,
);

Map<String, dynamic> _$SummaryBlockToJson(SummaryBlock instance) =>
    <String, dynamic>{
      'id': instance.id,
      'title': instance.title,
      'points': instance.points,
      'type': instance.$type,
    };

VariantBlock _$VariantBlockFromJson(Map<String, dynamic> json) => VariantBlock(
  id: json['id'] as String,
  problem: Problem.fromJson(json['problem'] as Map<String, dynamic>),
  $type: json['type'] as String?,
);

Map<String, dynamic> _$VariantBlockToJson(VariantBlock instance) =>
    <String, dynamic>{
      'id': instance.id,
      'problem': instance.problem.toJson(),
      'type': instance.$type,
    };

NextStepBlock _$NextStepBlockFromJson(Map<String, dynamic> json) =>
    NextStepBlock(
      id: json['id'] as String,
      action: $enumDecode(
        _$NextStepActionEnumMap,
        json['action'],
        unknownValue: NextStepAction.unknown,
      ),
      knowledgePointId: json['knowledgePointId'] as String?,
      skillId: json['skillId'] as String?,
      problem: json['problem'] == null
          ? null
          : Problem.fromJson(json['problem'] as Map<String, dynamic>),
      $type: json['type'] as String?,
    );

Map<String, dynamic> _$NextStepBlockToJson(NextStepBlock instance) =>
    <String, dynamic>{
      'id': instance.id,
      'action': _$NextStepActionEnumMap[instance.action]!,
      'knowledgePointId': ?instance.knowledgePointId,
      'skillId': ?instance.skillId,
      'problem': ?instance.problem?.toJson(),
      'type': instance.$type,
    };

const _$NextStepActionEnumMap = {
  NextStepAction.practiceKp: 'practice_kp',
  NextStepAction.openMistakes: 'open_mistakes',
  NextStepAction.startTutor: 'start_tutor',
  NextStepAction.capture: 'capture',
  NextStepAction.unknown: 'unknown',
};

BeatBlock _$BeatBlockFromJson(Map<String, dynamic> json) => BeatBlock(
  id: json['id'] as String,
  say: json['say'] as String,
  acts:
      (json['acts'] as List<dynamic>?)
          ?.map((e) => BoardAct.fromJson(e as Map<String, dynamic>))
          .toList() ??
      const <BoardAct>[],
  $type: json['type'] as String?,
);

Map<String, dynamic> _$BeatBlockToJson(BeatBlock instance) => <String, dynamic>{
  'id': instance.id,
  'say': instance.say,
  'acts': instance.acts.map((e) => e.toJson()).toList(),
  'type': instance.$type,
};

UnsupportedBlock _$UnsupportedBlockFromJson(Map<String, dynamic> json) =>
    UnsupportedBlock(
      id: json['id'] as String? ?? '',
      $type: json['type'] as String?,
    );

Map<String, dynamic> _$UnsupportedBlockToJson(UnsupportedBlock instance) =>
    <String, dynamic>{'id': instance.id, 'type': instance.$type};

_BoardAct _$BoardActFromJson(Map<String, dynamic> json) => _BoardAct(
  act:
      $enumDecodeNullable(
        _$BoardActKindEnumMap,
        json['do'],
        unknownValue: BoardActKind.unknown,
      ) ??
      BoardActKind.unknown,
  at: (json['at'] as num?)?.toInt() ?? 0,
  card: json['card'] as String?,
  kind: json['kind'] as String?,
  title: json['title'] as String?,
  line: json['line'] as String?,
  content: json['content'] as String?,
  quote: json['quote'] as String?,
  option: json['option'] as String?,
);

Map<String, dynamic> _$BoardActToJson(_BoardAct instance) => <String, dynamic>{
  'do': _$BoardActKindEnumMap[instance.act]!,
  'at': instance.at,
  'card': ?instance.card,
  'kind': ?instance.kind,
  'title': ?instance.title,
  'line': ?instance.line,
  'content': ?instance.content,
  'quote': ?instance.quote,
  'option': ?instance.option,
};

const _$BoardActKindEnumMap = {
  BoardActKind.card: 'card',
  BoardActKind.write: 'write',
  BoardActKind.highlight: 'highlight',
  BoardActKind.underline: 'underline',
  BoardActKind.circle: 'circle',
  BoardActKind.mark: 'mark',
  BoardActKind.unknown: 'unknown',
};

_PlotSeries _$PlotSeriesFromJson(Map<String, dynamic> json) => _PlotSeries(
  expression: json['expression'] as String,
  label: json['label'] as String?,
);

Map<String, dynamic> _$PlotSeriesToJson(_PlotSeries instance) =>
    <String, dynamic>{
      'expression': instance.expression,
      'label': ?instance.label,
    };

_PlotPoint _$PlotPointFromJson(Map<String, dynamic> json) => _PlotPoint(
  x: (json['x'] as num).toDouble(),
  y: (json['y'] as num).toDouble(),
  label: json['label'] as String?,
);

Map<String, dynamic> _$PlotPointToJson(_PlotPoint instance) =>
    <String, dynamic>{
      'x': instance.x,
      'y': instance.y,
      'label': ?instance.label,
    };
