// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'problem.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;

/// @nodoc
mixin _$Problem {

 String get id; Subject get subject; Grade? get grade; ProblemType get type;/// 题干：文字 + 行内公式 `$...$`，格式见 rich_text_parser.dart。
 String get stem; List<ProblemOption> get options; List<ProblemFigure> get figures; List<String> get knowledgePointIds;/// 本地保存的题目图片（矫正后），用于错题本和复习时对照原题。
 String? get imagePath;/// 是否命中题库。命中时网关以题库标准答案为准来讲解。
 bool get bankHit;/// 练习题池里 AI 出的题是 [ProblemOrigin.ai]（题卡上显示「AI 生成」）；题库题、识别的题是 bank。
@JsonKey(unknownEnumValue: ProblemOrigin.bank) ProblemOrigin get origin;/// AI 题是 "verified"（网关独立核验过）；题库题没有。客户端暂不显示。
 String? get answerStatus;
/// Create a copy of Problem
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$ProblemCopyWith<Problem> get copyWith => _$ProblemCopyWithImpl<Problem>(this as Problem, _$identity);

  /// Serializes this Problem to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as Problem;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is Problem&&(identical(other.id, _this.id) || other.id == _this.id)&&(identical(other.subject, _this.subject) || other.subject == _this.subject)&&(identical(other.grade, _this.grade) || other.grade == _this.grade)&&(identical(other.type, _this.type) || other.type == _this.type)&&(identical(other.stem, _this.stem) || other.stem == _this.stem)&&const DeepCollectionEquality().equals(other.options, _this.options)&&const DeepCollectionEquality().equals(other.figures, _this.figures)&&const DeepCollectionEquality().equals(other.knowledgePointIds, _this.knowledgePointIds)&&(identical(other.imagePath, _this.imagePath) || other.imagePath == _this.imagePath)&&(identical(other.bankHit, _this.bankHit) || other.bankHit == _this.bankHit)&&(identical(other.origin, _this.origin) || other.origin == _this.origin)&&(identical(other.answerStatus, _this.answerStatus) || other.answerStatus == _this.answerStatus));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as Problem;
  return Object.hash(runtimeType,_this.id,_this.subject,_this.grade,_this.type,_this.stem,const DeepCollectionEquality().hash(_this.options),const DeepCollectionEquality().hash(_this.figures),const DeepCollectionEquality().hash(_this.knowledgePointIds),_this.imagePath,_this.bankHit,_this.origin,_this.answerStatus);
}

@override
String toString() {
  final _this = this as Problem;
  return 'Problem(id: ${_this.id}, subject: ${_this.subject}, grade: ${_this.grade}, type: ${_this.type}, stem: ${_this.stem}, options: ${_this.options}, figures: ${_this.figures}, knowledgePointIds: ${_this.knowledgePointIds}, imagePath: ${_this.imagePath}, bankHit: ${_this.bankHit}, origin: ${_this.origin}, answerStatus: ${_this.answerStatus})';
}


}

/// @nodoc
abstract mixin class $ProblemCopyWith<$Res>  {
  factory $ProblemCopyWith(Problem value, $Res Function(Problem) _then) = _$ProblemCopyWithImpl;
@useResult
$Res call({
 String id, Subject subject, Grade? grade, ProblemType type, String stem, List<ProblemOption> options, List<ProblemFigure> figures, List<String> knowledgePointIds, String? imagePath, bool bankHit,@JsonKey(unknownEnumValue: ProblemOrigin.bank) ProblemOrigin origin, String? answerStatus
});




}
/// @nodoc
class _$ProblemCopyWithImpl<$Res>
    implements $ProblemCopyWith<$Res> {
  _$ProblemCopyWithImpl(this._self, this._then);

  final Problem _self;
  final $Res Function(Problem) _then;

/// Create a copy of Problem
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? id = null,Object? subject = null,Object? grade = freezed,Object? type = null,Object? stem = null,Object? options = null,Object? figures = null,Object? knowledgePointIds = null,Object? imagePath = freezed,Object? bankHit = null,Object? origin = null,Object? answerStatus = freezed,}) {
  return _then(Problem(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,subject: null == subject ? _self.subject : subject // ignore: cast_nullable_to_non_nullable
as Subject,grade: freezed == grade ? _self.grade : grade // ignore: cast_nullable_to_non_nullable
as Grade?,type: null == type ? _self.type : type // ignore: cast_nullable_to_non_nullable
as ProblemType,stem: null == stem ? _self.stem : stem // ignore: cast_nullable_to_non_nullable
as String,options: null == options ? _self.options : options // ignore: cast_nullable_to_non_nullable
as List<ProblemOption>,figures: null == figures ? _self.figures : figures // ignore: cast_nullable_to_non_nullable
as List<ProblemFigure>,knowledgePointIds: null == knowledgePointIds ? _self.knowledgePointIds : knowledgePointIds // ignore: cast_nullable_to_non_nullable
as List<String>,imagePath: freezed == imagePath ? _self.imagePath : imagePath // ignore: cast_nullable_to_non_nullable
as String?,bankHit: null == bankHit ? _self.bankHit : bankHit // ignore: cast_nullable_to_non_nullable
as bool,origin: null == origin ? _self.origin : origin // ignore: cast_nullable_to_non_nullable
as ProblemOrigin,answerStatus: freezed == answerStatus ? _self.answerStatus : answerStatus // ignore: cast_nullable_to_non_nullable
as String?,
  ));
}

}


/// Adds pattern-matching-related methods to [Problem].
extension ProblemPatterns on Problem {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _Problem value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _Problem() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _Problem value)  $default,){
final _that = this;
switch (_that) {
case _Problem():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _Problem value)?  $default,){
final _that = this;
switch (_that) {
case _Problem() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String id,  Subject subject,  Grade? grade,  ProblemType type,  String stem,  List<ProblemOption> options,  List<ProblemFigure> figures,  List<String> knowledgePointIds,  String? imagePath,  bool bankHit, @JsonKey(unknownEnumValue: ProblemOrigin.bank)  ProblemOrigin origin,  String? answerStatus)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _Problem() when $default != null:
return $default(_that.id,_that.subject,_that.grade,_that.type,_that.stem,_that.options,_that.figures,_that.knowledgePointIds,_that.imagePath,_that.bankHit,_that.origin,_that.answerStatus);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String id,  Subject subject,  Grade? grade,  ProblemType type,  String stem,  List<ProblemOption> options,  List<ProblemFigure> figures,  List<String> knowledgePointIds,  String? imagePath,  bool bankHit, @JsonKey(unknownEnumValue: ProblemOrigin.bank)  ProblemOrigin origin,  String? answerStatus)  $default,) {final _that = this;
switch (_that) {
case _Problem():
return $default(_that.id,_that.subject,_that.grade,_that.type,_that.stem,_that.options,_that.figures,_that.knowledgePointIds,_that.imagePath,_that.bankHit,_that.origin,_that.answerStatus);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String id,  Subject subject,  Grade? grade,  ProblemType type,  String stem,  List<ProblemOption> options,  List<ProblemFigure> figures,  List<String> knowledgePointIds,  String? imagePath,  bool bankHit, @JsonKey(unknownEnumValue: ProblemOrigin.bank)  ProblemOrigin origin,  String? answerStatus)?  $default,) {final _that = this;
switch (_that) {
case _Problem() when $default != null:
return $default(_that.id,_that.subject,_that.grade,_that.type,_that.stem,_that.options,_that.figures,_that.knowledgePointIds,_that.imagePath,_that.bankHit,_that.origin,_that.answerStatus);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _Problem implements Problem {
  const _Problem({required this.id, this.subject = Subject.math, this.grade, this.type = ProblemType.solve, required this.stem,  List<ProblemOption> options = const <ProblemOption>[],  List<ProblemFigure> figures = const <ProblemFigure>[],  List<String> knowledgePointIds = const <String>[], this.imagePath, this.bankHit = false, @JsonKey(unknownEnumValue: ProblemOrigin.bank) this.origin = ProblemOrigin.bank, this.answerStatus}): _options = options,_figures = figures,_knowledgePointIds = knowledgePointIds;
  factory _Problem.fromJson(Map<String, dynamic> json) => _$ProblemFromJson(json);

@override final  String id;
@override@JsonKey() final  Subject subject;
@override final  Grade? grade;
@override@JsonKey() final  ProblemType type;
/// 题干：文字 + 行内公式 `$...$`，格式见 rich_text_parser.dart。
@override final  String stem;
 final  List<ProblemOption> _options;
@override@JsonKey() List<ProblemOption> get options {
  if (_options is EqualUnmodifiableListView) return _options;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_options);
}

 final  List<ProblemFigure> _figures;
@override@JsonKey() List<ProblemFigure> get figures {
  if (_figures is EqualUnmodifiableListView) return _figures;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_figures);
}

 final  List<String> _knowledgePointIds;
@override@JsonKey() List<String> get knowledgePointIds {
  if (_knowledgePointIds is EqualUnmodifiableListView) return _knowledgePointIds;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_knowledgePointIds);
}

/// 本地保存的题目图片（矫正后），用于错题本和复习时对照原题。
@override final  String? imagePath;
/// 是否命中题库。命中时网关以题库标准答案为准来讲解。
@override@JsonKey() final  bool bankHit;
/// 练习题池里 AI 出的题是 [ProblemOrigin.ai]（题卡上显示「AI 生成」）；题库题、识别的题是 bank。
@override@JsonKey(unknownEnumValue: ProblemOrigin.bank) final  ProblemOrigin origin;
/// AI 题是 "verified"（网关独立核验过）；题库题没有。客户端暂不显示。
@override final  String? answerStatus;

/// Create a copy of Problem
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$ProblemCopyWith<_Problem> get copyWith => __$ProblemCopyWithImpl<_Problem>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$ProblemToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _Problem&&(identical(other.id, id) || other.id == id)&&(identical(other.subject, subject) || other.subject == subject)&&(identical(other.grade, grade) || other.grade == grade)&&(identical(other.type, type) || other.type == type)&&(identical(other.stem, stem) || other.stem == stem)&&const DeepCollectionEquality().equals(other.options, _options)&&const DeepCollectionEquality().equals(other.figures, _figures)&&const DeepCollectionEquality().equals(other.knowledgePointIds, _knowledgePointIds)&&(identical(other.imagePath, imagePath) || other.imagePath == imagePath)&&(identical(other.bankHit, bankHit) || other.bankHit == bankHit)&&(identical(other.origin, origin) || other.origin == origin)&&(identical(other.answerStatus, answerStatus) || other.answerStatus == answerStatus));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,id,subject,grade,type,stem,const DeepCollectionEquality().hash(_options),const DeepCollectionEquality().hash(_figures),const DeepCollectionEquality().hash(_knowledgePointIds),imagePath,bankHit,origin,answerStatus);
}

@override
String toString() {
    return 'Problem(id: $id, subject: $subject, grade: $grade, type: $type, stem: $stem, options: $options, figures: $figures, knowledgePointIds: $knowledgePointIds, imagePath: $imagePath, bankHit: $bankHit, origin: $origin, answerStatus: $answerStatus)';
}


}

/// @nodoc
abstract mixin class _$ProblemCopyWith<$Res> implements $ProblemCopyWith<$Res> {
  factory _$ProblemCopyWith(_Problem value, $Res Function(_Problem) _then) = __$ProblemCopyWithImpl;
@override @useResult
$Res call({
 String id, Subject subject, Grade? grade, ProblemType type, String stem, List<ProblemOption> options, List<ProblemFigure> figures, List<String> knowledgePointIds, String? imagePath, bool bankHit,@JsonKey(unknownEnumValue: ProblemOrigin.bank) ProblemOrigin origin, String? answerStatus
});




}
/// @nodoc
class __$ProblemCopyWithImpl<$Res>
    implements _$ProblemCopyWith<$Res> {
  __$ProblemCopyWithImpl(this._self, this._then);

  final _Problem _self;
  final $Res Function(_Problem) _then;

/// Create a copy of Problem
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? id = null,Object? subject = null,Object? grade = freezed,Object? type = null,Object? stem = null,Object? options = null,Object? figures = null,Object? knowledgePointIds = null,Object? imagePath = freezed,Object? bankHit = null,Object? origin = null,Object? answerStatus = freezed,}) {
  return _then(_Problem(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,subject: null == subject ? _self.subject : subject // ignore: cast_nullable_to_non_nullable
as Subject,grade: freezed == grade ? _self.grade : grade // ignore: cast_nullable_to_non_nullable
as Grade?,type: null == type ? _self.type : type // ignore: cast_nullable_to_non_nullable
as ProblemType,stem: null == stem ? _self.stem : stem // ignore: cast_nullable_to_non_nullable
as String,options: null == options ? _self._options : options // ignore: cast_nullable_to_non_nullable
as List<ProblemOption>,figures: null == figures ? _self._figures : figures // ignore: cast_nullable_to_non_nullable
as List<ProblemFigure>,knowledgePointIds: null == knowledgePointIds ? _self._knowledgePointIds : knowledgePointIds // ignore: cast_nullable_to_non_nullable
as List<String>,imagePath: freezed == imagePath ? _self.imagePath : imagePath // ignore: cast_nullable_to_non_nullable
as String?,bankHit: null == bankHit ? _self.bankHit : bankHit // ignore: cast_nullable_to_non_nullable
as bool,origin: null == origin ? _self.origin : origin // ignore: cast_nullable_to_non_nullable
as ProblemOrigin,answerStatus: freezed == answerStatus ? _self.answerStatus : answerStatus // ignore: cast_nullable_to_non_nullable
as String?,
  ));
}


}


/// @nodoc
mixin _$ProblemOption {

 String get key; String get text;
/// Create a copy of ProblemOption
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$ProblemOptionCopyWith<ProblemOption> get copyWith => _$ProblemOptionCopyWithImpl<ProblemOption>(this as ProblemOption, _$identity);

  /// Serializes this ProblemOption to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as ProblemOption;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is ProblemOption&&(identical(other.key, _this.key) || other.key == _this.key)&&(identical(other.text, _this.text) || other.text == _this.text));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as ProblemOption;
  return Object.hash(runtimeType,_this.key,_this.text);
}

@override
String toString() {
  final _this = this as ProblemOption;
  return 'ProblemOption(key: ${_this.key}, text: ${_this.text})';
}


}

/// @nodoc
abstract mixin class $ProblemOptionCopyWith<$Res>  {
  factory $ProblemOptionCopyWith(ProblemOption value, $Res Function(ProblemOption) _then) = _$ProblemOptionCopyWithImpl;
@useResult
$Res call({
 String key, String text
});




}
/// @nodoc
class _$ProblemOptionCopyWithImpl<$Res>
    implements $ProblemOptionCopyWith<$Res> {
  _$ProblemOptionCopyWithImpl(this._self, this._then);

  final ProblemOption _self;
  final $Res Function(ProblemOption) _then;

/// Create a copy of ProblemOption
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? key = null,Object? text = null,}) {
  return _then(ProblemOption(
key: null == key ? _self.key : key // ignore: cast_nullable_to_non_nullable
as String,text: null == text ? _self.text : text // ignore: cast_nullable_to_non_nullable
as String,
  ));
}

}


/// Adds pattern-matching-related methods to [ProblemOption].
extension ProblemOptionPatterns on ProblemOption {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _ProblemOption value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _ProblemOption() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _ProblemOption value)  $default,){
final _that = this;
switch (_that) {
case _ProblemOption():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _ProblemOption value)?  $default,){
final _that = this;
switch (_that) {
case _ProblemOption() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String key,  String text)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _ProblemOption() when $default != null:
return $default(_that.key,_that.text);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String key,  String text)  $default,) {final _that = this;
switch (_that) {
case _ProblemOption():
return $default(_that.key,_that.text);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String key,  String text)?  $default,) {final _that = this;
switch (_that) {
case _ProblemOption() when $default != null:
return $default(_that.key,_that.text);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _ProblemOption implements ProblemOption {
  const _ProblemOption({required this.key, required this.text});
  factory _ProblemOption.fromJson(Map<String, dynamic> json) => _$ProblemOptionFromJson(json);

@override final  String key;
@override final  String text;

/// Create a copy of ProblemOption
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$ProblemOptionCopyWith<_ProblemOption> get copyWith => __$ProblemOptionCopyWithImpl<_ProblemOption>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$ProblemOptionToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _ProblemOption&&(identical(other.key, key) || other.key == key)&&(identical(other.text, text) || other.text == text));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,key,text);
}

@override
String toString() {
    return 'ProblemOption(key: $key, text: $text)';
}


}

/// @nodoc
abstract mixin class _$ProblemOptionCopyWith<$Res> implements $ProblemOptionCopyWith<$Res> {
  factory _$ProblemOptionCopyWith(_ProblemOption value, $Res Function(_ProblemOption) _then) = __$ProblemOptionCopyWithImpl;
@override @useResult
$Res call({
 String key, String text
});




}
/// @nodoc
class __$ProblemOptionCopyWithImpl<$Res>
    implements _$ProblemOptionCopyWith<$Res> {
  __$ProblemOptionCopyWithImpl(this._self, this._then);

  final _ProblemOption _self;
  final $Res Function(_ProblemOption) _then;

/// Create a copy of ProblemOption
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? key = null,Object? text = null,}) {
  return _then(_ProblemOption(
key: null == key ? _self.key : key // ignore: cast_nullable_to_non_nullable
as String,text: null == text ? _self.text : text // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}


/// @nodoc
mixin _$ProblemFigure {

 String get id; String? get url; String? get localPath; String? get caption;
/// Create a copy of ProblemFigure
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$ProblemFigureCopyWith<ProblemFigure> get copyWith => _$ProblemFigureCopyWithImpl<ProblemFigure>(this as ProblemFigure, _$identity);

  /// Serializes this ProblemFigure to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as ProblemFigure;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is ProblemFigure&&(identical(other.id, _this.id) || other.id == _this.id)&&(identical(other.url, _this.url) || other.url == _this.url)&&(identical(other.localPath, _this.localPath) || other.localPath == _this.localPath)&&(identical(other.caption, _this.caption) || other.caption == _this.caption));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as ProblemFigure;
  return Object.hash(runtimeType,_this.id,_this.url,_this.localPath,_this.caption);
}

@override
String toString() {
  final _this = this as ProblemFigure;
  return 'ProblemFigure(id: ${_this.id}, url: ${_this.url}, localPath: ${_this.localPath}, caption: ${_this.caption})';
}


}

/// @nodoc
abstract mixin class $ProblemFigureCopyWith<$Res>  {
  factory $ProblemFigureCopyWith(ProblemFigure value, $Res Function(ProblemFigure) _then) = _$ProblemFigureCopyWithImpl;
@useResult
$Res call({
 String id, String? url, String? localPath, String? caption
});




}
/// @nodoc
class _$ProblemFigureCopyWithImpl<$Res>
    implements $ProblemFigureCopyWith<$Res> {
  _$ProblemFigureCopyWithImpl(this._self, this._then);

  final ProblemFigure _self;
  final $Res Function(ProblemFigure) _then;

/// Create a copy of ProblemFigure
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? id = null,Object? url = freezed,Object? localPath = freezed,Object? caption = freezed,}) {
  return _then(ProblemFigure(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,url: freezed == url ? _self.url : url // ignore: cast_nullable_to_non_nullable
as String?,localPath: freezed == localPath ? _self.localPath : localPath // ignore: cast_nullable_to_non_nullable
as String?,caption: freezed == caption ? _self.caption : caption // ignore: cast_nullable_to_non_nullable
as String?,
  ));
}

}


/// Adds pattern-matching-related methods to [ProblemFigure].
extension ProblemFigurePatterns on ProblemFigure {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _ProblemFigure value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _ProblemFigure() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _ProblemFigure value)  $default,){
final _that = this;
switch (_that) {
case _ProblemFigure():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _ProblemFigure value)?  $default,){
final _that = this;
switch (_that) {
case _ProblemFigure() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String id,  String? url,  String? localPath,  String? caption)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _ProblemFigure() when $default != null:
return $default(_that.id,_that.url,_that.localPath,_that.caption);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String id,  String? url,  String? localPath,  String? caption)  $default,) {final _that = this;
switch (_that) {
case _ProblemFigure():
return $default(_that.id,_that.url,_that.localPath,_that.caption);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String id,  String? url,  String? localPath,  String? caption)?  $default,) {final _that = this;
switch (_that) {
case _ProblemFigure() when $default != null:
return $default(_that.id,_that.url,_that.localPath,_that.caption);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _ProblemFigure implements ProblemFigure {
  const _ProblemFigure({required this.id, this.url, this.localPath, this.caption});
  factory _ProblemFigure.fromJson(Map<String, dynamic> json) => _$ProblemFigureFromJson(json);

@override final  String id;
@override final  String? url;
@override final  String? localPath;
@override final  String? caption;

/// Create a copy of ProblemFigure
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$ProblemFigureCopyWith<_ProblemFigure> get copyWith => __$ProblemFigureCopyWithImpl<_ProblemFigure>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$ProblemFigureToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _ProblemFigure&&(identical(other.id, id) || other.id == id)&&(identical(other.url, url) || other.url == url)&&(identical(other.localPath, localPath) || other.localPath == localPath)&&(identical(other.caption, caption) || other.caption == caption));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,id,url,localPath,caption);
}

@override
String toString() {
    return 'ProblemFigure(id: $id, url: $url, localPath: $localPath, caption: $caption)';
}


}

/// @nodoc
abstract mixin class _$ProblemFigureCopyWith<$Res> implements $ProblemFigureCopyWith<$Res> {
  factory _$ProblemFigureCopyWith(_ProblemFigure value, $Res Function(_ProblemFigure) _then) = __$ProblemFigureCopyWithImpl;
@override @useResult
$Res call({
 String id, String? url, String? localPath, String? caption
});




}
/// @nodoc
class __$ProblemFigureCopyWithImpl<$Res>
    implements _$ProblemFigureCopyWith<$Res> {
  __$ProblemFigureCopyWithImpl(this._self, this._then);

  final _ProblemFigure _self;
  final $Res Function(_ProblemFigure) _then;

/// Create a copy of ProblemFigure
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? id = null,Object? url = freezed,Object? localPath = freezed,Object? caption = freezed,}) {
  return _then(_ProblemFigure(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,url: freezed == url ? _self.url : url // ignore: cast_nullable_to_non_nullable
as String?,localPath: freezed == localPath ? _self.localPath : localPath // ignore: cast_nullable_to_non_nullable
as String?,caption: freezed == caption ? _self.caption : caption // ignore: cast_nullable_to_non_nullable
as String?,
  ));
}


}

// dart format on
