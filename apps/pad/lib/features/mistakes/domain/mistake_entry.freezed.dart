// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'mistake_entry.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;

/// @nodoc
mixin _$MistakeEntry {

 String get id; Problem get problem; MistakeSource get source; String? get sessionId; List<String> get knowledgePointIds; ErrorCause? get errorCause;/// 讲题时 AI 按答错推断的具体误解（一句话，展示时带"AI 生成"标识）：学生在答案核验过的地方答错、
/// 命中误解库的那条，是 AI 的判断，不是审定的确认。
/// 只作参考：错因以 [errorCause]（学生选的优先）为准，这句话不改它。
 String? get diagnosis;/// 这条误解落在哪个细分知识点上（[SessionOutcome.focusSkill]）：讲题后 7 天内、还没掌握时，
/// 「为你推荐」会多一组专门练它的题（docs/product/features/practice.md「针对上次的误解」）。
 String? get focusSkill;/// 讲完时 AI 写的那段收尾的话（[SessionOutcome.recap]，两三句，展示时带"AI 生成"标识）。
/// 常写着原题答案：错题详情揭开答案以后才显示，复习里不显示。
 String? get tutorRecap;/// 讲题结束后才有的最终答案与方法要点，复习时用来对照。
 String? get finalAnswer; List<String> get methodPoints;/// 学生自己的解析补充，不覆盖参考答案、原方法或 AI 诊断。
 String? get explanationNote; List<String> get explanationImagePaths; DateTime get createdAt; DateTime? get masteredAt; ReviewState get review;
/// Create a copy of MistakeEntry
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$MistakeEntryCopyWith<MistakeEntry> get copyWith => _$MistakeEntryCopyWithImpl<MistakeEntry>(this as MistakeEntry, _$identity);

  /// Serializes this MistakeEntry to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as MistakeEntry;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is MistakeEntry&&(identical(other.id, _this.id) || other.id == _this.id)&&(identical(other.problem, _this.problem) || other.problem == _this.problem)&&(identical(other.source, _this.source) || other.source == _this.source)&&(identical(other.sessionId, _this.sessionId) || other.sessionId == _this.sessionId)&&const DeepCollectionEquality().equals(other.knowledgePointIds, _this.knowledgePointIds)&&(identical(other.errorCause, _this.errorCause) || other.errorCause == _this.errorCause)&&(identical(other.diagnosis, _this.diagnosis) || other.diagnosis == _this.diagnosis)&&(identical(other.focusSkill, _this.focusSkill) || other.focusSkill == _this.focusSkill)&&(identical(other.tutorRecap, _this.tutorRecap) || other.tutorRecap == _this.tutorRecap)&&(identical(other.finalAnswer, _this.finalAnswer) || other.finalAnswer == _this.finalAnswer)&&const DeepCollectionEquality().equals(other.methodPoints, _this.methodPoints)&&(identical(other.explanationNote, _this.explanationNote) || other.explanationNote == _this.explanationNote)&&const DeepCollectionEquality().equals(other.explanationImagePaths, _this.explanationImagePaths)&&(identical(other.createdAt, _this.createdAt) || other.createdAt == _this.createdAt)&&(identical(other.masteredAt, _this.masteredAt) || other.masteredAt == _this.masteredAt)&&(identical(other.review, _this.review) || other.review == _this.review));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as MistakeEntry;
  return Object.hash(runtimeType,_this.id,_this.problem,_this.source,_this.sessionId,const DeepCollectionEquality().hash(_this.knowledgePointIds),_this.errorCause,_this.diagnosis,_this.focusSkill,_this.tutorRecap,_this.finalAnswer,const DeepCollectionEquality().hash(_this.methodPoints),_this.explanationNote,const DeepCollectionEquality().hash(_this.explanationImagePaths),_this.createdAt,_this.masteredAt,_this.review);
}

@override
String toString() {
  final _this = this as MistakeEntry;
  return 'MistakeEntry(id: ${_this.id}, problem: ${_this.problem}, source: ${_this.source}, sessionId: ${_this.sessionId}, knowledgePointIds: ${_this.knowledgePointIds}, errorCause: ${_this.errorCause}, diagnosis: ${_this.diagnosis}, focusSkill: ${_this.focusSkill}, tutorRecap: ${_this.tutorRecap}, finalAnswer: ${_this.finalAnswer}, methodPoints: ${_this.methodPoints}, explanationNote: ${_this.explanationNote}, explanationImagePaths: ${_this.explanationImagePaths}, createdAt: ${_this.createdAt}, masteredAt: ${_this.masteredAt}, review: ${_this.review})';
}


}

/// @nodoc
abstract mixin class $MistakeEntryCopyWith<$Res>  {
  factory $MistakeEntryCopyWith(MistakeEntry value, $Res Function(MistakeEntry) _then) = _$MistakeEntryCopyWithImpl;
@useResult
$Res call({
 String id, Problem problem, MistakeSource source, String? sessionId, List<String> knowledgePointIds, ErrorCause? errorCause, String? diagnosis, String? focusSkill, String? tutorRecap, String? finalAnswer, List<String> methodPoints, String? explanationNote, List<String> explanationImagePaths, DateTime createdAt, DateTime? masteredAt, ReviewState review
});


$ProblemCopyWith<$Res> get problem;$ReviewStateCopyWith<$Res> get review;

}
/// @nodoc
class _$MistakeEntryCopyWithImpl<$Res>
    implements $MistakeEntryCopyWith<$Res> {
  _$MistakeEntryCopyWithImpl(this._self, this._then);

  final MistakeEntry _self;
  final $Res Function(MistakeEntry) _then;

/// Create a copy of MistakeEntry
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? id = null,Object? problem = null,Object? source = null,Object? sessionId = freezed,Object? knowledgePointIds = null,Object? errorCause = freezed,Object? diagnosis = freezed,Object? focusSkill = freezed,Object? tutorRecap = freezed,Object? finalAnswer = freezed,Object? methodPoints = null,Object? explanationNote = freezed,Object? explanationImagePaths = null,Object? createdAt = null,Object? masteredAt = freezed,Object? review = null,}) {
  return _then(MistakeEntry(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,problem: null == problem ? _self.problem : problem // ignore: cast_nullable_to_non_nullable
as Problem,source: null == source ? _self.source : source // ignore: cast_nullable_to_non_nullable
as MistakeSource,sessionId: freezed == sessionId ? _self.sessionId : sessionId // ignore: cast_nullable_to_non_nullable
as String?,knowledgePointIds: null == knowledgePointIds ? _self.knowledgePointIds : knowledgePointIds // ignore: cast_nullable_to_non_nullable
as List<String>,errorCause: freezed == errorCause ? _self.errorCause : errorCause // ignore: cast_nullable_to_non_nullable
as ErrorCause?,diagnosis: freezed == diagnosis ? _self.diagnosis : diagnosis // ignore: cast_nullable_to_non_nullable
as String?,focusSkill: freezed == focusSkill ? _self.focusSkill : focusSkill // ignore: cast_nullable_to_non_nullable
as String?,tutorRecap: freezed == tutorRecap ? _self.tutorRecap : tutorRecap // ignore: cast_nullable_to_non_nullable
as String?,finalAnswer: freezed == finalAnswer ? _self.finalAnswer : finalAnswer // ignore: cast_nullable_to_non_nullable
as String?,methodPoints: null == methodPoints ? _self.methodPoints : methodPoints // ignore: cast_nullable_to_non_nullable
as List<String>,explanationNote: freezed == explanationNote ? _self.explanationNote : explanationNote // ignore: cast_nullable_to_non_nullable
as String?,explanationImagePaths: null == explanationImagePaths ? _self.explanationImagePaths : explanationImagePaths // ignore: cast_nullable_to_non_nullable
as List<String>,createdAt: null == createdAt ? _self.createdAt : createdAt // ignore: cast_nullable_to_non_nullable
as DateTime,masteredAt: freezed == masteredAt ? _self.masteredAt : masteredAt // ignore: cast_nullable_to_non_nullable
as DateTime?,review: null == review ? _self.review : review // ignore: cast_nullable_to_non_nullable
as ReviewState,
  ));
}
/// Create a copy of MistakeEntry
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$ProblemCopyWith<$Res> get problem {
  
  return $ProblemCopyWith<$Res>(_self.problem, (value) {
    return _then(_self.copyWith(problem: value));
  });
}/// Create a copy of MistakeEntry
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$ReviewStateCopyWith<$Res> get review {
  
  return $ReviewStateCopyWith<$Res>(_self.review, (value) {
    return _then(_self.copyWith(review: value));
  });
}
}


/// Adds pattern-matching-related methods to [MistakeEntry].
extension MistakeEntryPatterns on MistakeEntry {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _MistakeEntry value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _MistakeEntry() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _MistakeEntry value)  $default,){
final _that = this;
switch (_that) {
case _MistakeEntry():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _MistakeEntry value)?  $default,){
final _that = this;
switch (_that) {
case _MistakeEntry() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String id,  Problem problem,  MistakeSource source,  String? sessionId,  List<String> knowledgePointIds,  ErrorCause? errorCause,  String? diagnosis,  String? focusSkill,  String? tutorRecap,  String? finalAnswer,  List<String> methodPoints,  String? explanationNote,  List<String> explanationImagePaths,  DateTime createdAt,  DateTime? masteredAt,  ReviewState review)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _MistakeEntry() when $default != null:
return $default(_that.id,_that.problem,_that.source,_that.sessionId,_that.knowledgePointIds,_that.errorCause,_that.diagnosis,_that.focusSkill,_that.tutorRecap,_that.finalAnswer,_that.methodPoints,_that.explanationNote,_that.explanationImagePaths,_that.createdAt,_that.masteredAt,_that.review);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String id,  Problem problem,  MistakeSource source,  String? sessionId,  List<String> knowledgePointIds,  ErrorCause? errorCause,  String? diagnosis,  String? focusSkill,  String? tutorRecap,  String? finalAnswer,  List<String> methodPoints,  String? explanationNote,  List<String> explanationImagePaths,  DateTime createdAt,  DateTime? masteredAt,  ReviewState review)  $default,) {final _that = this;
switch (_that) {
case _MistakeEntry():
return $default(_that.id,_that.problem,_that.source,_that.sessionId,_that.knowledgePointIds,_that.errorCause,_that.diagnosis,_that.focusSkill,_that.tutorRecap,_that.finalAnswer,_that.methodPoints,_that.explanationNote,_that.explanationImagePaths,_that.createdAt,_that.masteredAt,_that.review);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String id,  Problem problem,  MistakeSource source,  String? sessionId,  List<String> knowledgePointIds,  ErrorCause? errorCause,  String? diagnosis,  String? focusSkill,  String? tutorRecap,  String? finalAnswer,  List<String> methodPoints,  String? explanationNote,  List<String> explanationImagePaths,  DateTime createdAt,  DateTime? masteredAt,  ReviewState review)?  $default,) {final _that = this;
switch (_that) {
case _MistakeEntry() when $default != null:
return $default(_that.id,_that.problem,_that.source,_that.sessionId,_that.knowledgePointIds,_that.errorCause,_that.diagnosis,_that.focusSkill,_that.tutorRecap,_that.finalAnswer,_that.methodPoints,_that.explanationNote,_that.explanationImagePaths,_that.createdAt,_that.masteredAt,_that.review);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _MistakeEntry extends MistakeEntry {
  const _MistakeEntry({required this.id, required this.problem, required this.source, this.sessionId,  List<String> knowledgePointIds = const <String>[], this.errorCause, this.diagnosis, this.focusSkill, this.tutorRecap, this.finalAnswer,  List<String> methodPoints = const <String>[], this.explanationNote,  List<String> explanationImagePaths = const <String>[], required this.createdAt, this.masteredAt, required this.review}): _knowledgePointIds = knowledgePointIds,_methodPoints = methodPoints,_explanationImagePaths = explanationImagePaths,super._();
  factory _MistakeEntry.fromJson(Map<String, dynamic> json) => _$MistakeEntryFromJson(json);

@override final  String id;
@override final  Problem problem;
@override final  MistakeSource source;
@override final  String? sessionId;
 final  List<String> _knowledgePointIds;
@override@JsonKey() List<String> get knowledgePointIds {
  if (_knowledgePointIds is EqualUnmodifiableListView) return _knowledgePointIds;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_knowledgePointIds);
}

@override final  ErrorCause? errorCause;
/// 讲题时 AI 按答错推断的具体误解（一句话，展示时带"AI 生成"标识）：学生在答案核验过的地方答错、
/// 命中误解库的那条，是 AI 的判断，不是审定的确认。
/// 只作参考：错因以 [errorCause]（学生选的优先）为准，这句话不改它。
@override final  String? diagnosis;
/// 这条误解落在哪个细分知识点上（[SessionOutcome.focusSkill]）：讲题后 7 天内、还没掌握时，
/// 「为你推荐」会多一组专门练它的题（docs/product/features/practice.md「针对上次的误解」）。
@override final  String? focusSkill;
/// 讲完时 AI 写的那段收尾的话（[SessionOutcome.recap]，两三句，展示时带"AI 生成"标识）。
/// 常写着原题答案：错题详情揭开答案以后才显示，复习里不显示。
@override final  String? tutorRecap;
/// 讲题结束后才有的最终答案与方法要点，复习时用来对照。
@override final  String? finalAnswer;
 final  List<String> _methodPoints;
@override@JsonKey() List<String> get methodPoints {
  if (_methodPoints is EqualUnmodifiableListView) return _methodPoints;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_methodPoints);
}

/// 学生自己的解析补充，不覆盖参考答案、原方法或 AI 诊断。
@override final  String? explanationNote;
 final  List<String> _explanationImagePaths;
@override@JsonKey() List<String> get explanationImagePaths {
  if (_explanationImagePaths is EqualUnmodifiableListView) return _explanationImagePaths;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_explanationImagePaths);
}

@override final  DateTime createdAt;
@override final  DateTime? masteredAt;
@override final  ReviewState review;

/// Create a copy of MistakeEntry
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$MistakeEntryCopyWith<_MistakeEntry> get copyWith => __$MistakeEntryCopyWithImpl<_MistakeEntry>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$MistakeEntryToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _MistakeEntry&&(identical(other.id, id) || other.id == id)&&(identical(other.problem, problem) || other.problem == problem)&&(identical(other.source, source) || other.source == source)&&(identical(other.sessionId, sessionId) || other.sessionId == sessionId)&&const DeepCollectionEquality().equals(other.knowledgePointIds, _knowledgePointIds)&&(identical(other.errorCause, errorCause) || other.errorCause == errorCause)&&(identical(other.diagnosis, diagnosis) || other.diagnosis == diagnosis)&&(identical(other.focusSkill, focusSkill) || other.focusSkill == focusSkill)&&(identical(other.tutorRecap, tutorRecap) || other.tutorRecap == tutorRecap)&&(identical(other.finalAnswer, finalAnswer) || other.finalAnswer == finalAnswer)&&const DeepCollectionEquality().equals(other.methodPoints, _methodPoints)&&(identical(other.explanationNote, explanationNote) || other.explanationNote == explanationNote)&&const DeepCollectionEquality().equals(other.explanationImagePaths, _explanationImagePaths)&&(identical(other.createdAt, createdAt) || other.createdAt == createdAt)&&(identical(other.masteredAt, masteredAt) || other.masteredAt == masteredAt)&&(identical(other.review, review) || other.review == review));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,id,problem,source,sessionId,const DeepCollectionEquality().hash(_knowledgePointIds),errorCause,diagnosis,focusSkill,tutorRecap,finalAnswer,const DeepCollectionEquality().hash(_methodPoints),explanationNote,const DeepCollectionEquality().hash(_explanationImagePaths),createdAt,masteredAt,review);
}

@override
String toString() {
    return 'MistakeEntry(id: $id, problem: $problem, source: $source, sessionId: $sessionId, knowledgePointIds: $knowledgePointIds, errorCause: $errorCause, diagnosis: $diagnosis, focusSkill: $focusSkill, tutorRecap: $tutorRecap, finalAnswer: $finalAnswer, methodPoints: $methodPoints, explanationNote: $explanationNote, explanationImagePaths: $explanationImagePaths, createdAt: $createdAt, masteredAt: $masteredAt, review: $review)';
}


}

/// @nodoc
abstract mixin class _$MistakeEntryCopyWith<$Res> implements $MistakeEntryCopyWith<$Res> {
  factory _$MistakeEntryCopyWith(_MistakeEntry value, $Res Function(_MistakeEntry) _then) = __$MistakeEntryCopyWithImpl;
@override @useResult
$Res call({
 String id, Problem problem, MistakeSource source, String? sessionId, List<String> knowledgePointIds, ErrorCause? errorCause, String? diagnosis, String? focusSkill, String? tutorRecap, String? finalAnswer, List<String> methodPoints, String? explanationNote, List<String> explanationImagePaths, DateTime createdAt, DateTime? masteredAt, ReviewState review
});


@override $ProblemCopyWith<$Res> get problem;@override $ReviewStateCopyWith<$Res> get review;

}
/// @nodoc
class __$MistakeEntryCopyWithImpl<$Res>
    implements _$MistakeEntryCopyWith<$Res> {
  __$MistakeEntryCopyWithImpl(this._self, this._then);

  final _MistakeEntry _self;
  final $Res Function(_MistakeEntry) _then;

/// Create a copy of MistakeEntry
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? id = null,Object? problem = null,Object? source = null,Object? sessionId = freezed,Object? knowledgePointIds = null,Object? errorCause = freezed,Object? diagnosis = freezed,Object? focusSkill = freezed,Object? tutorRecap = freezed,Object? finalAnswer = freezed,Object? methodPoints = null,Object? explanationNote = freezed,Object? explanationImagePaths = null,Object? createdAt = null,Object? masteredAt = freezed,Object? review = null,}) {
  return _then(_MistakeEntry(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,problem: null == problem ? _self.problem : problem // ignore: cast_nullable_to_non_nullable
as Problem,source: null == source ? _self.source : source // ignore: cast_nullable_to_non_nullable
as MistakeSource,sessionId: freezed == sessionId ? _self.sessionId : sessionId // ignore: cast_nullable_to_non_nullable
as String?,knowledgePointIds: null == knowledgePointIds ? _self._knowledgePointIds : knowledgePointIds // ignore: cast_nullable_to_non_nullable
as List<String>,errorCause: freezed == errorCause ? _self.errorCause : errorCause // ignore: cast_nullable_to_non_nullable
as ErrorCause?,diagnosis: freezed == diagnosis ? _self.diagnosis : diagnosis // ignore: cast_nullable_to_non_nullable
as String?,focusSkill: freezed == focusSkill ? _self.focusSkill : focusSkill // ignore: cast_nullable_to_non_nullable
as String?,tutorRecap: freezed == tutorRecap ? _self.tutorRecap : tutorRecap // ignore: cast_nullable_to_non_nullable
as String?,finalAnswer: freezed == finalAnswer ? _self.finalAnswer : finalAnswer // ignore: cast_nullable_to_non_nullable
as String?,methodPoints: null == methodPoints ? _self._methodPoints : methodPoints // ignore: cast_nullable_to_non_nullable
as List<String>,explanationNote: freezed == explanationNote ? _self.explanationNote : explanationNote // ignore: cast_nullable_to_non_nullable
as String?,explanationImagePaths: null == explanationImagePaths ? _self._explanationImagePaths : explanationImagePaths // ignore: cast_nullable_to_non_nullable
as List<String>,createdAt: null == createdAt ? _self.createdAt : createdAt // ignore: cast_nullable_to_non_nullable
as DateTime,masteredAt: freezed == masteredAt ? _self.masteredAt : masteredAt // ignore: cast_nullable_to_non_nullable
as DateTime?,review: null == review ? _self.review : review // ignore: cast_nullable_to_non_nullable
as ReviewState,
  ));
}

/// Create a copy of MistakeEntry
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$ProblemCopyWith<$Res> get problem {
  
  return $ProblemCopyWith<$Res>(_self.problem, (value) {
    return _then(_self.copyWith(problem: value));
  });
}/// Create a copy of MistakeEntry
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$ReviewStateCopyWith<$Res> get review {
  
  return $ReviewStateCopyWith<$Res>(_self.review, (value) {
    return _then(_self.copyWith(review: value));
  });
}
}

// dart format on
