// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'tutor_block.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;
TutorBlock _$TutorBlockFromJson(
  Map<String, dynamic> json
) {
        switch (json['type']) {
                  case 'text':
          return TextBlock.fromJson(
            json
          );
                case 'math':
          return MathBlock.fromJson(
            json
          );
                case 'steps':
          return StepsBlock.fromJson(
            json
          );
                case 'question':
          return QuestionBlock.fromJson(
            json
          );
                case 'hint':
          return HintBlock.fromJson(
            json
          );
                case 'feedback':
          return FeedbackBlock.fromJson(
            json
          );
                case 'verdict':
          return VerdictBlock.fromJson(
            json
          );
                case 'function_plot':
          return FunctionPlotBlock.fromJson(
            json
          );
                case 'interactive':
          return InteractiveBlock.fromJson(
            json
          );
                case 'summary':
          return SummaryBlock.fromJson(
            json
          );
                case 'variant':
          return VariantBlock.fromJson(
            json
          );
                case 'next_step':
          return NextStepBlock.fromJson(
            json
          );
                case 'beat':
          return BeatBlock.fromJson(
            json
          );
        
          default:
            return UnsupportedBlock.fromJson(
  json
);
        }
      
}

/// @nodoc
mixin _$TutorBlock {

 String get id;
/// Create a copy of TutorBlock
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$TutorBlockCopyWith<TutorBlock> get copyWith => _$TutorBlockCopyWithImpl<TutorBlock>(this as TutorBlock, _$identity);

  /// Serializes this TutorBlock to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as TutorBlock;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is TutorBlock&&(identical(other.id, _this.id) || other.id == _this.id));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as TutorBlock;
  return Object.hash(runtimeType,_this.id);
}

@override
String toString() {
  final _this = this as TutorBlock;
  return 'TutorBlock(id: ${_this.id})';
}


}

/// @nodoc
abstract mixin class $TutorBlockCopyWith<$Res>  {
  factory $TutorBlockCopyWith(TutorBlock value, $Res Function(TutorBlock) _then) = _$TutorBlockCopyWithImpl;
@useResult
$Res call({
 String id
});




}
/// @nodoc
class _$TutorBlockCopyWithImpl<$Res>
    implements $TutorBlockCopyWith<$Res> {
  _$TutorBlockCopyWithImpl(this._self, this._then);

  final TutorBlock _self;
  final $Res Function(TutorBlock) _then;

/// Create a copy of TutorBlock
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? id = null,}) {
  return _then(_self.copyWith(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,
  ));
}

}


/// Adds pattern-matching-related methods to [TutorBlock].
extension TutorBlockPatterns on TutorBlock {
/// A variant of `map` that fallback to returning `orElse`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeMap<TResult extends Object?>({TResult Function( TextBlock value)?  text,TResult Function( MathBlock value)?  math,TResult Function( StepsBlock value)?  steps,TResult Function( QuestionBlock value)?  question,TResult Function( HintBlock value)?  hint,TResult Function( FeedbackBlock value)?  feedback,TResult Function( VerdictBlock value)?  verdict,TResult Function( FunctionPlotBlock value)?  functionPlot,TResult Function( InteractiveBlock value)?  interactive,TResult Function( SummaryBlock value)?  summary,TResult Function( VariantBlock value)?  variant,TResult Function( NextStepBlock value)?  nextStep,TResult Function( BeatBlock value)?  beat,TResult Function( UnsupportedBlock value)?  unsupported,required TResult orElse(),}){
final _that = this;
switch (_that) {
case TextBlock() when text != null:
return text(_that);case MathBlock() when math != null:
return math(_that);case StepsBlock() when steps != null:
return steps(_that);case QuestionBlock() when question != null:
return question(_that);case HintBlock() when hint != null:
return hint(_that);case FeedbackBlock() when feedback != null:
return feedback(_that);case VerdictBlock() when verdict != null:
return verdict(_that);case FunctionPlotBlock() when functionPlot != null:
return functionPlot(_that);case InteractiveBlock() when interactive != null:
return interactive(_that);case SummaryBlock() when summary != null:
return summary(_that);case VariantBlock() when variant != null:
return variant(_that);case NextStepBlock() when nextStep != null:
return nextStep(_that);case BeatBlock() when beat != null:
return beat(_that);case UnsupportedBlock() when unsupported != null:
return unsupported(_that);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// Callbacks receives the raw object, upcasted.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case final Subclass2 value:
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult map<TResult extends Object?>({required TResult Function( TextBlock value)  text,required TResult Function( MathBlock value)  math,required TResult Function( StepsBlock value)  steps,required TResult Function( QuestionBlock value)  question,required TResult Function( HintBlock value)  hint,required TResult Function( FeedbackBlock value)  feedback,required TResult Function( VerdictBlock value)  verdict,required TResult Function( FunctionPlotBlock value)  functionPlot,required TResult Function( InteractiveBlock value)  interactive,required TResult Function( SummaryBlock value)  summary,required TResult Function( VariantBlock value)  variant,required TResult Function( NextStepBlock value)  nextStep,required TResult Function( BeatBlock value)  beat,required TResult Function( UnsupportedBlock value)  unsupported,}){
final _that = this;
switch (_that) {
case TextBlock():
return text(_that);case MathBlock():
return math(_that);case StepsBlock():
return steps(_that);case QuestionBlock():
return question(_that);case HintBlock():
return hint(_that);case FeedbackBlock():
return feedback(_that);case VerdictBlock():
return verdict(_that);case FunctionPlotBlock():
return functionPlot(_that);case InteractiveBlock():
return interactive(_that);case SummaryBlock():
return summary(_that);case VariantBlock():
return variant(_that);case NextStepBlock():
return nextStep(_that);case BeatBlock():
return beat(_that);case UnsupportedBlock():
return unsupported(_that);}
}
/// A variant of `map` that fallback to returning `null`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>({TResult? Function( TextBlock value)?  text,TResult? Function( MathBlock value)?  math,TResult? Function( StepsBlock value)?  steps,TResult? Function( QuestionBlock value)?  question,TResult? Function( HintBlock value)?  hint,TResult? Function( FeedbackBlock value)?  feedback,TResult? Function( VerdictBlock value)?  verdict,TResult? Function( FunctionPlotBlock value)?  functionPlot,TResult? Function( InteractiveBlock value)?  interactive,TResult? Function( SummaryBlock value)?  summary,TResult? Function( VariantBlock value)?  variant,TResult? Function( NextStepBlock value)?  nextStep,TResult? Function( BeatBlock value)?  beat,TResult? Function( UnsupportedBlock value)?  unsupported,}){
final _that = this;
switch (_that) {
case TextBlock() when text != null:
return text(_that);case MathBlock() when math != null:
return math(_that);case StepsBlock() when steps != null:
return steps(_that);case QuestionBlock() when question != null:
return question(_that);case HintBlock() when hint != null:
return hint(_that);case FeedbackBlock() when feedback != null:
return feedback(_that);case VerdictBlock() when verdict != null:
return verdict(_that);case FunctionPlotBlock() when functionPlot != null:
return functionPlot(_that);case InteractiveBlock() when interactive != null:
return interactive(_that);case SummaryBlock() when summary != null:
return summary(_that);case VariantBlock() when variant != null:
return variant(_that);case NextStepBlock() when nextStep != null:
return nextStep(_that);case BeatBlock() when beat != null:
return beat(_that);case UnsupportedBlock() when unsupported != null:
return unsupported(_that);case _:
  return null;

}
}
/// A variant of `when` that fallback to an `orElse` callback.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>({TResult Function( String id,  String markdown)?  text,TResult Function( String id,  String latex)?  math,TResult Function( String id,  String? title,  List<String> items)?  steps,TResult Function( String id,  String markdown)?  question,TResult Function( String id,  int level,  String markdown)?  hint,TResult Function( String id,  FeedbackTone tone,  String markdown)?  feedback,TResult Function( String id, @JsonKey(unknownEnumValue: AnswerVerdict.unknown)  AnswerVerdict verdict)?  verdict,TResult Function( String id,  List<PlotSeries> series,  double xMin,  double xMax,  double? yMin,  double? yMax,  List<PlotPoint> points,  String? caption)?  functionPlot,TResult Function( String id,  String html,  double height,  String? title)?  interactive,TResult Function( String id,  String title,  List<String> points)?  summary,TResult Function( String id,  Problem problem)?  variant,TResult Function( String id, @JsonKey(unknownEnumValue: NextStepAction.unknown)  NextStepAction action,  String? knowledgePointId,  String? skillId,  Problem? problem)?  nextStep,TResult Function( String id,  String say,  List<BoardAct> acts)?  beat,TResult Function( String id)?  unsupported,required TResult orElse(),}) {final _that = this;
switch (_that) {
case TextBlock() when text != null:
return text(_that.id,_that.markdown);case MathBlock() when math != null:
return math(_that.id,_that.latex);case StepsBlock() when steps != null:
return steps(_that.id,_that.title,_that.items);case QuestionBlock() when question != null:
return question(_that.id,_that.markdown);case HintBlock() when hint != null:
return hint(_that.id,_that.level,_that.markdown);case FeedbackBlock() when feedback != null:
return feedback(_that.id,_that.tone,_that.markdown);case VerdictBlock() when verdict != null:
return verdict(_that.id,_that.verdict);case FunctionPlotBlock() when functionPlot != null:
return functionPlot(_that.id,_that.series,_that.xMin,_that.xMax,_that.yMin,_that.yMax,_that.points,_that.caption);case InteractiveBlock() when interactive != null:
return interactive(_that.id,_that.html,_that.height,_that.title);case SummaryBlock() when summary != null:
return summary(_that.id,_that.title,_that.points);case VariantBlock() when variant != null:
return variant(_that.id,_that.problem);case NextStepBlock() when nextStep != null:
return nextStep(_that.id,_that.action,_that.knowledgePointId,_that.skillId,_that.problem);case BeatBlock() when beat != null:
return beat(_that.id,_that.say,_that.acts);case UnsupportedBlock() when unsupported != null:
return unsupported(_that.id);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// As opposed to `map`, this offers destructuring.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case Subclass2(:final field2):
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult when<TResult extends Object?>({required TResult Function( String id,  String markdown)  text,required TResult Function( String id,  String latex)  math,required TResult Function( String id,  String? title,  List<String> items)  steps,required TResult Function( String id,  String markdown)  question,required TResult Function( String id,  int level,  String markdown)  hint,required TResult Function( String id,  FeedbackTone tone,  String markdown)  feedback,required TResult Function( String id, @JsonKey(unknownEnumValue: AnswerVerdict.unknown)  AnswerVerdict verdict)  verdict,required TResult Function( String id,  List<PlotSeries> series,  double xMin,  double xMax,  double? yMin,  double? yMax,  List<PlotPoint> points,  String? caption)  functionPlot,required TResult Function( String id,  String html,  double height,  String? title)  interactive,required TResult Function( String id,  String title,  List<String> points)  summary,required TResult Function( String id,  Problem problem)  variant,required TResult Function( String id, @JsonKey(unknownEnumValue: NextStepAction.unknown)  NextStepAction action,  String? knowledgePointId,  String? skillId,  Problem? problem)  nextStep,required TResult Function( String id,  String say,  List<BoardAct> acts)  beat,required TResult Function( String id)  unsupported,}) {final _that = this;
switch (_that) {
case TextBlock():
return text(_that.id,_that.markdown);case MathBlock():
return math(_that.id,_that.latex);case StepsBlock():
return steps(_that.id,_that.title,_that.items);case QuestionBlock():
return question(_that.id,_that.markdown);case HintBlock():
return hint(_that.id,_that.level,_that.markdown);case FeedbackBlock():
return feedback(_that.id,_that.tone,_that.markdown);case VerdictBlock():
return verdict(_that.id,_that.verdict);case FunctionPlotBlock():
return functionPlot(_that.id,_that.series,_that.xMin,_that.xMax,_that.yMin,_that.yMax,_that.points,_that.caption);case InteractiveBlock():
return interactive(_that.id,_that.html,_that.height,_that.title);case SummaryBlock():
return summary(_that.id,_that.title,_that.points);case VariantBlock():
return variant(_that.id,_that.problem);case NextStepBlock():
return nextStep(_that.id,_that.action,_that.knowledgePointId,_that.skillId,_that.problem);case BeatBlock():
return beat(_that.id,_that.say,_that.acts);case UnsupportedBlock():
return unsupported(_that.id);}
}
/// A variant of `when` that fallback to returning `null`
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>({TResult? Function( String id,  String markdown)?  text,TResult? Function( String id,  String latex)?  math,TResult? Function( String id,  String? title,  List<String> items)?  steps,TResult? Function( String id,  String markdown)?  question,TResult? Function( String id,  int level,  String markdown)?  hint,TResult? Function( String id,  FeedbackTone tone,  String markdown)?  feedback,TResult? Function( String id, @JsonKey(unknownEnumValue: AnswerVerdict.unknown)  AnswerVerdict verdict)?  verdict,TResult? Function( String id,  List<PlotSeries> series,  double xMin,  double xMax,  double? yMin,  double? yMax,  List<PlotPoint> points,  String? caption)?  functionPlot,TResult? Function( String id,  String html,  double height,  String? title)?  interactive,TResult? Function( String id,  String title,  List<String> points)?  summary,TResult? Function( String id,  Problem problem)?  variant,TResult? Function( String id, @JsonKey(unknownEnumValue: NextStepAction.unknown)  NextStepAction action,  String? knowledgePointId,  String? skillId,  Problem? problem)?  nextStep,TResult? Function( String id,  String say,  List<BoardAct> acts)?  beat,TResult? Function( String id)?  unsupported,}) {final _that = this;
switch (_that) {
case TextBlock() when text != null:
return text(_that.id,_that.markdown);case MathBlock() when math != null:
return math(_that.id,_that.latex);case StepsBlock() when steps != null:
return steps(_that.id,_that.title,_that.items);case QuestionBlock() when question != null:
return question(_that.id,_that.markdown);case HintBlock() when hint != null:
return hint(_that.id,_that.level,_that.markdown);case FeedbackBlock() when feedback != null:
return feedback(_that.id,_that.tone,_that.markdown);case VerdictBlock() when verdict != null:
return verdict(_that.id,_that.verdict);case FunctionPlotBlock() when functionPlot != null:
return functionPlot(_that.id,_that.series,_that.xMin,_that.xMax,_that.yMin,_that.yMax,_that.points,_that.caption);case InteractiveBlock() when interactive != null:
return interactive(_that.id,_that.html,_that.height,_that.title);case SummaryBlock() when summary != null:
return summary(_that.id,_that.title,_that.points);case VariantBlock() when variant != null:
return variant(_that.id,_that.problem);case NextStepBlock() when nextStep != null:
return nextStep(_that.id,_that.action,_that.knowledgePointId,_that.skillId,_that.problem);case BeatBlock() when beat != null:
return beat(_that.id,_that.say,_that.acts);case UnsupportedBlock() when unsupported != null:
return unsupported(_that.id);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class TextBlock implements TutorBlock {
  const TextBlock({required this.id, required this.markdown,  String? $type}): $type = $type ?? 'text';
  factory TextBlock.fromJson(Map<String, dynamic> json) => _$TextBlockFromJson(json);

@override final  String id;
 final  String markdown;

@JsonKey(name: 'type')
final String $type;


/// Create a copy of TutorBlock
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$TextBlockCopyWith<TextBlock> get copyWith => _$TextBlockCopyWithImpl<TextBlock>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$TextBlockToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is TextBlock&&(identical(other.id, id) || other.id == id)&&(identical(other.markdown, markdown) || other.markdown == markdown));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,id,markdown);
}

@override
String toString() {
    return 'TutorBlock.text(id: $id, markdown: $markdown)';
}


}

/// @nodoc
abstract mixin class $TextBlockCopyWith<$Res> implements $TutorBlockCopyWith<$Res> {
  factory $TextBlockCopyWith(TextBlock value, $Res Function(TextBlock) _then) = _$TextBlockCopyWithImpl;
@override @useResult
$Res call({
 String id, String markdown
});




}
/// @nodoc
class _$TextBlockCopyWithImpl<$Res>
    implements $TextBlockCopyWith<$Res> {
  _$TextBlockCopyWithImpl(this._self, this._then);

  final TextBlock _self;
  final $Res Function(TextBlock) _then;

/// Create a copy of TutorBlock
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? id = null,Object? markdown = null,}) {
  return _then(TextBlock(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,markdown: null == markdown ? _self.markdown : markdown // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}

/// @nodoc
@JsonSerializable()

class MathBlock implements TutorBlock {
  const MathBlock({required this.id, required this.latex,  String? $type}): $type = $type ?? 'math';
  factory MathBlock.fromJson(Map<String, dynamic> json) => _$MathBlockFromJson(json);

@override final  String id;
 final  String latex;

@JsonKey(name: 'type')
final String $type;


/// Create a copy of TutorBlock
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$MathBlockCopyWith<MathBlock> get copyWith => _$MathBlockCopyWithImpl<MathBlock>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$MathBlockToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is MathBlock&&(identical(other.id, id) || other.id == id)&&(identical(other.latex, latex) || other.latex == latex));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,id,latex);
}

@override
String toString() {
    return 'TutorBlock.math(id: $id, latex: $latex)';
}


}

/// @nodoc
abstract mixin class $MathBlockCopyWith<$Res> implements $TutorBlockCopyWith<$Res> {
  factory $MathBlockCopyWith(MathBlock value, $Res Function(MathBlock) _then) = _$MathBlockCopyWithImpl;
@override @useResult
$Res call({
 String id, String latex
});




}
/// @nodoc
class _$MathBlockCopyWithImpl<$Res>
    implements $MathBlockCopyWith<$Res> {
  _$MathBlockCopyWithImpl(this._self, this._then);

  final MathBlock _self;
  final $Res Function(MathBlock) _then;

/// Create a copy of TutorBlock
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? id = null,Object? latex = null,}) {
  return _then(MathBlock(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,latex: null == latex ? _self.latex : latex // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}

/// @nodoc
@JsonSerializable()

class StepsBlock implements TutorBlock {
  const StepsBlock({required this.id, this.title, required  List<String> items,  String? $type}): _items = items,$type = $type ?? 'steps';
  factory StepsBlock.fromJson(Map<String, dynamic> json) => _$StepsBlockFromJson(json);

@override final  String id;
 final  String? title;
 final  List<String> _items;
 List<String> get items {
  if (_items is EqualUnmodifiableListView) return _items;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_items);
}


@JsonKey(name: 'type')
final String $type;


/// Create a copy of TutorBlock
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$StepsBlockCopyWith<StepsBlock> get copyWith => _$StepsBlockCopyWithImpl<StepsBlock>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$StepsBlockToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is StepsBlock&&(identical(other.id, id) || other.id == id)&&(identical(other.title, title) || other.title == title)&&const DeepCollectionEquality().equals(other.items, _items));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,id,title,const DeepCollectionEquality().hash(_items));
}

@override
String toString() {
    return 'TutorBlock.steps(id: $id, title: $title, items: $items)';
}


}

/// @nodoc
abstract mixin class $StepsBlockCopyWith<$Res> implements $TutorBlockCopyWith<$Res> {
  factory $StepsBlockCopyWith(StepsBlock value, $Res Function(StepsBlock) _then) = _$StepsBlockCopyWithImpl;
@override @useResult
$Res call({
 String id, String? title, List<String> items
});




}
/// @nodoc
class _$StepsBlockCopyWithImpl<$Res>
    implements $StepsBlockCopyWith<$Res> {
  _$StepsBlockCopyWithImpl(this._self, this._then);

  final StepsBlock _self;
  final $Res Function(StepsBlock) _then;

/// Create a copy of TutorBlock
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? id = null,Object? title = freezed,Object? items = null,}) {
  return _then(StepsBlock(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,title: freezed == title ? _self.title : title // ignore: cast_nullable_to_non_nullable
as String?,items: null == items ? _self._items : items // ignore: cast_nullable_to_non_nullable
as List<String>,
  ));
}


}

/// @nodoc
@JsonSerializable()

class QuestionBlock implements TutorBlock {
  const QuestionBlock({required this.id, required this.markdown,  String? $type}): $type = $type ?? 'question';
  factory QuestionBlock.fromJson(Map<String, dynamic> json) => _$QuestionBlockFromJson(json);

@override final  String id;
 final  String markdown;

@JsonKey(name: 'type')
final String $type;


/// Create a copy of TutorBlock
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$QuestionBlockCopyWith<QuestionBlock> get copyWith => _$QuestionBlockCopyWithImpl<QuestionBlock>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$QuestionBlockToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is QuestionBlock&&(identical(other.id, id) || other.id == id)&&(identical(other.markdown, markdown) || other.markdown == markdown));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,id,markdown);
}

@override
String toString() {
    return 'TutorBlock.question(id: $id, markdown: $markdown)';
}


}

/// @nodoc
abstract mixin class $QuestionBlockCopyWith<$Res> implements $TutorBlockCopyWith<$Res> {
  factory $QuestionBlockCopyWith(QuestionBlock value, $Res Function(QuestionBlock) _then) = _$QuestionBlockCopyWithImpl;
@override @useResult
$Res call({
 String id, String markdown
});




}
/// @nodoc
class _$QuestionBlockCopyWithImpl<$Res>
    implements $QuestionBlockCopyWith<$Res> {
  _$QuestionBlockCopyWithImpl(this._self, this._then);

  final QuestionBlock _self;
  final $Res Function(QuestionBlock) _then;

/// Create a copy of TutorBlock
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? id = null,Object? markdown = null,}) {
  return _then(QuestionBlock(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,markdown: null == markdown ? _self.markdown : markdown // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}

/// @nodoc
@JsonSerializable()

class HintBlock implements TutorBlock {
  const HintBlock({required this.id, required this.level, required this.markdown,  String? $type}): $type = $type ?? 'hint';
  factory HintBlock.fromJson(Map<String, dynamic> json) => _$HintBlockFromJson(json);

@override final  String id;
 final  int level;
 final  String markdown;

@JsonKey(name: 'type')
final String $type;


/// Create a copy of TutorBlock
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$HintBlockCopyWith<HintBlock> get copyWith => _$HintBlockCopyWithImpl<HintBlock>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$HintBlockToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is HintBlock&&(identical(other.id, id) || other.id == id)&&(identical(other.level, level) || other.level == level)&&(identical(other.markdown, markdown) || other.markdown == markdown));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,id,level,markdown);
}

@override
String toString() {
    return 'TutorBlock.hint(id: $id, level: $level, markdown: $markdown)';
}


}

/// @nodoc
abstract mixin class $HintBlockCopyWith<$Res> implements $TutorBlockCopyWith<$Res> {
  factory $HintBlockCopyWith(HintBlock value, $Res Function(HintBlock) _then) = _$HintBlockCopyWithImpl;
@override @useResult
$Res call({
 String id, int level, String markdown
});




}
/// @nodoc
class _$HintBlockCopyWithImpl<$Res>
    implements $HintBlockCopyWith<$Res> {
  _$HintBlockCopyWithImpl(this._self, this._then);

  final HintBlock _self;
  final $Res Function(HintBlock) _then;

/// Create a copy of TutorBlock
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? id = null,Object? level = null,Object? markdown = null,}) {
  return _then(HintBlock(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,level: null == level ? _self.level : level // ignore: cast_nullable_to_non_nullable
as int,markdown: null == markdown ? _self.markdown : markdown // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}

/// @nodoc
@JsonSerializable()

class FeedbackBlock implements TutorBlock {
  const FeedbackBlock({required this.id, required this.tone, required this.markdown,  String? $type}): $type = $type ?? 'feedback';
  factory FeedbackBlock.fromJson(Map<String, dynamic> json) => _$FeedbackBlockFromJson(json);

@override final  String id;
 final  FeedbackTone tone;
 final  String markdown;

@JsonKey(name: 'type')
final String $type;


/// Create a copy of TutorBlock
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$FeedbackBlockCopyWith<FeedbackBlock> get copyWith => _$FeedbackBlockCopyWithImpl<FeedbackBlock>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$FeedbackBlockToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is FeedbackBlock&&(identical(other.id, id) || other.id == id)&&(identical(other.tone, tone) || other.tone == tone)&&(identical(other.markdown, markdown) || other.markdown == markdown));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,id,tone,markdown);
}

@override
String toString() {
    return 'TutorBlock.feedback(id: $id, tone: $tone, markdown: $markdown)';
}


}

/// @nodoc
abstract mixin class $FeedbackBlockCopyWith<$Res> implements $TutorBlockCopyWith<$Res> {
  factory $FeedbackBlockCopyWith(FeedbackBlock value, $Res Function(FeedbackBlock) _then) = _$FeedbackBlockCopyWithImpl;
@override @useResult
$Res call({
 String id, FeedbackTone tone, String markdown
});




}
/// @nodoc
class _$FeedbackBlockCopyWithImpl<$Res>
    implements $FeedbackBlockCopyWith<$Res> {
  _$FeedbackBlockCopyWithImpl(this._self, this._then);

  final FeedbackBlock _self;
  final $Res Function(FeedbackBlock) _then;

/// Create a copy of TutorBlock
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? id = null,Object? tone = null,Object? markdown = null,}) {
  return _then(FeedbackBlock(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,tone: null == tone ? _self.tone : tone // ignore: cast_nullable_to_non_nullable
as FeedbackTone,markdown: null == markdown ? _self.markdown : markdown // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}

/// @nodoc
@JsonSerializable()

class VerdictBlock implements TutorBlock {
  const VerdictBlock({required this.id, @JsonKey(unknownEnumValue: AnswerVerdict.unknown) required this.verdict,  String? $type}): $type = $type ?? 'verdict';
  factory VerdictBlock.fromJson(Map<String, dynamic> json) => _$VerdictBlockFromJson(json);

@override final  String id;
@JsonKey(unknownEnumValue: AnswerVerdict.unknown) final  AnswerVerdict verdict;

@JsonKey(name: 'type')
final String $type;


/// Create a copy of TutorBlock
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$VerdictBlockCopyWith<VerdictBlock> get copyWith => _$VerdictBlockCopyWithImpl<VerdictBlock>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$VerdictBlockToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is VerdictBlock&&(identical(other.id, id) || other.id == id)&&(identical(other.verdict, verdict) || other.verdict == verdict));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,id,verdict);
}

@override
String toString() {
    return 'TutorBlock.verdict(id: $id, verdict: $verdict)';
}


}

/// @nodoc
abstract mixin class $VerdictBlockCopyWith<$Res> implements $TutorBlockCopyWith<$Res> {
  factory $VerdictBlockCopyWith(VerdictBlock value, $Res Function(VerdictBlock) _then) = _$VerdictBlockCopyWithImpl;
@override @useResult
$Res call({
 String id,@JsonKey(unknownEnumValue: AnswerVerdict.unknown) AnswerVerdict verdict
});




}
/// @nodoc
class _$VerdictBlockCopyWithImpl<$Res>
    implements $VerdictBlockCopyWith<$Res> {
  _$VerdictBlockCopyWithImpl(this._self, this._then);

  final VerdictBlock _self;
  final $Res Function(VerdictBlock) _then;

/// Create a copy of TutorBlock
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? id = null,Object? verdict = null,}) {
  return _then(VerdictBlock(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,verdict: null == verdict ? _self.verdict : verdict // ignore: cast_nullable_to_non_nullable
as AnswerVerdict,
  ));
}


}

/// @nodoc
@JsonSerializable()

class FunctionPlotBlock implements TutorBlock {
  const FunctionPlotBlock({required this.id, required  List<PlotSeries> series, this.xMin = -5.0, this.xMax = 5.0, this.yMin, this.yMax,  List<PlotPoint> points = const <PlotPoint>[], this.caption,  String? $type}): _series = series,_points = points,$type = $type ?? 'function_plot';
  factory FunctionPlotBlock.fromJson(Map<String, dynamic> json) => _$FunctionPlotBlockFromJson(json);

@override final  String id;
 final  List<PlotSeries> _series;
 List<PlotSeries> get series {
  if (_series is EqualUnmodifiableListView) return _series;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_series);
}

@JsonKey() final  double xMin;
@JsonKey() final  double xMax;
 final  double? yMin;
 final  double? yMax;
 final  List<PlotPoint> _points;
@JsonKey() List<PlotPoint> get points {
  if (_points is EqualUnmodifiableListView) return _points;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_points);
}

 final  String? caption;

@JsonKey(name: 'type')
final String $type;


/// Create a copy of TutorBlock
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$FunctionPlotBlockCopyWith<FunctionPlotBlock> get copyWith => _$FunctionPlotBlockCopyWithImpl<FunctionPlotBlock>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$FunctionPlotBlockToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is FunctionPlotBlock&&(identical(other.id, id) || other.id == id)&&const DeepCollectionEquality().equals(other.series, _series)&&(identical(other.xMin, xMin) || other.xMin == xMin)&&(identical(other.xMax, xMax) || other.xMax == xMax)&&(identical(other.yMin, yMin) || other.yMin == yMin)&&(identical(other.yMax, yMax) || other.yMax == yMax)&&const DeepCollectionEquality().equals(other.points, _points)&&(identical(other.caption, caption) || other.caption == caption));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,id,const DeepCollectionEquality().hash(_series),xMin,xMax,yMin,yMax,const DeepCollectionEquality().hash(_points),caption);
}

@override
String toString() {
    return 'TutorBlock.functionPlot(id: $id, series: $series, xMin: $xMin, xMax: $xMax, yMin: $yMin, yMax: $yMax, points: $points, caption: $caption)';
}


}

/// @nodoc
abstract mixin class $FunctionPlotBlockCopyWith<$Res> implements $TutorBlockCopyWith<$Res> {
  factory $FunctionPlotBlockCopyWith(FunctionPlotBlock value, $Res Function(FunctionPlotBlock) _then) = _$FunctionPlotBlockCopyWithImpl;
@override @useResult
$Res call({
 String id, List<PlotSeries> series, double xMin, double xMax, double? yMin, double? yMax, List<PlotPoint> points, String? caption
});




}
/// @nodoc
class _$FunctionPlotBlockCopyWithImpl<$Res>
    implements $FunctionPlotBlockCopyWith<$Res> {
  _$FunctionPlotBlockCopyWithImpl(this._self, this._then);

  final FunctionPlotBlock _self;
  final $Res Function(FunctionPlotBlock) _then;

/// Create a copy of TutorBlock
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? id = null,Object? series = null,Object? xMin = null,Object? xMax = null,Object? yMin = freezed,Object? yMax = freezed,Object? points = null,Object? caption = freezed,}) {
  return _then(FunctionPlotBlock(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,series: null == series ? _self._series : series // ignore: cast_nullable_to_non_nullable
as List<PlotSeries>,xMin: null == xMin ? _self.xMin : xMin // ignore: cast_nullable_to_non_nullable
as double,xMax: null == xMax ? _self.xMax : xMax // ignore: cast_nullable_to_non_nullable
as double,yMin: freezed == yMin ? _self.yMin : yMin // ignore: cast_nullable_to_non_nullable
as double?,yMax: freezed == yMax ? _self.yMax : yMax // ignore: cast_nullable_to_non_nullable
as double?,points: null == points ? _self._points : points // ignore: cast_nullable_to_non_nullable
as List<PlotPoint>,caption: freezed == caption ? _self.caption : caption // ignore: cast_nullable_to_non_nullable
as String?,
  ));
}


}

/// @nodoc
@JsonSerializable()

class InteractiveBlock implements TutorBlock {
  const InteractiveBlock({required this.id, required this.html, this.height = 320.0, this.title,  String? $type}): $type = $type ?? 'interactive';
  factory InteractiveBlock.fromJson(Map<String, dynamic> json) => _$InteractiveBlockFromJson(json);

@override final  String id;
 final  String html;
@JsonKey() final  double height;
 final  String? title;

@JsonKey(name: 'type')
final String $type;


/// Create a copy of TutorBlock
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$InteractiveBlockCopyWith<InteractiveBlock> get copyWith => _$InteractiveBlockCopyWithImpl<InteractiveBlock>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$InteractiveBlockToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is InteractiveBlock&&(identical(other.id, id) || other.id == id)&&(identical(other.html, html) || other.html == html)&&(identical(other.height, height) || other.height == height)&&(identical(other.title, title) || other.title == title));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,id,html,height,title);
}

@override
String toString() {
    return 'TutorBlock.interactive(id: $id, html: $html, height: $height, title: $title)';
}


}

/// @nodoc
abstract mixin class $InteractiveBlockCopyWith<$Res> implements $TutorBlockCopyWith<$Res> {
  factory $InteractiveBlockCopyWith(InteractiveBlock value, $Res Function(InteractiveBlock) _then) = _$InteractiveBlockCopyWithImpl;
@override @useResult
$Res call({
 String id, String html, double height, String? title
});




}
/// @nodoc
class _$InteractiveBlockCopyWithImpl<$Res>
    implements $InteractiveBlockCopyWith<$Res> {
  _$InteractiveBlockCopyWithImpl(this._self, this._then);

  final InteractiveBlock _self;
  final $Res Function(InteractiveBlock) _then;

/// Create a copy of TutorBlock
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? id = null,Object? html = null,Object? height = null,Object? title = freezed,}) {
  return _then(InteractiveBlock(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,html: null == html ? _self.html : html // ignore: cast_nullable_to_non_nullable
as String,height: null == height ? _self.height : height // ignore: cast_nullable_to_non_nullable
as double,title: freezed == title ? _self.title : title // ignore: cast_nullable_to_non_nullable
as String?,
  ));
}


}

/// @nodoc
@JsonSerializable()

class SummaryBlock implements TutorBlock {
  const SummaryBlock({required this.id, required this.title, required  List<String> points,  String? $type}): _points = points,$type = $type ?? 'summary';
  factory SummaryBlock.fromJson(Map<String, dynamic> json) => _$SummaryBlockFromJson(json);

@override final  String id;
 final  String title;
 final  List<String> _points;
 List<String> get points {
  if (_points is EqualUnmodifiableListView) return _points;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_points);
}


@JsonKey(name: 'type')
final String $type;


/// Create a copy of TutorBlock
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$SummaryBlockCopyWith<SummaryBlock> get copyWith => _$SummaryBlockCopyWithImpl<SummaryBlock>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$SummaryBlockToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is SummaryBlock&&(identical(other.id, id) || other.id == id)&&(identical(other.title, title) || other.title == title)&&const DeepCollectionEquality().equals(other.points, _points));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,id,title,const DeepCollectionEquality().hash(_points));
}

@override
String toString() {
    return 'TutorBlock.summary(id: $id, title: $title, points: $points)';
}


}

/// @nodoc
abstract mixin class $SummaryBlockCopyWith<$Res> implements $TutorBlockCopyWith<$Res> {
  factory $SummaryBlockCopyWith(SummaryBlock value, $Res Function(SummaryBlock) _then) = _$SummaryBlockCopyWithImpl;
@override @useResult
$Res call({
 String id, String title, List<String> points
});




}
/// @nodoc
class _$SummaryBlockCopyWithImpl<$Res>
    implements $SummaryBlockCopyWith<$Res> {
  _$SummaryBlockCopyWithImpl(this._self, this._then);

  final SummaryBlock _self;
  final $Res Function(SummaryBlock) _then;

/// Create a copy of TutorBlock
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? id = null,Object? title = null,Object? points = null,}) {
  return _then(SummaryBlock(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,title: null == title ? _self.title : title // ignore: cast_nullable_to_non_nullable
as String,points: null == points ? _self._points : points // ignore: cast_nullable_to_non_nullable
as List<String>,
  ));
}


}

/// @nodoc
@JsonSerializable()

class VariantBlock implements TutorBlock {
  const VariantBlock({required this.id, required this.problem,  String? $type}): $type = $type ?? 'variant';
  factory VariantBlock.fromJson(Map<String, dynamic> json) => _$VariantBlockFromJson(json);

@override final  String id;
 final  Problem problem;

@JsonKey(name: 'type')
final String $type;


/// Create a copy of TutorBlock
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$VariantBlockCopyWith<VariantBlock> get copyWith => _$VariantBlockCopyWithImpl<VariantBlock>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$VariantBlockToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is VariantBlock&&(identical(other.id, id) || other.id == id)&&(identical(other.problem, problem) || other.problem == problem));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,id,problem);
}

@override
String toString() {
    return 'TutorBlock.variant(id: $id, problem: $problem)';
}


}

/// @nodoc
abstract mixin class $VariantBlockCopyWith<$Res> implements $TutorBlockCopyWith<$Res> {
  factory $VariantBlockCopyWith(VariantBlock value, $Res Function(VariantBlock) _then) = _$VariantBlockCopyWithImpl;
@override @useResult
$Res call({
 String id, Problem problem
});


$ProblemCopyWith<$Res> get problem;

}
/// @nodoc
class _$VariantBlockCopyWithImpl<$Res>
    implements $VariantBlockCopyWith<$Res> {
  _$VariantBlockCopyWithImpl(this._self, this._then);

  final VariantBlock _self;
  final $Res Function(VariantBlock) _then;

/// Create a copy of TutorBlock
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? id = null,Object? problem = null,}) {
  return _then(VariantBlock(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,problem: null == problem ? _self.problem : problem // ignore: cast_nullable_to_non_nullable
as Problem,
  ));
}

/// Create a copy of TutorBlock
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$ProblemCopyWith<$Res> get problem {
  
  return $ProblemCopyWith<$Res>(_self.problem, (value) {
    return _then(_self.copyWith(problem: value));
  });
}
}

/// @nodoc
@JsonSerializable()

class NextStepBlock implements TutorBlock {
  const NextStepBlock({required this.id, @JsonKey(unknownEnumValue: NextStepAction.unknown) required this.action, this.knowledgePointId, this.skillId, this.problem,  String? $type}): $type = $type ?? 'next_step';
  factory NextStepBlock.fromJson(Map<String, dynamic> json) => _$NextStepBlockFromJson(json);

@override final  String id;
@JsonKey(unknownEnumValue: NextStepAction.unknown) final  NextStepAction action;
 final  String? knowledgePointId;
 final  String? skillId;
 final  Problem? problem;

@JsonKey(name: 'type')
final String $type;


/// Create a copy of TutorBlock
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$NextStepBlockCopyWith<NextStepBlock> get copyWith => _$NextStepBlockCopyWithImpl<NextStepBlock>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$NextStepBlockToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is NextStepBlock&&(identical(other.id, id) || other.id == id)&&(identical(other.action, action) || other.action == action)&&(identical(other.knowledgePointId, knowledgePointId) || other.knowledgePointId == knowledgePointId)&&(identical(other.skillId, skillId) || other.skillId == skillId)&&(identical(other.problem, problem) || other.problem == problem));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,id,action,knowledgePointId,skillId,problem);
}

@override
String toString() {
    return 'TutorBlock.nextStep(id: $id, action: $action, knowledgePointId: $knowledgePointId, skillId: $skillId, problem: $problem)';
}


}

/// @nodoc
abstract mixin class $NextStepBlockCopyWith<$Res> implements $TutorBlockCopyWith<$Res> {
  factory $NextStepBlockCopyWith(NextStepBlock value, $Res Function(NextStepBlock) _then) = _$NextStepBlockCopyWithImpl;
@override @useResult
$Res call({
 String id,@JsonKey(unknownEnumValue: NextStepAction.unknown) NextStepAction action, String? knowledgePointId, String? skillId, Problem? problem
});


$ProblemCopyWith<$Res>? get problem;

}
/// @nodoc
class _$NextStepBlockCopyWithImpl<$Res>
    implements $NextStepBlockCopyWith<$Res> {
  _$NextStepBlockCopyWithImpl(this._self, this._then);

  final NextStepBlock _self;
  final $Res Function(NextStepBlock) _then;

/// Create a copy of TutorBlock
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? id = null,Object? action = null,Object? knowledgePointId = freezed,Object? skillId = freezed,Object? problem = freezed,}) {
  return _then(NextStepBlock(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,action: null == action ? _self.action : action // ignore: cast_nullable_to_non_nullable
as NextStepAction,knowledgePointId: freezed == knowledgePointId ? _self.knowledgePointId : knowledgePointId // ignore: cast_nullable_to_non_nullable
as String?,skillId: freezed == skillId ? _self.skillId : skillId // ignore: cast_nullable_to_non_nullable
as String?,problem: freezed == problem ? _self.problem : problem // ignore: cast_nullable_to_non_nullable
as Problem?,
  ));
}

/// Create a copy of TutorBlock
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$ProblemCopyWith<$Res>? get problem {
    if (_self.problem == null) {
    return null;
  }

  return $ProblemCopyWith<$Res>(_self.problem!, (value) {
    return _then(_self.copyWith(problem: value));
  });
}
}

/// @nodoc
@JsonSerializable()

class BeatBlock implements TutorBlock {
  const BeatBlock({required this.id, required this.say,  List<BoardAct> acts = const <BoardAct>[],  String? $type}): _acts = acts,$type = $type ?? 'beat';
  factory BeatBlock.fromJson(Map<String, dynamic> json) => _$BeatBlockFromJson(json);

@override final  String id;
 final  String say;
 final  List<BoardAct> _acts;
@JsonKey() List<BoardAct> get acts {
  if (_acts is EqualUnmodifiableListView) return _acts;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_acts);
}


@JsonKey(name: 'type')
final String $type;


/// Create a copy of TutorBlock
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$BeatBlockCopyWith<BeatBlock> get copyWith => _$BeatBlockCopyWithImpl<BeatBlock>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$BeatBlockToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is BeatBlock&&(identical(other.id, id) || other.id == id)&&(identical(other.say, say) || other.say == say)&&const DeepCollectionEquality().equals(other.acts, _acts));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,id,say,const DeepCollectionEquality().hash(_acts));
}

@override
String toString() {
    return 'TutorBlock.beat(id: $id, say: $say, acts: $acts)';
}


}

/// @nodoc
abstract mixin class $BeatBlockCopyWith<$Res> implements $TutorBlockCopyWith<$Res> {
  factory $BeatBlockCopyWith(BeatBlock value, $Res Function(BeatBlock) _then) = _$BeatBlockCopyWithImpl;
@override @useResult
$Res call({
 String id, String say, List<BoardAct> acts
});




}
/// @nodoc
class _$BeatBlockCopyWithImpl<$Res>
    implements $BeatBlockCopyWith<$Res> {
  _$BeatBlockCopyWithImpl(this._self, this._then);

  final BeatBlock _self;
  final $Res Function(BeatBlock) _then;

/// Create a copy of TutorBlock
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? id = null,Object? say = null,Object? acts = null,}) {
  return _then(BeatBlock(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,say: null == say ? _self.say : say // ignore: cast_nullable_to_non_nullable
as String,acts: null == acts ? _self._acts : acts // ignore: cast_nullable_to_non_nullable
as List<BoardAct>,
  ));
}


}

/// @nodoc
@JsonSerializable()

class UnsupportedBlock implements TutorBlock {
  const UnsupportedBlock({this.id = '',  String? $type}): $type = $type ?? 'unsupported';
  factory UnsupportedBlock.fromJson(Map<String, dynamic> json) => _$UnsupportedBlockFromJson(json);

@override@JsonKey() final  String id;

@JsonKey(name: 'type')
final String $type;


/// Create a copy of TutorBlock
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$UnsupportedBlockCopyWith<UnsupportedBlock> get copyWith => _$UnsupportedBlockCopyWithImpl<UnsupportedBlock>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$UnsupportedBlockToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is UnsupportedBlock&&(identical(other.id, id) || other.id == id));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,id);
}

@override
String toString() {
    return 'TutorBlock.unsupported(id: $id)';
}


}

/// @nodoc
abstract mixin class $UnsupportedBlockCopyWith<$Res> implements $TutorBlockCopyWith<$Res> {
  factory $UnsupportedBlockCopyWith(UnsupportedBlock value, $Res Function(UnsupportedBlock) _then) = _$UnsupportedBlockCopyWithImpl;
@override @useResult
$Res call({
 String id
});




}
/// @nodoc
class _$UnsupportedBlockCopyWithImpl<$Res>
    implements $UnsupportedBlockCopyWith<$Res> {
  _$UnsupportedBlockCopyWithImpl(this._self, this._then);

  final UnsupportedBlock _self;
  final $Res Function(UnsupportedBlock) _then;

/// Create a copy of TutorBlock
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? id = null,}) {
  return _then(UnsupportedBlock(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}


/// @nodoc
mixin _$BoardAct {

@JsonKey(name: 'do', unknownEnumValue: BoardActKind.unknown) BoardActKind get act; int get at;/// card：卡片编号。
 String? get card;/// card：given / method / step / result；write：text / formula。
 String? get kind; String? get title;/// write：新行的编号；highlight / underline / circle：要标的行。
 String? get line; String? get content;/// mark：题目里的一段原文（网关保证在题干或 [option] 选项里只出现一次，原样写法，含 `$…$`）。
 String? get quote;/// mark：原文在哪个选项里（选项的 key）；没有就是题干。
 String? get option;
/// Create a copy of BoardAct
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$BoardActCopyWith<BoardAct> get copyWith => _$BoardActCopyWithImpl<BoardAct>(this as BoardAct, _$identity);

  /// Serializes this BoardAct to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as BoardAct;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is BoardAct&&(identical(other.act, _this.act) || other.act == _this.act)&&(identical(other.at, _this.at) || other.at == _this.at)&&(identical(other.card, _this.card) || other.card == _this.card)&&(identical(other.kind, _this.kind) || other.kind == _this.kind)&&(identical(other.title, _this.title) || other.title == _this.title)&&(identical(other.line, _this.line) || other.line == _this.line)&&(identical(other.content, _this.content) || other.content == _this.content)&&(identical(other.quote, _this.quote) || other.quote == _this.quote)&&(identical(other.option, _this.option) || other.option == _this.option));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as BoardAct;
  return Object.hash(runtimeType,_this.act,_this.at,_this.card,_this.kind,_this.title,_this.line,_this.content,_this.quote,_this.option);
}

@override
String toString() {
  final _this = this as BoardAct;
  return 'BoardAct(act: ${_this.act}, at: ${_this.at}, card: ${_this.card}, kind: ${_this.kind}, title: ${_this.title}, line: ${_this.line}, content: ${_this.content}, quote: ${_this.quote}, option: ${_this.option})';
}


}

/// @nodoc
abstract mixin class $BoardActCopyWith<$Res>  {
  factory $BoardActCopyWith(BoardAct value, $Res Function(BoardAct) _then) = _$BoardActCopyWithImpl;
@useResult
$Res call({
@JsonKey(name: 'do', unknownEnumValue: BoardActKind.unknown) BoardActKind act, int at, String? card, String? kind, String? title, String? line, String? content, String? quote, String? option
});




}
/// @nodoc
class _$BoardActCopyWithImpl<$Res>
    implements $BoardActCopyWith<$Res> {
  _$BoardActCopyWithImpl(this._self, this._then);

  final BoardAct _self;
  final $Res Function(BoardAct) _then;

/// Create a copy of BoardAct
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? act = null,Object? at = null,Object? card = freezed,Object? kind = freezed,Object? title = freezed,Object? line = freezed,Object? content = freezed,Object? quote = freezed,Object? option = freezed,}) {
  return _then(BoardAct(
act: null == act ? _self.act : act // ignore: cast_nullable_to_non_nullable
as BoardActKind,at: null == at ? _self.at : at // ignore: cast_nullable_to_non_nullable
as int,card: freezed == card ? _self.card : card // ignore: cast_nullable_to_non_nullable
as String?,kind: freezed == kind ? _self.kind : kind // ignore: cast_nullable_to_non_nullable
as String?,title: freezed == title ? _self.title : title // ignore: cast_nullable_to_non_nullable
as String?,line: freezed == line ? _self.line : line // ignore: cast_nullable_to_non_nullable
as String?,content: freezed == content ? _self.content : content // ignore: cast_nullable_to_non_nullable
as String?,quote: freezed == quote ? _self.quote : quote // ignore: cast_nullable_to_non_nullable
as String?,option: freezed == option ? _self.option : option // ignore: cast_nullable_to_non_nullable
as String?,
  ));
}

}


/// Adds pattern-matching-related methods to [BoardAct].
extension BoardActPatterns on BoardAct {
/// A variant of `map` that fallback to returning `orElse`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _BoardAct value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _BoardAct() when $default != null:
return $default(_that);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// Callbacks receives the raw object, upcasted.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case final Subclass2 value:
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _BoardAct value)  $default,){
final _that = this;
switch (_that) {
case _BoardAct():
return $default(_that);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `map` that fallback to returning `null`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _BoardAct value)?  $default,){
final _that = this;
switch (_that) {
case _BoardAct() when $default != null:
return $default(_that);case _:
  return null;

}
}
/// A variant of `when` that fallback to an `orElse` callback.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function(@JsonKey(name: 'do', unknownEnumValue: BoardActKind.unknown)  BoardActKind act,  int at,  String? card,  String? kind,  String? title,  String? line,  String? content,  String? quote,  String? option)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _BoardAct() when $default != null:
return $default(_that.act,_that.at,_that.card,_that.kind,_that.title,_that.line,_that.content,_that.quote,_that.option);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// As opposed to `map`, this offers destructuring.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case Subclass2(:final field2):
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function(@JsonKey(name: 'do', unknownEnumValue: BoardActKind.unknown)  BoardActKind act,  int at,  String? card,  String? kind,  String? title,  String? line,  String? content,  String? quote,  String? option)  $default,) {final _that = this;
switch (_that) {
case _BoardAct():
return $default(_that.act,_that.at,_that.card,_that.kind,_that.title,_that.line,_that.content,_that.quote,_that.option);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `when` that fallback to returning `null`
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function(@JsonKey(name: 'do', unknownEnumValue: BoardActKind.unknown)  BoardActKind act,  int at,  String? card,  String? kind,  String? title,  String? line,  String? content,  String? quote,  String? option)?  $default,) {final _that = this;
switch (_that) {
case _BoardAct() when $default != null:
return $default(_that.act,_that.at,_that.card,_that.kind,_that.title,_that.line,_that.content,_that.quote,_that.option);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _BoardAct implements BoardAct {
  const _BoardAct({@JsonKey(name: 'do', unknownEnumValue: BoardActKind.unknown) this.act = BoardActKind.unknown, this.at = 0, this.card, this.kind, this.title, this.line, this.content, this.quote, this.option});
  factory _BoardAct.fromJson(Map<String, dynamic> json) => _$BoardActFromJson(json);

@override@JsonKey(name: 'do', unknownEnumValue: BoardActKind.unknown) final  BoardActKind act;
@override@JsonKey() final  int at;
/// card：卡片编号。
@override final  String? card;
/// card：given / method / step / result；write：text / formula。
@override final  String? kind;
@override final  String? title;
/// write：新行的编号；highlight / underline / circle：要标的行。
@override final  String? line;
@override final  String? content;
/// mark：题目里的一段原文（网关保证在题干或 [option] 选项里只出现一次，原样写法，含 `$…$`）。
@override final  String? quote;
/// mark：原文在哪个选项里（选项的 key）；没有就是题干。
@override final  String? option;

/// Create a copy of BoardAct
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$BoardActCopyWith<_BoardAct> get copyWith => __$BoardActCopyWithImpl<_BoardAct>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$BoardActToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _BoardAct&&(identical(other.act, act) || other.act == act)&&(identical(other.at, at) || other.at == at)&&(identical(other.card, card) || other.card == card)&&(identical(other.kind, kind) || other.kind == kind)&&(identical(other.title, title) || other.title == title)&&(identical(other.line, line) || other.line == line)&&(identical(other.content, content) || other.content == content)&&(identical(other.quote, quote) || other.quote == quote)&&(identical(other.option, option) || other.option == option));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,act,at,card,kind,title,line,content,quote,option);
}

@override
String toString() {
    return 'BoardAct(act: $act, at: $at, card: $card, kind: $kind, title: $title, line: $line, content: $content, quote: $quote, option: $option)';
}


}

/// @nodoc
abstract mixin class _$BoardActCopyWith<$Res> implements $BoardActCopyWith<$Res> {
  factory _$BoardActCopyWith(_BoardAct value, $Res Function(_BoardAct) _then) = __$BoardActCopyWithImpl;
@override @useResult
$Res call({
@JsonKey(name: 'do', unknownEnumValue: BoardActKind.unknown) BoardActKind act, int at, String? card, String? kind, String? title, String? line, String? content, String? quote, String? option
});




}
/// @nodoc
class __$BoardActCopyWithImpl<$Res>
    implements _$BoardActCopyWith<$Res> {
  __$BoardActCopyWithImpl(this._self, this._then);

  final _BoardAct _self;
  final $Res Function(_BoardAct) _then;

/// Create a copy of BoardAct
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? act = null,Object? at = null,Object? card = freezed,Object? kind = freezed,Object? title = freezed,Object? line = freezed,Object? content = freezed,Object? quote = freezed,Object? option = freezed,}) {
  return _then(_BoardAct(
act: null == act ? _self.act : act // ignore: cast_nullable_to_non_nullable
as BoardActKind,at: null == at ? _self.at : at // ignore: cast_nullable_to_non_nullable
as int,card: freezed == card ? _self.card : card // ignore: cast_nullable_to_non_nullable
as String?,kind: freezed == kind ? _self.kind : kind // ignore: cast_nullable_to_non_nullable
as String?,title: freezed == title ? _self.title : title // ignore: cast_nullable_to_non_nullable
as String?,line: freezed == line ? _self.line : line // ignore: cast_nullable_to_non_nullable
as String?,content: freezed == content ? _self.content : content // ignore: cast_nullable_to_non_nullable
as String?,quote: freezed == quote ? _self.quote : quote // ignore: cast_nullable_to_non_nullable
as String?,option: freezed == option ? _self.option : option // ignore: cast_nullable_to_non_nullable
as String?,
  ));
}


}


/// @nodoc
mixin _$PlotSeries {

/// 以 x 为自变量的表达式，例如 `x^2 - 4*x + 3`。
 String get expression; String? get label;
/// Create a copy of PlotSeries
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$PlotSeriesCopyWith<PlotSeries> get copyWith => _$PlotSeriesCopyWithImpl<PlotSeries>(this as PlotSeries, _$identity);

  /// Serializes this PlotSeries to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as PlotSeries;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is PlotSeries&&(identical(other.expression, _this.expression) || other.expression == _this.expression)&&(identical(other.label, _this.label) || other.label == _this.label));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as PlotSeries;
  return Object.hash(runtimeType,_this.expression,_this.label);
}

@override
String toString() {
  final _this = this as PlotSeries;
  return 'PlotSeries(expression: ${_this.expression}, label: ${_this.label})';
}


}

/// @nodoc
abstract mixin class $PlotSeriesCopyWith<$Res>  {
  factory $PlotSeriesCopyWith(PlotSeries value, $Res Function(PlotSeries) _then) = _$PlotSeriesCopyWithImpl;
@useResult
$Res call({
 String expression, String? label
});




}
/// @nodoc
class _$PlotSeriesCopyWithImpl<$Res>
    implements $PlotSeriesCopyWith<$Res> {
  _$PlotSeriesCopyWithImpl(this._self, this._then);

  final PlotSeries _self;
  final $Res Function(PlotSeries) _then;

/// Create a copy of PlotSeries
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? expression = null,Object? label = freezed,}) {
  return _then(PlotSeries(
expression: null == expression ? _self.expression : expression // ignore: cast_nullable_to_non_nullable
as String,label: freezed == label ? _self.label : label // ignore: cast_nullable_to_non_nullable
as String?,
  ));
}

}


/// Adds pattern-matching-related methods to [PlotSeries].
extension PlotSeriesPatterns on PlotSeries {
/// A variant of `map` that fallback to returning `orElse`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _PlotSeries value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _PlotSeries() when $default != null:
return $default(_that);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// Callbacks receives the raw object, upcasted.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case final Subclass2 value:
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _PlotSeries value)  $default,){
final _that = this;
switch (_that) {
case _PlotSeries():
return $default(_that);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `map` that fallback to returning `null`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _PlotSeries value)?  $default,){
final _that = this;
switch (_that) {
case _PlotSeries() when $default != null:
return $default(_that);case _:
  return null;

}
}
/// A variant of `when` that fallback to an `orElse` callback.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String expression,  String? label)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _PlotSeries() when $default != null:
return $default(_that.expression,_that.label);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// As opposed to `map`, this offers destructuring.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case Subclass2(:final field2):
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String expression,  String? label)  $default,) {final _that = this;
switch (_that) {
case _PlotSeries():
return $default(_that.expression,_that.label);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `when` that fallback to returning `null`
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String expression,  String? label)?  $default,) {final _that = this;
switch (_that) {
case _PlotSeries() when $default != null:
return $default(_that.expression,_that.label);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _PlotSeries implements PlotSeries {
  const _PlotSeries({required this.expression, this.label});
  factory _PlotSeries.fromJson(Map<String, dynamic> json) => _$PlotSeriesFromJson(json);

/// 以 x 为自变量的表达式，例如 `x^2 - 4*x + 3`。
@override final  String expression;
@override final  String? label;

/// Create a copy of PlotSeries
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$PlotSeriesCopyWith<_PlotSeries> get copyWith => __$PlotSeriesCopyWithImpl<_PlotSeries>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$PlotSeriesToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _PlotSeries&&(identical(other.expression, expression) || other.expression == expression)&&(identical(other.label, label) || other.label == label));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,expression,label);
}

@override
String toString() {
    return 'PlotSeries(expression: $expression, label: $label)';
}


}

/// @nodoc
abstract mixin class _$PlotSeriesCopyWith<$Res> implements $PlotSeriesCopyWith<$Res> {
  factory _$PlotSeriesCopyWith(_PlotSeries value, $Res Function(_PlotSeries) _then) = __$PlotSeriesCopyWithImpl;
@override @useResult
$Res call({
 String expression, String? label
});




}
/// @nodoc
class __$PlotSeriesCopyWithImpl<$Res>
    implements _$PlotSeriesCopyWith<$Res> {
  __$PlotSeriesCopyWithImpl(this._self, this._then);

  final _PlotSeries _self;
  final $Res Function(_PlotSeries) _then;

/// Create a copy of PlotSeries
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? expression = null,Object? label = freezed,}) {
  return _then(_PlotSeries(
expression: null == expression ? _self.expression : expression // ignore: cast_nullable_to_non_nullable
as String,label: freezed == label ? _self.label : label // ignore: cast_nullable_to_non_nullable
as String?,
  ));
}


}


/// @nodoc
mixin _$PlotPoint {

 double get x; double get y; String? get label;
/// Create a copy of PlotPoint
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$PlotPointCopyWith<PlotPoint> get copyWith => _$PlotPointCopyWithImpl<PlotPoint>(this as PlotPoint, _$identity);

  /// Serializes this PlotPoint to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as PlotPoint;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is PlotPoint&&(identical(other.x, _this.x) || other.x == _this.x)&&(identical(other.y, _this.y) || other.y == _this.y)&&(identical(other.label, _this.label) || other.label == _this.label));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as PlotPoint;
  return Object.hash(runtimeType,_this.x,_this.y,_this.label);
}

@override
String toString() {
  final _this = this as PlotPoint;
  return 'PlotPoint(x: ${_this.x}, y: ${_this.y}, label: ${_this.label})';
}


}

/// @nodoc
abstract mixin class $PlotPointCopyWith<$Res>  {
  factory $PlotPointCopyWith(PlotPoint value, $Res Function(PlotPoint) _then) = _$PlotPointCopyWithImpl;
@useResult
$Res call({
 double x, double y, String? label
});




}
/// @nodoc
class _$PlotPointCopyWithImpl<$Res>
    implements $PlotPointCopyWith<$Res> {
  _$PlotPointCopyWithImpl(this._self, this._then);

  final PlotPoint _self;
  final $Res Function(PlotPoint) _then;

/// Create a copy of PlotPoint
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? x = null,Object? y = null,Object? label = freezed,}) {
  return _then(PlotPoint(
x: null == x ? _self.x : x // ignore: cast_nullable_to_non_nullable
as double,y: null == y ? _self.y : y // ignore: cast_nullable_to_non_nullable
as double,label: freezed == label ? _self.label : label // ignore: cast_nullable_to_non_nullable
as String?,
  ));
}

}


/// Adds pattern-matching-related methods to [PlotPoint].
extension PlotPointPatterns on PlotPoint {
/// A variant of `map` that fallback to returning `orElse`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _PlotPoint value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _PlotPoint() when $default != null:
return $default(_that);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// Callbacks receives the raw object, upcasted.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case final Subclass2 value:
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _PlotPoint value)  $default,){
final _that = this;
switch (_that) {
case _PlotPoint():
return $default(_that);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `map` that fallback to returning `null`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _PlotPoint value)?  $default,){
final _that = this;
switch (_that) {
case _PlotPoint() when $default != null:
return $default(_that);case _:
  return null;

}
}
/// A variant of `when` that fallback to an `orElse` callback.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( double x,  double y,  String? label)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _PlotPoint() when $default != null:
return $default(_that.x,_that.y,_that.label);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// As opposed to `map`, this offers destructuring.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case Subclass2(:final field2):
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( double x,  double y,  String? label)  $default,) {final _that = this;
switch (_that) {
case _PlotPoint():
return $default(_that.x,_that.y,_that.label);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `when` that fallback to returning `null`
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( double x,  double y,  String? label)?  $default,) {final _that = this;
switch (_that) {
case _PlotPoint() when $default != null:
return $default(_that.x,_that.y,_that.label);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _PlotPoint implements PlotPoint {
  const _PlotPoint({required this.x, required this.y, this.label});
  factory _PlotPoint.fromJson(Map<String, dynamic> json) => _$PlotPointFromJson(json);

@override final  double x;
@override final  double y;
@override final  String? label;

/// Create a copy of PlotPoint
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$PlotPointCopyWith<_PlotPoint> get copyWith => __$PlotPointCopyWithImpl<_PlotPoint>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$PlotPointToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _PlotPoint&&(identical(other.x, x) || other.x == x)&&(identical(other.y, y) || other.y == y)&&(identical(other.label, label) || other.label == label));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,x,y,label);
}

@override
String toString() {
    return 'PlotPoint(x: $x, y: $y, label: $label)';
}


}

/// @nodoc
abstract mixin class _$PlotPointCopyWith<$Res> implements $PlotPointCopyWith<$Res> {
  factory _$PlotPointCopyWith(_PlotPoint value, $Res Function(_PlotPoint) _then) = __$PlotPointCopyWithImpl;
@override @useResult
$Res call({
 double x, double y, String? label
});




}
/// @nodoc
class __$PlotPointCopyWithImpl<$Res>
    implements _$PlotPointCopyWith<$Res> {
  __$PlotPointCopyWithImpl(this._self, this._then);

  final _PlotPoint _self;
  final $Res Function(_PlotPoint) _then;

/// Create a copy of PlotPoint
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? x = null,Object? y = null,Object? label = freezed,}) {
  return _then(_PlotPoint(
x: null == x ? _self.x : x // ignore: cast_nullable_to_non_nullable
as double,y: null == y ? _self.y : y // ignore: cast_nullable_to_non_nullable
as double,label: freezed == label ? _self.label : label // ignore: cast_nullable_to_non_nullable
as String?,
  ));
}


}

// dart format on
