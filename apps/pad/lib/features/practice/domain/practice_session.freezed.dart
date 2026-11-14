// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'practice_session.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;

/// @nodoc
mixin _$SessionAnswer {

 String get problemId; PracticeOutcome get outcome; List<String> get kpIds; int get difficulty; int get durationMs;/// 这一题作答前用了几级提示（0 没用，1 方向，2 关键一步）。
 int get hintLevel;/// 判分后拿到的标准答案（结果页回看、错题本用）。
 String? get answerLabel;/// 这次答错，新加入了错题本。
 bool get addedToMistakes; bool get viaTutor; bool get remedialCompleted;
/// Create a copy of SessionAnswer
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$SessionAnswerCopyWith<SessionAnswer> get copyWith => _$SessionAnswerCopyWithImpl<SessionAnswer>(this as SessionAnswer, _$identity);

  /// Serializes this SessionAnswer to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as SessionAnswer;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is SessionAnswer&&(identical(other.problemId, _this.problemId) || other.problemId == _this.problemId)&&(identical(other.outcome, _this.outcome) || other.outcome == _this.outcome)&&const DeepCollectionEquality().equals(other.kpIds, _this.kpIds)&&(identical(other.difficulty, _this.difficulty) || other.difficulty == _this.difficulty)&&(identical(other.durationMs, _this.durationMs) || other.durationMs == _this.durationMs)&&(identical(other.hintLevel, _this.hintLevel) || other.hintLevel == _this.hintLevel)&&(identical(other.answerLabel, _this.answerLabel) || other.answerLabel == _this.answerLabel)&&(identical(other.addedToMistakes, _this.addedToMistakes) || other.addedToMistakes == _this.addedToMistakes)&&(identical(other.viaTutor, _this.viaTutor) || other.viaTutor == _this.viaTutor)&&(identical(other.remedialCompleted, _this.remedialCompleted) || other.remedialCompleted == _this.remedialCompleted));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as SessionAnswer;
  return Object.hash(runtimeType,_this.problemId,_this.outcome,const DeepCollectionEquality().hash(_this.kpIds),_this.difficulty,_this.durationMs,_this.hintLevel,_this.answerLabel,_this.addedToMistakes,_this.viaTutor,_this.remedialCompleted);
}

@override
String toString() {
  final _this = this as SessionAnswer;
  return 'SessionAnswer(problemId: ${_this.problemId}, outcome: ${_this.outcome}, kpIds: ${_this.kpIds}, difficulty: ${_this.difficulty}, durationMs: ${_this.durationMs}, hintLevel: ${_this.hintLevel}, answerLabel: ${_this.answerLabel}, addedToMistakes: ${_this.addedToMistakes}, viaTutor: ${_this.viaTutor}, remedialCompleted: ${_this.remedialCompleted})';
}


}

/// @nodoc
abstract mixin class $SessionAnswerCopyWith<$Res>  {
  factory $SessionAnswerCopyWith(SessionAnswer value, $Res Function(SessionAnswer) _then) = _$SessionAnswerCopyWithImpl;
@useResult
$Res call({
 String problemId, PracticeOutcome outcome, List<String> kpIds, int difficulty, int durationMs, int hintLevel, String? answerLabel, bool addedToMistakes, bool viaTutor, bool remedialCompleted
});




}
/// @nodoc
class _$SessionAnswerCopyWithImpl<$Res>
    implements $SessionAnswerCopyWith<$Res> {
  _$SessionAnswerCopyWithImpl(this._self, this._then);

  final SessionAnswer _self;
  final $Res Function(SessionAnswer) _then;

/// Create a copy of SessionAnswer
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? problemId = null,Object? outcome = null,Object? kpIds = null,Object? difficulty = null,Object? durationMs = null,Object? hintLevel = null,Object? answerLabel = freezed,Object? addedToMistakes = null,Object? viaTutor = null,Object? remedialCompleted = null,}) {
  return _then(SessionAnswer(
problemId: null == problemId ? _self.problemId : problemId // ignore: cast_nullable_to_non_nullable
as String,outcome: null == outcome ? _self.outcome : outcome // ignore: cast_nullable_to_non_nullable
as PracticeOutcome,kpIds: null == kpIds ? _self.kpIds : kpIds // ignore: cast_nullable_to_non_nullable
as List<String>,difficulty: null == difficulty ? _self.difficulty : difficulty // ignore: cast_nullable_to_non_nullable
as int,durationMs: null == durationMs ? _self.durationMs : durationMs // ignore: cast_nullable_to_non_nullable
as int,hintLevel: null == hintLevel ? _self.hintLevel : hintLevel // ignore: cast_nullable_to_non_nullable
as int,answerLabel: freezed == answerLabel ? _self.answerLabel : answerLabel // ignore: cast_nullable_to_non_nullable
as String?,addedToMistakes: null == addedToMistakes ? _self.addedToMistakes : addedToMistakes // ignore: cast_nullable_to_non_nullable
as bool,viaTutor: null == viaTutor ? _self.viaTutor : viaTutor // ignore: cast_nullable_to_non_nullable
as bool,remedialCompleted: null == remedialCompleted ? _self.remedialCompleted : remedialCompleted // ignore: cast_nullable_to_non_nullable
as bool,
  ));
}

}


/// Adds pattern-matching-related methods to [SessionAnswer].
extension SessionAnswerPatterns on SessionAnswer {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _SessionAnswer value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _SessionAnswer() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _SessionAnswer value)  $default,){
final _that = this;
switch (_that) {
case _SessionAnswer():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _SessionAnswer value)?  $default,){
final _that = this;
switch (_that) {
case _SessionAnswer() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String problemId,  PracticeOutcome outcome,  List<String> kpIds,  int difficulty,  int durationMs,  int hintLevel,  String? answerLabel,  bool addedToMistakes,  bool viaTutor,  bool remedialCompleted)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _SessionAnswer() when $default != null:
return $default(_that.problemId,_that.outcome,_that.kpIds,_that.difficulty,_that.durationMs,_that.hintLevel,_that.answerLabel,_that.addedToMistakes,_that.viaTutor,_that.remedialCompleted);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String problemId,  PracticeOutcome outcome,  List<String> kpIds,  int difficulty,  int durationMs,  int hintLevel,  String? answerLabel,  bool addedToMistakes,  bool viaTutor,  bool remedialCompleted)  $default,) {final _that = this;
switch (_that) {
case _SessionAnswer():
return $default(_that.problemId,_that.outcome,_that.kpIds,_that.difficulty,_that.durationMs,_that.hintLevel,_that.answerLabel,_that.addedToMistakes,_that.viaTutor,_that.remedialCompleted);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String problemId,  PracticeOutcome outcome,  List<String> kpIds,  int difficulty,  int durationMs,  int hintLevel,  String? answerLabel,  bool addedToMistakes,  bool viaTutor,  bool remedialCompleted)?  $default,) {final _that = this;
switch (_that) {
case _SessionAnswer() when $default != null:
return $default(_that.problemId,_that.outcome,_that.kpIds,_that.difficulty,_that.durationMs,_that.hintLevel,_that.answerLabel,_that.addedToMistakes,_that.viaTutor,_that.remedialCompleted);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _SessionAnswer implements SessionAnswer {
  const _SessionAnswer({required this.problemId, required this.outcome,  List<String> kpIds = const <String>[], this.difficulty = 2, this.durationMs = 0, this.hintLevel = 0, this.answerLabel, this.addedToMistakes = false, this.viaTutor = false, this.remedialCompleted = false}): _kpIds = kpIds;
  factory _SessionAnswer.fromJson(Map<String, dynamic> json) => _$SessionAnswerFromJson(json);

@override final  String problemId;
@override final  PracticeOutcome outcome;
 final  List<String> _kpIds;
@override@JsonKey() List<String> get kpIds {
  if (_kpIds is EqualUnmodifiableListView) return _kpIds;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_kpIds);
}

@override@JsonKey() final  int difficulty;
@override@JsonKey() final  int durationMs;
/// 这一题作答前用了几级提示（0 没用，1 方向，2 关键一步）。
@override@JsonKey() final  int hintLevel;
/// 判分后拿到的标准答案（结果页回看、错题本用）。
@override final  String? answerLabel;
/// 这次答错，新加入了错题本。
@override@JsonKey() final  bool addedToMistakes;
@override@JsonKey() final  bool viaTutor;
@override@JsonKey() final  bool remedialCompleted;

/// Create a copy of SessionAnswer
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$SessionAnswerCopyWith<_SessionAnswer> get copyWith => __$SessionAnswerCopyWithImpl<_SessionAnswer>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$SessionAnswerToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _SessionAnswer&&(identical(other.problemId, problemId) || other.problemId == problemId)&&(identical(other.outcome, outcome) || other.outcome == outcome)&&const DeepCollectionEquality().equals(other.kpIds, _kpIds)&&(identical(other.difficulty, difficulty) || other.difficulty == difficulty)&&(identical(other.durationMs, durationMs) || other.durationMs == durationMs)&&(identical(other.hintLevel, hintLevel) || other.hintLevel == hintLevel)&&(identical(other.answerLabel, answerLabel) || other.answerLabel == answerLabel)&&(identical(other.addedToMistakes, addedToMistakes) || other.addedToMistakes == addedToMistakes)&&(identical(other.viaTutor, viaTutor) || other.viaTutor == viaTutor)&&(identical(other.remedialCompleted, remedialCompleted) || other.remedialCompleted == remedialCompleted));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,problemId,outcome,const DeepCollectionEquality().hash(_kpIds),difficulty,durationMs,hintLevel,answerLabel,addedToMistakes,viaTutor,remedialCompleted);
}

@override
String toString() {
    return 'SessionAnswer(problemId: $problemId, outcome: $outcome, kpIds: $kpIds, difficulty: $difficulty, durationMs: $durationMs, hintLevel: $hintLevel, answerLabel: $answerLabel, addedToMistakes: $addedToMistakes, viaTutor: $viaTutor, remedialCompleted: $remedialCompleted)';
}


}

/// @nodoc
abstract mixin class _$SessionAnswerCopyWith<$Res> implements $SessionAnswerCopyWith<$Res> {
  factory _$SessionAnswerCopyWith(_SessionAnswer value, $Res Function(_SessionAnswer) _then) = __$SessionAnswerCopyWithImpl;
@override @useResult
$Res call({
 String problemId, PracticeOutcome outcome, List<String> kpIds, int difficulty, int durationMs, int hintLevel, String? answerLabel, bool addedToMistakes, bool viaTutor, bool remedialCompleted
});




}
/// @nodoc
class __$SessionAnswerCopyWithImpl<$Res>
    implements _$SessionAnswerCopyWith<$Res> {
  __$SessionAnswerCopyWithImpl(this._self, this._then);

  final _SessionAnswer _self;
  final $Res Function(_SessionAnswer) _then;

/// Create a copy of SessionAnswer
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? problemId = null,Object? outcome = null,Object? kpIds = null,Object? difficulty = null,Object? durationMs = null,Object? hintLevel = null,Object? answerLabel = freezed,Object? addedToMistakes = null,Object? viaTutor = null,Object? remedialCompleted = null,}) {
  return _then(_SessionAnswer(
problemId: null == problemId ? _self.problemId : problemId // ignore: cast_nullable_to_non_nullable
as String,outcome: null == outcome ? _self.outcome : outcome // ignore: cast_nullable_to_non_nullable
as PracticeOutcome,kpIds: null == kpIds ? _self._kpIds : kpIds // ignore: cast_nullable_to_non_nullable
as List<String>,difficulty: null == difficulty ? _self.difficulty : difficulty // ignore: cast_nullable_to_non_nullable
as int,durationMs: null == durationMs ? _self.durationMs : durationMs // ignore: cast_nullable_to_non_nullable
as int,hintLevel: null == hintLevel ? _self.hintLevel : hintLevel // ignore: cast_nullable_to_non_nullable
as int,answerLabel: freezed == answerLabel ? _self.answerLabel : answerLabel // ignore: cast_nullable_to_non_nullable
as String?,addedToMistakes: null == addedToMistakes ? _self.addedToMistakes : addedToMistakes // ignore: cast_nullable_to_non_nullable
as bool,viaTutor: null == viaTutor ? _self.viaTutor : viaTutor // ignore: cast_nullable_to_non_nullable
as bool,remedialCompleted: null == remedialCompleted ? _self.remedialCompleted : remedialCompleted // ignore: cast_nullable_to_non_nullable
as bool,
  ));
}


}


/// @nodoc
mixin _$PracticeSession {

 String get id; PracticeSetPlan get plan; DateTime get startedAt; List<SessionAnswer> get answers;/// 开始时的学情：结果页据此算"这一组让哪些知识点变了多少"。
 List<KpMastery> get before; DateTime? get finishedAt;/// 逐题模式的一组提前结束的原因（做满了是 [AdaptiveStopReason.size]）；别的组是 null。
 AdaptiveStopReason? get stop;
/// Create a copy of PracticeSession
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$PracticeSessionCopyWith<PracticeSession> get copyWith => _$PracticeSessionCopyWithImpl<PracticeSession>(this as PracticeSession, _$identity);

  /// Serializes this PracticeSession to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as PracticeSession;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is PracticeSession&&(identical(other.id, _this.id) || other.id == _this.id)&&(identical(other.plan, _this.plan) || other.plan == _this.plan)&&(identical(other.startedAt, _this.startedAt) || other.startedAt == _this.startedAt)&&const DeepCollectionEquality().equals(other.answers, _this.answers)&&const DeepCollectionEquality().equals(other.before, _this.before)&&(identical(other.finishedAt, _this.finishedAt) || other.finishedAt == _this.finishedAt)&&(identical(other.stop, _this.stop) || other.stop == _this.stop));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as PracticeSession;
  return Object.hash(runtimeType,_this.id,_this.plan,_this.startedAt,const DeepCollectionEquality().hash(_this.answers),const DeepCollectionEquality().hash(_this.before),_this.finishedAt,_this.stop);
}

@override
String toString() {
  final _this = this as PracticeSession;
  return 'PracticeSession(id: ${_this.id}, plan: ${_this.plan}, startedAt: ${_this.startedAt}, answers: ${_this.answers}, before: ${_this.before}, finishedAt: ${_this.finishedAt}, stop: ${_this.stop})';
}


}

/// @nodoc
abstract mixin class $PracticeSessionCopyWith<$Res>  {
  factory $PracticeSessionCopyWith(PracticeSession value, $Res Function(PracticeSession) _then) = _$PracticeSessionCopyWithImpl;
@useResult
$Res call({
 String id, PracticeSetPlan plan, DateTime startedAt, List<SessionAnswer> answers, List<KpMastery> before, DateTime? finishedAt, AdaptiveStopReason? stop
});


$PracticeSetPlanCopyWith<$Res> get plan;

}
/// @nodoc
class _$PracticeSessionCopyWithImpl<$Res>
    implements $PracticeSessionCopyWith<$Res> {
  _$PracticeSessionCopyWithImpl(this._self, this._then);

  final PracticeSession _self;
  final $Res Function(PracticeSession) _then;

/// Create a copy of PracticeSession
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? id = null,Object? plan = null,Object? startedAt = null,Object? answers = null,Object? before = null,Object? finishedAt = freezed,Object? stop = freezed,}) {
  return _then(PracticeSession(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,plan: null == plan ? _self.plan : plan // ignore: cast_nullable_to_non_nullable
as PracticeSetPlan,startedAt: null == startedAt ? _self.startedAt : startedAt // ignore: cast_nullable_to_non_nullable
as DateTime,answers: null == answers ? _self.answers : answers // ignore: cast_nullable_to_non_nullable
as List<SessionAnswer>,before: null == before ? _self.before : before // ignore: cast_nullable_to_non_nullable
as List<KpMastery>,finishedAt: freezed == finishedAt ? _self.finishedAt : finishedAt // ignore: cast_nullable_to_non_nullable
as DateTime?,stop: freezed == stop ? _self.stop : stop // ignore: cast_nullable_to_non_nullable
as AdaptiveStopReason?,
  ));
}
/// Create a copy of PracticeSession
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$PracticeSetPlanCopyWith<$Res> get plan {
  
  return $PracticeSetPlanCopyWith<$Res>(_self.plan, (value) {
    return _then(_self.copyWith(plan: value));
  });
}
}


/// Adds pattern-matching-related methods to [PracticeSession].
extension PracticeSessionPatterns on PracticeSession {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _PracticeSession value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _PracticeSession() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _PracticeSession value)  $default,){
final _that = this;
switch (_that) {
case _PracticeSession():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _PracticeSession value)?  $default,){
final _that = this;
switch (_that) {
case _PracticeSession() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String id,  PracticeSetPlan plan,  DateTime startedAt,  List<SessionAnswer> answers,  List<KpMastery> before,  DateTime? finishedAt,  AdaptiveStopReason? stop)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _PracticeSession() when $default != null:
return $default(_that.id,_that.plan,_that.startedAt,_that.answers,_that.before,_that.finishedAt,_that.stop);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String id,  PracticeSetPlan plan,  DateTime startedAt,  List<SessionAnswer> answers,  List<KpMastery> before,  DateTime? finishedAt,  AdaptiveStopReason? stop)  $default,) {final _that = this;
switch (_that) {
case _PracticeSession():
return $default(_that.id,_that.plan,_that.startedAt,_that.answers,_that.before,_that.finishedAt,_that.stop);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String id,  PracticeSetPlan plan,  DateTime startedAt,  List<SessionAnswer> answers,  List<KpMastery> before,  DateTime? finishedAt,  AdaptiveStopReason? stop)?  $default,) {final _that = this;
switch (_that) {
case _PracticeSession() when $default != null:
return $default(_that.id,_that.plan,_that.startedAt,_that.answers,_that.before,_that.finishedAt,_that.stop);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _PracticeSession extends PracticeSession {
  const _PracticeSession({required this.id, required this.plan, required this.startedAt,  List<SessionAnswer> answers = const <SessionAnswer>[],  List<KpMastery> before = const <KpMastery>[], this.finishedAt, this.stop}): _answers = answers,_before = before,super._();
  factory _PracticeSession.fromJson(Map<String, dynamic> json) => _$PracticeSessionFromJson(json);

@override final  String id;
@override final  PracticeSetPlan plan;
@override final  DateTime startedAt;
 final  List<SessionAnswer> _answers;
@override@JsonKey() List<SessionAnswer> get answers {
  if (_answers is EqualUnmodifiableListView) return _answers;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_answers);
}

/// 开始时的学情：结果页据此算"这一组让哪些知识点变了多少"。
 final  List<KpMastery> _before;
/// 开始时的学情：结果页据此算"这一组让哪些知识点变了多少"。
@override@JsonKey() List<KpMastery> get before {
  if (_before is EqualUnmodifiableListView) return _before;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_before);
}

@override final  DateTime? finishedAt;
/// 逐题模式的一组提前结束的原因（做满了是 [AdaptiveStopReason.size]）；别的组是 null。
@override final  AdaptiveStopReason? stop;

/// Create a copy of PracticeSession
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$PracticeSessionCopyWith<_PracticeSession> get copyWith => __$PracticeSessionCopyWithImpl<_PracticeSession>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$PracticeSessionToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _PracticeSession&&(identical(other.id, id) || other.id == id)&&(identical(other.plan, plan) || other.plan == plan)&&(identical(other.startedAt, startedAt) || other.startedAt == startedAt)&&const DeepCollectionEquality().equals(other.answers, _answers)&&const DeepCollectionEquality().equals(other.before, _before)&&(identical(other.finishedAt, finishedAt) || other.finishedAt == finishedAt)&&(identical(other.stop, stop) || other.stop == stop));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,id,plan,startedAt,const DeepCollectionEquality().hash(_answers),const DeepCollectionEquality().hash(_before),finishedAt,stop);
}

@override
String toString() {
    return 'PracticeSession(id: $id, plan: $plan, startedAt: $startedAt, answers: $answers, before: $before, finishedAt: $finishedAt, stop: $stop)';
}


}

/// @nodoc
abstract mixin class _$PracticeSessionCopyWith<$Res> implements $PracticeSessionCopyWith<$Res> {
  factory _$PracticeSessionCopyWith(_PracticeSession value, $Res Function(_PracticeSession) _then) = __$PracticeSessionCopyWithImpl;
@override @useResult
$Res call({
 String id, PracticeSetPlan plan, DateTime startedAt, List<SessionAnswer> answers, List<KpMastery> before, DateTime? finishedAt, AdaptiveStopReason? stop
});


@override $PracticeSetPlanCopyWith<$Res> get plan;

}
/// @nodoc
class __$PracticeSessionCopyWithImpl<$Res>
    implements _$PracticeSessionCopyWith<$Res> {
  __$PracticeSessionCopyWithImpl(this._self, this._then);

  final _PracticeSession _self;
  final $Res Function(_PracticeSession) _then;

/// Create a copy of PracticeSession
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? id = null,Object? plan = null,Object? startedAt = null,Object? answers = null,Object? before = null,Object? finishedAt = freezed,Object? stop = freezed,}) {
  return _then(_PracticeSession(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,plan: null == plan ? _self.plan : plan // ignore: cast_nullable_to_non_nullable
as PracticeSetPlan,startedAt: null == startedAt ? _self.startedAt : startedAt // ignore: cast_nullable_to_non_nullable
as DateTime,answers: null == answers ? _self._answers : answers // ignore: cast_nullable_to_non_nullable
as List<SessionAnswer>,before: null == before ? _self._before : before // ignore: cast_nullable_to_non_nullable
as List<KpMastery>,finishedAt: freezed == finishedAt ? _self.finishedAt : finishedAt // ignore: cast_nullable_to_non_nullable
as DateTime?,stop: freezed == stop ? _self.stop : stop // ignore: cast_nullable_to_non_nullable
as AdaptiveStopReason?,
  ));
}

/// Create a copy of PracticeSession
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$PracticeSetPlanCopyWith<$Res> get plan {
  
  return $PracticeSetPlanCopyWith<$Res>(_self.plan, (value) {
    return _then(_self.copyWith(plan: value));
  });
}
}

// dart format on
