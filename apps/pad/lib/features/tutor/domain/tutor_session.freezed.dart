// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'tutor_session.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;

/// @nodoc
mixin _$TutorTurn {

 String get id; TurnRole get role; List<TutorBlock> get blocks; StudentInput? get input;/// 学生这一轮在界面上显示的文字（例如选项的完整内容）。
 String? get displayText; bool get streaming;/// 回复中途被打断（断网、退出 App）。
 bool get interrupted;
/// Create a copy of TutorTurn
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$TutorTurnCopyWith<TutorTurn> get copyWith => _$TutorTurnCopyWithImpl<TutorTurn>(this as TutorTurn, _$identity);

  /// Serializes this TutorTurn to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as TutorTurn;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is TutorTurn&&(identical(other.id, _this.id) || other.id == _this.id)&&(identical(other.role, _this.role) || other.role == _this.role)&&const DeepCollectionEquality().equals(other.blocks, _this.blocks)&&(identical(other.input, _this.input) || other.input == _this.input)&&(identical(other.displayText, _this.displayText) || other.displayText == _this.displayText)&&(identical(other.streaming, _this.streaming) || other.streaming == _this.streaming)&&(identical(other.interrupted, _this.interrupted) || other.interrupted == _this.interrupted));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as TutorTurn;
  return Object.hash(runtimeType,_this.id,_this.role,const DeepCollectionEquality().hash(_this.blocks),_this.input,_this.displayText,_this.streaming,_this.interrupted);
}

@override
String toString() {
  final _this = this as TutorTurn;
  return 'TutorTurn(id: ${_this.id}, role: ${_this.role}, blocks: ${_this.blocks}, input: ${_this.input}, displayText: ${_this.displayText}, streaming: ${_this.streaming}, interrupted: ${_this.interrupted})';
}


}

/// @nodoc
abstract mixin class $TutorTurnCopyWith<$Res>  {
  factory $TutorTurnCopyWith(TutorTurn value, $Res Function(TutorTurn) _then) = _$TutorTurnCopyWithImpl;
@useResult
$Res call({
 String id, TurnRole role, List<TutorBlock> blocks, StudentInput? input, String? displayText, bool streaming, bool interrupted
});


$StudentInputCopyWith<$Res>? get input;

}
/// @nodoc
class _$TutorTurnCopyWithImpl<$Res>
    implements $TutorTurnCopyWith<$Res> {
  _$TutorTurnCopyWithImpl(this._self, this._then);

  final TutorTurn _self;
  final $Res Function(TutorTurn) _then;

/// Create a copy of TutorTurn
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? id = null,Object? role = null,Object? blocks = null,Object? input = freezed,Object? displayText = freezed,Object? streaming = null,Object? interrupted = null,}) {
  return _then(TutorTurn(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,role: null == role ? _self.role : role // ignore: cast_nullable_to_non_nullable
as TurnRole,blocks: null == blocks ? _self.blocks : blocks // ignore: cast_nullable_to_non_nullable
as List<TutorBlock>,input: freezed == input ? _self.input : input // ignore: cast_nullable_to_non_nullable
as StudentInput?,displayText: freezed == displayText ? _self.displayText : displayText // ignore: cast_nullable_to_non_nullable
as String?,streaming: null == streaming ? _self.streaming : streaming // ignore: cast_nullable_to_non_nullable
as bool,interrupted: null == interrupted ? _self.interrupted : interrupted // ignore: cast_nullable_to_non_nullable
as bool,
  ));
}
/// Create a copy of TutorTurn
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$StudentInputCopyWith<$Res>? get input {
    if (_self.input == null) {
    return null;
  }

  return $StudentInputCopyWith<$Res>(_self.input!, (value) {
    return _then(_self.copyWith(input: value));
  });
}
}


/// Adds pattern-matching-related methods to [TutorTurn].
extension TutorTurnPatterns on TutorTurn {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _TutorTurn value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _TutorTurn() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _TutorTurn value)  $default,){
final _that = this;
switch (_that) {
case _TutorTurn():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _TutorTurn value)?  $default,){
final _that = this;
switch (_that) {
case _TutorTurn() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String id,  TurnRole role,  List<TutorBlock> blocks,  StudentInput? input,  String? displayText,  bool streaming,  bool interrupted)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _TutorTurn() when $default != null:
return $default(_that.id,_that.role,_that.blocks,_that.input,_that.displayText,_that.streaming,_that.interrupted);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String id,  TurnRole role,  List<TutorBlock> blocks,  StudentInput? input,  String? displayText,  bool streaming,  bool interrupted)  $default,) {final _that = this;
switch (_that) {
case _TutorTurn():
return $default(_that.id,_that.role,_that.blocks,_that.input,_that.displayText,_that.streaming,_that.interrupted);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String id,  TurnRole role,  List<TutorBlock> blocks,  StudentInput? input,  String? displayText,  bool streaming,  bool interrupted)?  $default,) {final _that = this;
switch (_that) {
case _TutorTurn() when $default != null:
return $default(_that.id,_that.role,_that.blocks,_that.input,_that.displayText,_that.streaming,_that.interrupted);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _TutorTurn implements TutorTurn {
  const _TutorTurn({required this.id, required this.role,  List<TutorBlock> blocks = const <TutorBlock>[], this.input, this.displayText, this.streaming = false, this.interrupted = false}): _blocks = blocks;
  factory _TutorTurn.fromJson(Map<String, dynamic> json) => _$TutorTurnFromJson(json);

@override final  String id;
@override final  TurnRole role;
 final  List<TutorBlock> _blocks;
@override@JsonKey() List<TutorBlock> get blocks {
  if (_blocks is EqualUnmodifiableListView) return _blocks;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_blocks);
}

@override final  StudentInput? input;
/// 学生这一轮在界面上显示的文字（例如选项的完整内容）。
@override final  String? displayText;
@override@JsonKey() final  bool streaming;
/// 回复中途被打断（断网、退出 App）。
@override@JsonKey() final  bool interrupted;

/// Create a copy of TutorTurn
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$TutorTurnCopyWith<_TutorTurn> get copyWith => __$TutorTurnCopyWithImpl<_TutorTurn>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$TutorTurnToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _TutorTurn&&(identical(other.id, id) || other.id == id)&&(identical(other.role, role) || other.role == role)&&const DeepCollectionEquality().equals(other.blocks, _blocks)&&(identical(other.input, input) || other.input == input)&&(identical(other.displayText, displayText) || other.displayText == displayText)&&(identical(other.streaming, streaming) || other.streaming == streaming)&&(identical(other.interrupted, interrupted) || other.interrupted == interrupted));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,id,role,const DeepCollectionEquality().hash(_blocks),input,displayText,streaming,interrupted);
}

@override
String toString() {
    return 'TutorTurn(id: $id, role: $role, blocks: $blocks, input: $input, displayText: $displayText, streaming: $streaming, interrupted: $interrupted)';
}


}

/// @nodoc
abstract mixin class _$TutorTurnCopyWith<$Res> implements $TutorTurnCopyWith<$Res> {
  factory _$TutorTurnCopyWith(_TutorTurn value, $Res Function(_TutorTurn) _then) = __$TutorTurnCopyWithImpl;
@override @useResult
$Res call({
 String id, TurnRole role, List<TutorBlock> blocks, StudentInput? input, String? displayText, bool streaming, bool interrupted
});


@override $StudentInputCopyWith<$Res>? get input;

}
/// @nodoc
class __$TutorTurnCopyWithImpl<$Res>
    implements _$TutorTurnCopyWith<$Res> {
  __$TutorTurnCopyWithImpl(this._self, this._then);

  final _TutorTurn _self;
  final $Res Function(_TutorTurn) _then;

/// Create a copy of TutorTurn
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? id = null,Object? role = null,Object? blocks = null,Object? input = freezed,Object? displayText = freezed,Object? streaming = null,Object? interrupted = null,}) {
  return _then(_TutorTurn(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,role: null == role ? _self.role : role // ignore: cast_nullable_to_non_nullable
as TurnRole,blocks: null == blocks ? _self._blocks : blocks // ignore: cast_nullable_to_non_nullable
as List<TutorBlock>,input: freezed == input ? _self.input : input // ignore: cast_nullable_to_non_nullable
as StudentInput?,displayText: freezed == displayText ? _self.displayText : displayText // ignore: cast_nullable_to_non_nullable
as String?,streaming: null == streaming ? _self.streaming : streaming // ignore: cast_nullable_to_non_nullable
as bool,interrupted: null == interrupted ? _self.interrupted : interrupted // ignore: cast_nullable_to_non_nullable
as bool,
  ));
}

/// Create a copy of TutorTurn
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$StudentInputCopyWith<$Res>? get input {
    if (_self.input == null) {
    return null;
  }

  return $StudentInputCopyWith<$Res>(_self.input!, (value) {
    return _then(_self.copyWith(input: value));
  });
}
}


/// @nodoc
mixin _$TutorSession {

 String get id; Problem get problem; List<TutorTurn> get turns; TutorPhase get phase; AwaitingInput get awaiting; HintState get hint;/// 网关报告的讲题进度；旧版网关和旧会话没有，顶栏退回按阶段显示。
 TutorProgress? get progress; SessionOutcome? get outcome;/// 从错题详情重做时关联原收藏；仅本地使用，不参与网关协议。
 String? get mistakeId; bool get fromPractice; DateTime get startedAt; DateTime? get updatedAt; DateTime? get completedAt; bool get abandoned; TutorContext? get context; bool get completionRecorded;
/// Create a copy of TutorSession
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$TutorSessionCopyWith<TutorSession> get copyWith => _$TutorSessionCopyWithImpl<TutorSession>(this as TutorSession, _$identity);

  /// Serializes this TutorSession to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as TutorSession;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is TutorSession&&(identical(other.id, _this.id) || other.id == _this.id)&&(identical(other.problem, _this.problem) || other.problem == _this.problem)&&const DeepCollectionEquality().equals(other.turns, _this.turns)&&(identical(other.phase, _this.phase) || other.phase == _this.phase)&&(identical(other.awaiting, _this.awaiting) || other.awaiting == _this.awaiting)&&(identical(other.hint, _this.hint) || other.hint == _this.hint)&&(identical(other.progress, _this.progress) || other.progress == _this.progress)&&(identical(other.outcome, _this.outcome) || other.outcome == _this.outcome)&&(identical(other.mistakeId, _this.mistakeId) || other.mistakeId == _this.mistakeId)&&(identical(other.fromPractice, _this.fromPractice) || other.fromPractice == _this.fromPractice)&&(identical(other.startedAt, _this.startedAt) || other.startedAt == _this.startedAt)&&(identical(other.updatedAt, _this.updatedAt) || other.updatedAt == _this.updatedAt)&&(identical(other.completedAt, _this.completedAt) || other.completedAt == _this.completedAt)&&(identical(other.abandoned, _this.abandoned) || other.abandoned == _this.abandoned)&&(identical(other.context, _this.context) || other.context == _this.context)&&(identical(other.completionRecorded, _this.completionRecorded) || other.completionRecorded == _this.completionRecorded));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as TutorSession;
  return Object.hash(runtimeType,_this.id,_this.problem,const DeepCollectionEquality().hash(_this.turns),_this.phase,_this.awaiting,_this.hint,_this.progress,_this.outcome,_this.mistakeId,_this.fromPractice,_this.startedAt,_this.updatedAt,_this.completedAt,_this.abandoned,_this.context,_this.completionRecorded);
}

@override
String toString() {
  final _this = this as TutorSession;
  return 'TutorSession(id: ${_this.id}, problem: ${_this.problem}, turns: ${_this.turns}, phase: ${_this.phase}, awaiting: ${_this.awaiting}, hint: ${_this.hint}, progress: ${_this.progress}, outcome: ${_this.outcome}, mistakeId: ${_this.mistakeId}, fromPractice: ${_this.fromPractice}, startedAt: ${_this.startedAt}, updatedAt: ${_this.updatedAt}, completedAt: ${_this.completedAt}, abandoned: ${_this.abandoned}, context: ${_this.context}, completionRecorded: ${_this.completionRecorded})';
}


}

/// @nodoc
abstract mixin class $TutorSessionCopyWith<$Res>  {
  factory $TutorSessionCopyWith(TutorSession value, $Res Function(TutorSession) _then) = _$TutorSessionCopyWithImpl;
@useResult
$Res call({
 String id, Problem problem, List<TutorTurn> turns, TutorPhase phase, AwaitingInput awaiting, HintState hint, TutorProgress? progress, SessionOutcome? outcome, String? mistakeId, bool fromPractice, DateTime startedAt, DateTime? updatedAt, DateTime? completedAt, bool abandoned, TutorContext? context, bool completionRecorded
});


$ProblemCopyWith<$Res> get problem;$AwaitingInputCopyWith<$Res> get awaiting;$HintStateCopyWith<$Res> get hint;$TutorProgressCopyWith<$Res>? get progress;$SessionOutcomeCopyWith<$Res>? get outcome;$TutorContextCopyWith<$Res>? get context;

}
/// @nodoc
class _$TutorSessionCopyWithImpl<$Res>
    implements $TutorSessionCopyWith<$Res> {
  _$TutorSessionCopyWithImpl(this._self, this._then);

  final TutorSession _self;
  final $Res Function(TutorSession) _then;

/// Create a copy of TutorSession
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? id = null,Object? problem = null,Object? turns = null,Object? phase = null,Object? awaiting = null,Object? hint = null,Object? progress = freezed,Object? outcome = freezed,Object? mistakeId = freezed,Object? fromPractice = null,Object? startedAt = null,Object? updatedAt = freezed,Object? completedAt = freezed,Object? abandoned = null,Object? context = freezed,Object? completionRecorded = null,}) {
  return _then(TutorSession(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,problem: null == problem ? _self.problem : problem // ignore: cast_nullable_to_non_nullable
as Problem,turns: null == turns ? _self.turns : turns // ignore: cast_nullable_to_non_nullable
as List<TutorTurn>,phase: null == phase ? _self.phase : phase // ignore: cast_nullable_to_non_nullable
as TutorPhase,awaiting: null == awaiting ? _self.awaiting : awaiting // ignore: cast_nullable_to_non_nullable
as AwaitingInput,hint: null == hint ? _self.hint : hint // ignore: cast_nullable_to_non_nullable
as HintState,progress: freezed == progress ? _self.progress : progress // ignore: cast_nullable_to_non_nullable
as TutorProgress?,outcome: freezed == outcome ? _self.outcome : outcome // ignore: cast_nullable_to_non_nullable
as SessionOutcome?,mistakeId: freezed == mistakeId ? _self.mistakeId : mistakeId // ignore: cast_nullable_to_non_nullable
as String?,fromPractice: null == fromPractice ? _self.fromPractice : fromPractice // ignore: cast_nullable_to_non_nullable
as bool,startedAt: null == startedAt ? _self.startedAt : startedAt // ignore: cast_nullable_to_non_nullable
as DateTime,updatedAt: freezed == updatedAt ? _self.updatedAt : updatedAt // ignore: cast_nullable_to_non_nullable
as DateTime?,completedAt: freezed == completedAt ? _self.completedAt : completedAt // ignore: cast_nullable_to_non_nullable
as DateTime?,abandoned: null == abandoned ? _self.abandoned : abandoned // ignore: cast_nullable_to_non_nullable
as bool,context: freezed == context ? _self.context : context // ignore: cast_nullable_to_non_nullable
as TutorContext?,completionRecorded: null == completionRecorded ? _self.completionRecorded : completionRecorded // ignore: cast_nullable_to_non_nullable
as bool,
  ));
}
/// Create a copy of TutorSession
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$ProblemCopyWith<$Res> get problem {
  
  return $ProblemCopyWith<$Res>(_self.problem, (value) {
    return _then(_self.copyWith(problem: value));
  });
}/// Create a copy of TutorSession
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$AwaitingInputCopyWith<$Res> get awaiting {
  
  return $AwaitingInputCopyWith<$Res>(_self.awaiting, (value) {
    return _then(_self.copyWith(awaiting: value));
  });
}/// Create a copy of TutorSession
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$HintStateCopyWith<$Res> get hint {
  
  return $HintStateCopyWith<$Res>(_self.hint, (value) {
    return _then(_self.copyWith(hint: value));
  });
}/// Create a copy of TutorSession
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$TutorProgressCopyWith<$Res>? get progress {
    if (_self.progress == null) {
    return null;
  }

  return $TutorProgressCopyWith<$Res>(_self.progress!, (value) {
    return _then(_self.copyWith(progress: value));
  });
}/// Create a copy of TutorSession
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$SessionOutcomeCopyWith<$Res>? get outcome {
    if (_self.outcome == null) {
    return null;
  }

  return $SessionOutcomeCopyWith<$Res>(_self.outcome!, (value) {
    return _then(_self.copyWith(outcome: value));
  });
}/// Create a copy of TutorSession
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$TutorContextCopyWith<$Res>? get context {
    if (_self.context == null) {
    return null;
  }

  return $TutorContextCopyWith<$Res>(_self.context!, (value) {
    return _then(_self.copyWith(context: value));
  });
}
}


/// Adds pattern-matching-related methods to [TutorSession].
extension TutorSessionPatterns on TutorSession {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _TutorSession value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _TutorSession() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _TutorSession value)  $default,){
final _that = this;
switch (_that) {
case _TutorSession():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _TutorSession value)?  $default,){
final _that = this;
switch (_that) {
case _TutorSession() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String id,  Problem problem,  List<TutorTurn> turns,  TutorPhase phase,  AwaitingInput awaiting,  HintState hint,  TutorProgress? progress,  SessionOutcome? outcome,  String? mistakeId,  bool fromPractice,  DateTime startedAt,  DateTime? updatedAt,  DateTime? completedAt,  bool abandoned,  TutorContext? context,  bool completionRecorded)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _TutorSession() when $default != null:
return $default(_that.id,_that.problem,_that.turns,_that.phase,_that.awaiting,_that.hint,_that.progress,_that.outcome,_that.mistakeId,_that.fromPractice,_that.startedAt,_that.updatedAt,_that.completedAt,_that.abandoned,_that.context,_that.completionRecorded);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String id,  Problem problem,  List<TutorTurn> turns,  TutorPhase phase,  AwaitingInput awaiting,  HintState hint,  TutorProgress? progress,  SessionOutcome? outcome,  String? mistakeId,  bool fromPractice,  DateTime startedAt,  DateTime? updatedAt,  DateTime? completedAt,  bool abandoned,  TutorContext? context,  bool completionRecorded)  $default,) {final _that = this;
switch (_that) {
case _TutorSession():
return $default(_that.id,_that.problem,_that.turns,_that.phase,_that.awaiting,_that.hint,_that.progress,_that.outcome,_that.mistakeId,_that.fromPractice,_that.startedAt,_that.updatedAt,_that.completedAt,_that.abandoned,_that.context,_that.completionRecorded);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String id,  Problem problem,  List<TutorTurn> turns,  TutorPhase phase,  AwaitingInput awaiting,  HintState hint,  TutorProgress? progress,  SessionOutcome? outcome,  String? mistakeId,  bool fromPractice,  DateTime startedAt,  DateTime? updatedAt,  DateTime? completedAt,  bool abandoned,  TutorContext? context,  bool completionRecorded)?  $default,) {final _that = this;
switch (_that) {
case _TutorSession() when $default != null:
return $default(_that.id,_that.problem,_that.turns,_that.phase,_that.awaiting,_that.hint,_that.progress,_that.outcome,_that.mistakeId,_that.fromPractice,_that.startedAt,_that.updatedAt,_that.completedAt,_that.abandoned,_that.context,_that.completionRecorded);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _TutorSession extends TutorSession {
  const _TutorSession({required this.id, required this.problem,  List<TutorTurn> turns = const <TutorTurn>[], this.phase = TutorPhase.understand, this.awaiting = const AwaitingInput(), this.hint = const HintState(), this.progress, this.outcome, this.mistakeId, this.fromPractice = false, required this.startedAt, this.updatedAt, this.completedAt, this.abandoned = false, this.context, this.completionRecorded = false}): _turns = turns,super._();
  factory _TutorSession.fromJson(Map<String, dynamic> json) => _$TutorSessionFromJson(json);

@override final  String id;
@override final  Problem problem;
 final  List<TutorTurn> _turns;
@override@JsonKey() List<TutorTurn> get turns {
  if (_turns is EqualUnmodifiableListView) return _turns;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_turns);
}

@override@JsonKey() final  TutorPhase phase;
@override@JsonKey() final  AwaitingInput awaiting;
@override@JsonKey() final  HintState hint;
/// 网关报告的讲题进度；旧版网关和旧会话没有，顶栏退回按阶段显示。
@override final  TutorProgress? progress;
@override final  SessionOutcome? outcome;
/// 从错题详情重做时关联原收藏；仅本地使用，不参与网关协议。
@override final  String? mistakeId;
@override@JsonKey() final  bool fromPractice;
@override final  DateTime startedAt;
@override final  DateTime? updatedAt;
@override final  DateTime? completedAt;
@override@JsonKey() final  bool abandoned;
@override final  TutorContext? context;
@override@JsonKey() final  bool completionRecorded;

/// Create a copy of TutorSession
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$TutorSessionCopyWith<_TutorSession> get copyWith => __$TutorSessionCopyWithImpl<_TutorSession>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$TutorSessionToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _TutorSession&&(identical(other.id, id) || other.id == id)&&(identical(other.problem, problem) || other.problem == problem)&&const DeepCollectionEquality().equals(other.turns, _turns)&&(identical(other.phase, phase) || other.phase == phase)&&(identical(other.awaiting, awaiting) || other.awaiting == awaiting)&&(identical(other.hint, hint) || other.hint == hint)&&(identical(other.progress, progress) || other.progress == progress)&&(identical(other.outcome, outcome) || other.outcome == outcome)&&(identical(other.mistakeId, mistakeId) || other.mistakeId == mistakeId)&&(identical(other.fromPractice, fromPractice) || other.fromPractice == fromPractice)&&(identical(other.startedAt, startedAt) || other.startedAt == startedAt)&&(identical(other.updatedAt, updatedAt) || other.updatedAt == updatedAt)&&(identical(other.completedAt, completedAt) || other.completedAt == completedAt)&&(identical(other.abandoned, abandoned) || other.abandoned == abandoned)&&(identical(other.context, context) || other.context == context)&&(identical(other.completionRecorded, completionRecorded) || other.completionRecorded == completionRecorded));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,id,problem,const DeepCollectionEquality().hash(_turns),phase,awaiting,hint,progress,outcome,mistakeId,fromPractice,startedAt,updatedAt,completedAt,abandoned,context,completionRecorded);
}

@override
String toString() {
    return 'TutorSession(id: $id, problem: $problem, turns: $turns, phase: $phase, awaiting: $awaiting, hint: $hint, progress: $progress, outcome: $outcome, mistakeId: $mistakeId, fromPractice: $fromPractice, startedAt: $startedAt, updatedAt: $updatedAt, completedAt: $completedAt, abandoned: $abandoned, context: $context, completionRecorded: $completionRecorded)';
}


}

/// @nodoc
abstract mixin class _$TutorSessionCopyWith<$Res> implements $TutorSessionCopyWith<$Res> {
  factory _$TutorSessionCopyWith(_TutorSession value, $Res Function(_TutorSession) _then) = __$TutorSessionCopyWithImpl;
@override @useResult
$Res call({
 String id, Problem problem, List<TutorTurn> turns, TutorPhase phase, AwaitingInput awaiting, HintState hint, TutorProgress? progress, SessionOutcome? outcome, String? mistakeId, bool fromPractice, DateTime startedAt, DateTime? updatedAt, DateTime? completedAt, bool abandoned, TutorContext? context, bool completionRecorded
});


@override $ProblemCopyWith<$Res> get problem;@override $AwaitingInputCopyWith<$Res> get awaiting;@override $HintStateCopyWith<$Res> get hint;@override $TutorProgressCopyWith<$Res>? get progress;@override $SessionOutcomeCopyWith<$Res>? get outcome;@override $TutorContextCopyWith<$Res>? get context;

}
/// @nodoc
class __$TutorSessionCopyWithImpl<$Res>
    implements _$TutorSessionCopyWith<$Res> {
  __$TutorSessionCopyWithImpl(this._self, this._then);

  final _TutorSession _self;
  final $Res Function(_TutorSession) _then;

/// Create a copy of TutorSession
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? id = null,Object? problem = null,Object? turns = null,Object? phase = null,Object? awaiting = null,Object? hint = null,Object? progress = freezed,Object? outcome = freezed,Object? mistakeId = freezed,Object? fromPractice = null,Object? startedAt = null,Object? updatedAt = freezed,Object? completedAt = freezed,Object? abandoned = null,Object? context = freezed,Object? completionRecorded = null,}) {
  return _then(_TutorSession(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,problem: null == problem ? _self.problem : problem // ignore: cast_nullable_to_non_nullable
as Problem,turns: null == turns ? _self._turns : turns // ignore: cast_nullable_to_non_nullable
as List<TutorTurn>,phase: null == phase ? _self.phase : phase // ignore: cast_nullable_to_non_nullable
as TutorPhase,awaiting: null == awaiting ? _self.awaiting : awaiting // ignore: cast_nullable_to_non_nullable
as AwaitingInput,hint: null == hint ? _self.hint : hint // ignore: cast_nullable_to_non_nullable
as HintState,progress: freezed == progress ? _self.progress : progress // ignore: cast_nullable_to_non_nullable
as TutorProgress?,outcome: freezed == outcome ? _self.outcome : outcome // ignore: cast_nullable_to_non_nullable
as SessionOutcome?,mistakeId: freezed == mistakeId ? _self.mistakeId : mistakeId // ignore: cast_nullable_to_non_nullable
as String?,fromPractice: null == fromPractice ? _self.fromPractice : fromPractice // ignore: cast_nullable_to_non_nullable
as bool,startedAt: null == startedAt ? _self.startedAt : startedAt // ignore: cast_nullable_to_non_nullable
as DateTime,updatedAt: freezed == updatedAt ? _self.updatedAt : updatedAt // ignore: cast_nullable_to_non_nullable
as DateTime?,completedAt: freezed == completedAt ? _self.completedAt : completedAt // ignore: cast_nullable_to_non_nullable
as DateTime?,abandoned: null == abandoned ? _self.abandoned : abandoned // ignore: cast_nullable_to_non_nullable
as bool,context: freezed == context ? _self.context : context // ignore: cast_nullable_to_non_nullable
as TutorContext?,completionRecorded: null == completionRecorded ? _self.completionRecorded : completionRecorded // ignore: cast_nullable_to_non_nullable
as bool,
  ));
}

/// Create a copy of TutorSession
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$ProblemCopyWith<$Res> get problem {
  
  return $ProblemCopyWith<$Res>(_self.problem, (value) {
    return _then(_self.copyWith(problem: value));
  });
}/// Create a copy of TutorSession
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$AwaitingInputCopyWith<$Res> get awaiting {
  
  return $AwaitingInputCopyWith<$Res>(_self.awaiting, (value) {
    return _then(_self.copyWith(awaiting: value));
  });
}/// Create a copy of TutorSession
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$HintStateCopyWith<$Res> get hint {
  
  return $HintStateCopyWith<$Res>(_self.hint, (value) {
    return _then(_self.copyWith(hint: value));
  });
}/// Create a copy of TutorSession
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$TutorProgressCopyWith<$Res>? get progress {
    if (_self.progress == null) {
    return null;
  }

  return $TutorProgressCopyWith<$Res>(_self.progress!, (value) {
    return _then(_self.copyWith(progress: value));
  });
}/// Create a copy of TutorSession
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$SessionOutcomeCopyWith<$Res>? get outcome {
    if (_self.outcome == null) {
    return null;
  }

  return $SessionOutcomeCopyWith<$Res>(_self.outcome!, (value) {
    return _then(_self.copyWith(outcome: value));
  });
}/// Create a copy of TutorSession
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$TutorContextCopyWith<$Res>? get context {
    if (_self.context == null) {
    return null;
  }

  return $TutorContextCopyWith<$Res>(_self.context!, (value) {
    return _then(_self.copyWith(context: value));
  });
}
}


/// @nodoc
mixin _$TutorInitialAttempt {

 String get kind; String get value; bool? get reportedCorrect; int get hintsUsed;
/// Create a copy of TutorInitialAttempt
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$TutorInitialAttemptCopyWith<TutorInitialAttempt> get copyWith => _$TutorInitialAttemptCopyWithImpl<TutorInitialAttempt>(this as TutorInitialAttempt, _$identity);

  /// Serializes this TutorInitialAttempt to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as TutorInitialAttempt;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is TutorInitialAttempt&&(identical(other.kind, _this.kind) || other.kind == _this.kind)&&(identical(other.value, _this.value) || other.value == _this.value)&&(identical(other.reportedCorrect, _this.reportedCorrect) || other.reportedCorrect == _this.reportedCorrect)&&(identical(other.hintsUsed, _this.hintsUsed) || other.hintsUsed == _this.hintsUsed));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as TutorInitialAttempt;
  return Object.hash(runtimeType,_this.kind,_this.value,_this.reportedCorrect,_this.hintsUsed);
}

@override
String toString() {
  final _this = this as TutorInitialAttempt;
  return 'TutorInitialAttempt(kind: ${_this.kind}, value: ${_this.value}, reportedCorrect: ${_this.reportedCorrect}, hintsUsed: ${_this.hintsUsed})';
}


}

/// @nodoc
abstract mixin class $TutorInitialAttemptCopyWith<$Res>  {
  factory $TutorInitialAttemptCopyWith(TutorInitialAttempt value, $Res Function(TutorInitialAttempt) _then) = _$TutorInitialAttemptCopyWithImpl;
@useResult
$Res call({
 String kind, String value, bool? reportedCorrect, int hintsUsed
});




}
/// @nodoc
class _$TutorInitialAttemptCopyWithImpl<$Res>
    implements $TutorInitialAttemptCopyWith<$Res> {
  _$TutorInitialAttemptCopyWithImpl(this._self, this._then);

  final TutorInitialAttempt _self;
  final $Res Function(TutorInitialAttempt) _then;

/// Create a copy of TutorInitialAttempt
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? kind = null,Object? value = null,Object? reportedCorrect = freezed,Object? hintsUsed = null,}) {
  return _then(TutorInitialAttempt(
kind: null == kind ? _self.kind : kind // ignore: cast_nullable_to_non_nullable
as String,value: null == value ? _self.value : value // ignore: cast_nullable_to_non_nullable
as String,reportedCorrect: freezed == reportedCorrect ? _self.reportedCorrect : reportedCorrect // ignore: cast_nullable_to_non_nullable
as bool?,hintsUsed: null == hintsUsed ? _self.hintsUsed : hintsUsed // ignore: cast_nullable_to_non_nullable
as int,
  ));
}

}


/// Adds pattern-matching-related methods to [TutorInitialAttempt].
extension TutorInitialAttemptPatterns on TutorInitialAttempt {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _TutorInitialAttempt value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _TutorInitialAttempt() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _TutorInitialAttempt value)  $default,){
final _that = this;
switch (_that) {
case _TutorInitialAttempt():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _TutorInitialAttempt value)?  $default,){
final _that = this;
switch (_that) {
case _TutorInitialAttempt() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String kind,  String value,  bool? reportedCorrect,  int hintsUsed)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _TutorInitialAttempt() when $default != null:
return $default(_that.kind,_that.value,_that.reportedCorrect,_that.hintsUsed);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String kind,  String value,  bool? reportedCorrect,  int hintsUsed)  $default,) {final _that = this;
switch (_that) {
case _TutorInitialAttempt():
return $default(_that.kind,_that.value,_that.reportedCorrect,_that.hintsUsed);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String kind,  String value,  bool? reportedCorrect,  int hintsUsed)?  $default,) {final _that = this;
switch (_that) {
case _TutorInitialAttempt() when $default != null:
return $default(_that.kind,_that.value,_that.reportedCorrect,_that.hintsUsed);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _TutorInitialAttempt implements TutorInitialAttempt {
  const _TutorInitialAttempt({required this.kind, required this.value, this.reportedCorrect, this.hintsUsed = 0});
  factory _TutorInitialAttempt.fromJson(Map<String, dynamic> json) => _$TutorInitialAttemptFromJson(json);

@override final  String kind;
@override final  String value;
@override final  bool? reportedCorrect;
@override@JsonKey() final  int hintsUsed;

/// Create a copy of TutorInitialAttempt
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$TutorInitialAttemptCopyWith<_TutorInitialAttempt> get copyWith => __$TutorInitialAttemptCopyWithImpl<_TutorInitialAttempt>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$TutorInitialAttemptToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _TutorInitialAttempt&&(identical(other.kind, kind) || other.kind == kind)&&(identical(other.value, value) || other.value == value)&&(identical(other.reportedCorrect, reportedCorrect) || other.reportedCorrect == reportedCorrect)&&(identical(other.hintsUsed, hintsUsed) || other.hintsUsed == hintsUsed));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,kind,value,reportedCorrect,hintsUsed);
}

@override
String toString() {
    return 'TutorInitialAttempt(kind: $kind, value: $value, reportedCorrect: $reportedCorrect, hintsUsed: $hintsUsed)';
}


}

/// @nodoc
abstract mixin class _$TutorInitialAttemptCopyWith<$Res> implements $TutorInitialAttemptCopyWith<$Res> {
  factory _$TutorInitialAttemptCopyWith(_TutorInitialAttempt value, $Res Function(_TutorInitialAttempt) _then) = __$TutorInitialAttemptCopyWithImpl;
@override @useResult
$Res call({
 String kind, String value, bool? reportedCorrect, int hintsUsed
});




}
/// @nodoc
class __$TutorInitialAttemptCopyWithImpl<$Res>
    implements _$TutorInitialAttemptCopyWith<$Res> {
  __$TutorInitialAttemptCopyWithImpl(this._self, this._then);

  final _TutorInitialAttempt _self;
  final $Res Function(_TutorInitialAttempt) _then;

/// Create a copy of TutorInitialAttempt
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? kind = null,Object? value = null,Object? reportedCorrect = freezed,Object? hintsUsed = null,}) {
  return _then(_TutorInitialAttempt(
kind: null == kind ? _self.kind : kind // ignore: cast_nullable_to_non_nullable
as String,value: null == value ? _self.value : value // ignore: cast_nullable_to_non_nullable
as String,reportedCorrect: freezed == reportedCorrect ? _self.reportedCorrect : reportedCorrect // ignore: cast_nullable_to_non_nullable
as bool?,hintsUsed: null == hintsUsed ? _self.hintsUsed : hintsUsed // ignore: cast_nullable_to_non_nullable
as int,
  ));
}


}


/// @nodoc
mixin _$TutorContext {

 Grade get grade; TextbookEdition get textbook; HintStrictness get hintStrictness; int get teachingPolicyVersion; TutorInitialAttempt? get initialAttempt; int get practiceHintsUsed; List<String> get weakKnowledgePointIds; List<TutorKnowledgeState> get knowledgeStates; List<ErrorCause> get recentErrorCauses;
/// Create a copy of TutorContext
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$TutorContextCopyWith<TutorContext> get copyWith => _$TutorContextCopyWithImpl<TutorContext>(this as TutorContext, _$identity);

  /// Serializes this TutorContext to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as TutorContext;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is TutorContext&&(identical(other.grade, _this.grade) || other.grade == _this.grade)&&(identical(other.textbook, _this.textbook) || other.textbook == _this.textbook)&&(identical(other.hintStrictness, _this.hintStrictness) || other.hintStrictness == _this.hintStrictness)&&(identical(other.teachingPolicyVersion, _this.teachingPolicyVersion) || other.teachingPolicyVersion == _this.teachingPolicyVersion)&&(identical(other.initialAttempt, _this.initialAttempt) || other.initialAttempt == _this.initialAttempt)&&(identical(other.practiceHintsUsed, _this.practiceHintsUsed) || other.practiceHintsUsed == _this.practiceHintsUsed)&&const DeepCollectionEquality().equals(other.weakKnowledgePointIds, _this.weakKnowledgePointIds)&&const DeepCollectionEquality().equals(other.knowledgeStates, _this.knowledgeStates)&&const DeepCollectionEquality().equals(other.recentErrorCauses, _this.recentErrorCauses));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as TutorContext;
  return Object.hash(runtimeType,_this.grade,_this.textbook,_this.hintStrictness,_this.teachingPolicyVersion,_this.initialAttempt,_this.practiceHintsUsed,const DeepCollectionEquality().hash(_this.weakKnowledgePointIds),const DeepCollectionEquality().hash(_this.knowledgeStates),const DeepCollectionEquality().hash(_this.recentErrorCauses));
}

@override
String toString() {
  final _this = this as TutorContext;
  return 'TutorContext(grade: ${_this.grade}, textbook: ${_this.textbook}, hintStrictness: ${_this.hintStrictness}, teachingPolicyVersion: ${_this.teachingPolicyVersion}, initialAttempt: ${_this.initialAttempt}, practiceHintsUsed: ${_this.practiceHintsUsed}, weakKnowledgePointIds: ${_this.weakKnowledgePointIds}, knowledgeStates: ${_this.knowledgeStates}, recentErrorCauses: ${_this.recentErrorCauses})';
}


}

/// @nodoc
abstract mixin class $TutorContextCopyWith<$Res>  {
  factory $TutorContextCopyWith(TutorContext value, $Res Function(TutorContext) _then) = _$TutorContextCopyWithImpl;
@useResult
$Res call({
 Grade grade, TextbookEdition textbook, HintStrictness hintStrictness, int teachingPolicyVersion, TutorInitialAttempt? initialAttempt, int practiceHintsUsed, List<String> weakKnowledgePointIds, List<TutorKnowledgeState> knowledgeStates, List<ErrorCause> recentErrorCauses
});


$TutorInitialAttemptCopyWith<$Res>? get initialAttempt;

}
/// @nodoc
class _$TutorContextCopyWithImpl<$Res>
    implements $TutorContextCopyWith<$Res> {
  _$TutorContextCopyWithImpl(this._self, this._then);

  final TutorContext _self;
  final $Res Function(TutorContext) _then;

/// Create a copy of TutorContext
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? grade = null,Object? textbook = null,Object? hintStrictness = null,Object? teachingPolicyVersion = null,Object? initialAttempt = freezed,Object? practiceHintsUsed = null,Object? weakKnowledgePointIds = null,Object? knowledgeStates = null,Object? recentErrorCauses = null,}) {
  return _then(TutorContext(
grade: null == grade ? _self.grade : grade // ignore: cast_nullable_to_non_nullable
as Grade,textbook: null == textbook ? _self.textbook : textbook // ignore: cast_nullable_to_non_nullable
as TextbookEdition,hintStrictness: null == hintStrictness ? _self.hintStrictness : hintStrictness // ignore: cast_nullable_to_non_nullable
as HintStrictness,teachingPolicyVersion: null == teachingPolicyVersion ? _self.teachingPolicyVersion : teachingPolicyVersion // ignore: cast_nullable_to_non_nullable
as int,initialAttempt: freezed == initialAttempt ? _self.initialAttempt : initialAttempt // ignore: cast_nullable_to_non_nullable
as TutorInitialAttempt?,practiceHintsUsed: null == practiceHintsUsed ? _self.practiceHintsUsed : practiceHintsUsed // ignore: cast_nullable_to_non_nullable
as int,weakKnowledgePointIds: null == weakKnowledgePointIds ? _self.weakKnowledgePointIds : weakKnowledgePointIds // ignore: cast_nullable_to_non_nullable
as List<String>,knowledgeStates: null == knowledgeStates ? _self.knowledgeStates : knowledgeStates // ignore: cast_nullable_to_non_nullable
as List<TutorKnowledgeState>,recentErrorCauses: null == recentErrorCauses ? _self.recentErrorCauses : recentErrorCauses // ignore: cast_nullable_to_non_nullable
as List<ErrorCause>,
  ));
}
/// Create a copy of TutorContext
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$TutorInitialAttemptCopyWith<$Res>? get initialAttempt {
    if (_self.initialAttempt == null) {
    return null;
  }

  return $TutorInitialAttemptCopyWith<$Res>(_self.initialAttempt!, (value) {
    return _then(_self.copyWith(initialAttempt: value));
  });
}
}


/// Adds pattern-matching-related methods to [TutorContext].
extension TutorContextPatterns on TutorContext {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _TutorContext value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _TutorContext() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _TutorContext value)  $default,){
final _that = this;
switch (_that) {
case _TutorContext():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _TutorContext value)?  $default,){
final _that = this;
switch (_that) {
case _TutorContext() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( Grade grade,  TextbookEdition textbook,  HintStrictness hintStrictness,  int teachingPolicyVersion,  TutorInitialAttempt? initialAttempt,  int practiceHintsUsed,  List<String> weakKnowledgePointIds,  List<TutorKnowledgeState> knowledgeStates,  List<ErrorCause> recentErrorCauses)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _TutorContext() when $default != null:
return $default(_that.grade,_that.textbook,_that.hintStrictness,_that.teachingPolicyVersion,_that.initialAttempt,_that.practiceHintsUsed,_that.weakKnowledgePointIds,_that.knowledgeStates,_that.recentErrorCauses);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( Grade grade,  TextbookEdition textbook,  HintStrictness hintStrictness,  int teachingPolicyVersion,  TutorInitialAttempt? initialAttempt,  int practiceHintsUsed,  List<String> weakKnowledgePointIds,  List<TutorKnowledgeState> knowledgeStates,  List<ErrorCause> recentErrorCauses)  $default,) {final _that = this;
switch (_that) {
case _TutorContext():
return $default(_that.grade,_that.textbook,_that.hintStrictness,_that.teachingPolicyVersion,_that.initialAttempt,_that.practiceHintsUsed,_that.weakKnowledgePointIds,_that.knowledgeStates,_that.recentErrorCauses);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( Grade grade,  TextbookEdition textbook,  HintStrictness hintStrictness,  int teachingPolicyVersion,  TutorInitialAttempt? initialAttempt,  int practiceHintsUsed,  List<String> weakKnowledgePointIds,  List<TutorKnowledgeState> knowledgeStates,  List<ErrorCause> recentErrorCauses)?  $default,) {final _that = this;
switch (_that) {
case _TutorContext() when $default != null:
return $default(_that.grade,_that.textbook,_that.hintStrictness,_that.teachingPolicyVersion,_that.initialAttempt,_that.practiceHintsUsed,_that.weakKnowledgePointIds,_that.knowledgeStates,_that.recentErrorCauses);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _TutorContext implements TutorContext {
  const _TutorContext({required this.grade, required this.textbook, required this.hintStrictness, this.teachingPolicyVersion = 0, this.initialAttempt, this.practiceHintsUsed = 0,  List<String> weakKnowledgePointIds = const <String>[],  List<TutorKnowledgeState> knowledgeStates = const <TutorKnowledgeState>[],  List<ErrorCause> recentErrorCauses = const <ErrorCause>[]}): _weakKnowledgePointIds = weakKnowledgePointIds,_knowledgeStates = knowledgeStates,_recentErrorCauses = recentErrorCauses;
  factory _TutorContext.fromJson(Map<String, dynamic> json) => _$TutorContextFromJson(json);

@override final  Grade grade;
@override final  TextbookEdition textbook;
@override final  HintStrictness hintStrictness;
@override@JsonKey() final  int teachingPolicyVersion;
@override final  TutorInitialAttempt? initialAttempt;
@override@JsonKey() final  int practiceHintsUsed;
 final  List<String> _weakKnowledgePointIds;
@override@JsonKey() List<String> get weakKnowledgePointIds {
  if (_weakKnowledgePointIds is EqualUnmodifiableListView) return _weakKnowledgePointIds;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_weakKnowledgePointIds);
}

 final  List<TutorKnowledgeState> _knowledgeStates;
@override@JsonKey() List<TutorKnowledgeState> get knowledgeStates {
  if (_knowledgeStates is EqualUnmodifiableListView) return _knowledgeStates;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_knowledgeStates);
}

 final  List<ErrorCause> _recentErrorCauses;
@override@JsonKey() List<ErrorCause> get recentErrorCauses {
  if (_recentErrorCauses is EqualUnmodifiableListView) return _recentErrorCauses;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_recentErrorCauses);
}


/// Create a copy of TutorContext
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$TutorContextCopyWith<_TutorContext> get copyWith => __$TutorContextCopyWithImpl<_TutorContext>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$TutorContextToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _TutorContext&&(identical(other.grade, grade) || other.grade == grade)&&(identical(other.textbook, textbook) || other.textbook == textbook)&&(identical(other.hintStrictness, hintStrictness) || other.hintStrictness == hintStrictness)&&(identical(other.teachingPolicyVersion, teachingPolicyVersion) || other.teachingPolicyVersion == teachingPolicyVersion)&&(identical(other.initialAttempt, initialAttempt) || other.initialAttempt == initialAttempt)&&(identical(other.practiceHintsUsed, practiceHintsUsed) || other.practiceHintsUsed == practiceHintsUsed)&&const DeepCollectionEquality().equals(other.weakKnowledgePointIds, _weakKnowledgePointIds)&&const DeepCollectionEquality().equals(other.knowledgeStates, _knowledgeStates)&&const DeepCollectionEquality().equals(other.recentErrorCauses, _recentErrorCauses));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,grade,textbook,hintStrictness,teachingPolicyVersion,initialAttempt,practiceHintsUsed,const DeepCollectionEquality().hash(_weakKnowledgePointIds),const DeepCollectionEquality().hash(_knowledgeStates),const DeepCollectionEquality().hash(_recentErrorCauses));
}

@override
String toString() {
    return 'TutorContext(grade: $grade, textbook: $textbook, hintStrictness: $hintStrictness, teachingPolicyVersion: $teachingPolicyVersion, initialAttempt: $initialAttempt, practiceHintsUsed: $practiceHintsUsed, weakKnowledgePointIds: $weakKnowledgePointIds, knowledgeStates: $knowledgeStates, recentErrorCauses: $recentErrorCauses)';
}


}

/// @nodoc
abstract mixin class _$TutorContextCopyWith<$Res> implements $TutorContextCopyWith<$Res> {
  factory _$TutorContextCopyWith(_TutorContext value, $Res Function(_TutorContext) _then) = __$TutorContextCopyWithImpl;
@override @useResult
$Res call({
 Grade grade, TextbookEdition textbook, HintStrictness hintStrictness, int teachingPolicyVersion, TutorInitialAttempt? initialAttempt, int practiceHintsUsed, List<String> weakKnowledgePointIds, List<TutorKnowledgeState> knowledgeStates, List<ErrorCause> recentErrorCauses
});


@override $TutorInitialAttemptCopyWith<$Res>? get initialAttempt;

}
/// @nodoc
class __$TutorContextCopyWithImpl<$Res>
    implements _$TutorContextCopyWith<$Res> {
  __$TutorContextCopyWithImpl(this._self, this._then);

  final _TutorContext _self;
  final $Res Function(_TutorContext) _then;

/// Create a copy of TutorContext
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? grade = null,Object? textbook = null,Object? hintStrictness = null,Object? teachingPolicyVersion = null,Object? initialAttempt = freezed,Object? practiceHintsUsed = null,Object? weakKnowledgePointIds = null,Object? knowledgeStates = null,Object? recentErrorCauses = null,}) {
  return _then(_TutorContext(
grade: null == grade ? _self.grade : grade // ignore: cast_nullable_to_non_nullable
as Grade,textbook: null == textbook ? _self.textbook : textbook // ignore: cast_nullable_to_non_nullable
as TextbookEdition,hintStrictness: null == hintStrictness ? _self.hintStrictness : hintStrictness // ignore: cast_nullable_to_non_nullable
as HintStrictness,teachingPolicyVersion: null == teachingPolicyVersion ? _self.teachingPolicyVersion : teachingPolicyVersion // ignore: cast_nullable_to_non_nullable
as int,initialAttempt: freezed == initialAttempt ? _self.initialAttempt : initialAttempt // ignore: cast_nullable_to_non_nullable
as TutorInitialAttempt?,practiceHintsUsed: null == practiceHintsUsed ? _self.practiceHintsUsed : practiceHintsUsed // ignore: cast_nullable_to_non_nullable
as int,weakKnowledgePointIds: null == weakKnowledgePointIds ? _self._weakKnowledgePointIds : weakKnowledgePointIds // ignore: cast_nullable_to_non_nullable
as List<String>,knowledgeStates: null == knowledgeStates ? _self._knowledgeStates : knowledgeStates // ignore: cast_nullable_to_non_nullable
as List<TutorKnowledgeState>,recentErrorCauses: null == recentErrorCauses ? _self._recentErrorCauses : recentErrorCauses // ignore: cast_nullable_to_non_nullable
as List<ErrorCause>,
  ));
}

/// Create a copy of TutorContext
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$TutorInitialAttemptCopyWith<$Res>? get initialAttempt {
    if (_self.initialAttempt == null) {
    return null;
  }

  return $TutorInitialAttemptCopyWith<$Res>(_self.initialAttempt!, (value) {
    return _then(_self.copyWith(initialAttempt: value));
  });
}
}

// dart format on
