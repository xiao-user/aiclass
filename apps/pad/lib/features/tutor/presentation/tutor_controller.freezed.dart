// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'tutor_controller.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;
/// @nodoc
mixin _$TutorViewState {

 TutorSession? get session; bool get loading;/// 已发出请求、这一轮回复还没结束。
 bool get responding;/// AI 正在做什么（"正在看题…"），收到第一块内容后清空。
 String? get statusText; List<TutorActivity> get activities; AppException? get error;/// 用于「重试」。
 StudentInput? get lastInput;/// 学生 3 分钟没有操作时的轻提示。
 bool get idleNudge;/// 讲题结束时是否加入了错题本。
 bool? get recordedMistake;/// 恢复会话时，上次的回复没有完整收到，界面提供「重试」。
 bool get resumeInterrupted;
/// Create a copy of TutorViewState
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$TutorViewStateCopyWith<TutorViewState> get copyWith => _$TutorViewStateCopyWithImpl<TutorViewState>(this as TutorViewState, _$identity);



@override
bool operator ==(Object other) {
  final _this = this as TutorViewState;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is TutorViewState&&(identical(other.session, _this.session) || other.session == _this.session)&&(identical(other.loading, _this.loading) || other.loading == _this.loading)&&(identical(other.responding, _this.responding) || other.responding == _this.responding)&&(identical(other.statusText, _this.statusText) || other.statusText == _this.statusText)&&const DeepCollectionEquality().equals(other.activities, _this.activities)&&(identical(other.error, _this.error) || other.error == _this.error)&&(identical(other.lastInput, _this.lastInput) || other.lastInput == _this.lastInput)&&(identical(other.idleNudge, _this.idleNudge) || other.idleNudge == _this.idleNudge)&&(identical(other.recordedMistake, _this.recordedMistake) || other.recordedMistake == _this.recordedMistake)&&(identical(other.resumeInterrupted, _this.resumeInterrupted) || other.resumeInterrupted == _this.resumeInterrupted));
}


@override
int get hashCode {
  final _this = this as TutorViewState;
  return Object.hash(runtimeType,_this.session,_this.loading,_this.responding,_this.statusText,const DeepCollectionEquality().hash(_this.activities),_this.error,_this.lastInput,_this.idleNudge,_this.recordedMistake,_this.resumeInterrupted);
}

@override
String toString() {
  final _this = this as TutorViewState;
  return 'TutorViewState(session: ${_this.session}, loading: ${_this.loading}, responding: ${_this.responding}, statusText: ${_this.statusText}, activities: ${_this.activities}, error: ${_this.error}, lastInput: ${_this.lastInput}, idleNudge: ${_this.idleNudge}, recordedMistake: ${_this.recordedMistake}, resumeInterrupted: ${_this.resumeInterrupted})';
}


}

/// @nodoc
abstract mixin class $TutorViewStateCopyWith<$Res>  {
  factory $TutorViewStateCopyWith(TutorViewState value, $Res Function(TutorViewState) _then) = _$TutorViewStateCopyWithImpl;
@useResult
$Res call({
 TutorSession? session, bool loading, bool responding, String? statusText, List<TutorActivity> activities, AppException? error, StudentInput? lastInput, bool idleNudge, bool? recordedMistake, bool resumeInterrupted
});


$TutorSessionCopyWith<$Res>? get session;$StudentInputCopyWith<$Res>? get lastInput;

}
/// @nodoc
class _$TutorViewStateCopyWithImpl<$Res>
    implements $TutorViewStateCopyWith<$Res> {
  _$TutorViewStateCopyWithImpl(this._self, this._then);

  final TutorViewState _self;
  final $Res Function(TutorViewState) _then;

/// Create a copy of TutorViewState
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? session = freezed,Object? loading = null,Object? responding = null,Object? statusText = freezed,Object? activities = null,Object? error = freezed,Object? lastInput = freezed,Object? idleNudge = null,Object? recordedMistake = freezed,Object? resumeInterrupted = null,}) {
  return _then(TutorViewState(
session: freezed == session ? _self.session : session // ignore: cast_nullable_to_non_nullable
as TutorSession?,loading: null == loading ? _self.loading : loading // ignore: cast_nullable_to_non_nullable
as bool,responding: null == responding ? _self.responding : responding // ignore: cast_nullable_to_non_nullable
as bool,statusText: freezed == statusText ? _self.statusText : statusText // ignore: cast_nullable_to_non_nullable
as String?,activities: null == activities ? _self.activities : activities // ignore: cast_nullable_to_non_nullable
as List<TutorActivity>,error: freezed == error ? _self.error : error // ignore: cast_nullable_to_non_nullable
as AppException?,lastInput: freezed == lastInput ? _self.lastInput : lastInput // ignore: cast_nullable_to_non_nullable
as StudentInput?,idleNudge: null == idleNudge ? _self.idleNudge : idleNudge // ignore: cast_nullable_to_non_nullable
as bool,recordedMistake: freezed == recordedMistake ? _self.recordedMistake : recordedMistake // ignore: cast_nullable_to_non_nullable
as bool?,resumeInterrupted: null == resumeInterrupted ? _self.resumeInterrupted : resumeInterrupted // ignore: cast_nullable_to_non_nullable
as bool,
  ));
}
/// Create a copy of TutorViewState
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$TutorSessionCopyWith<$Res>? get session {
    if (_self.session == null) {
    return null;
  }

  return $TutorSessionCopyWith<$Res>(_self.session!, (value) {
    return _then(_self.copyWith(session: value));
  });
}/// Create a copy of TutorViewState
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$StudentInputCopyWith<$Res>? get lastInput {
    if (_self.lastInput == null) {
    return null;
  }

  return $StudentInputCopyWith<$Res>(_self.lastInput!, (value) {
    return _then(_self.copyWith(lastInput: value));
  });
}
}


/// Adds pattern-matching-related methods to [TutorViewState].
extension TutorViewStatePatterns on TutorViewState {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _TutorViewState value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _TutorViewState() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _TutorViewState value)  $default,){
final _that = this;
switch (_that) {
case _TutorViewState():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _TutorViewState value)?  $default,){
final _that = this;
switch (_that) {
case _TutorViewState() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( TutorSession? session,  bool loading,  bool responding,  String? statusText,  List<TutorActivity> activities,  AppException? error,  StudentInput? lastInput,  bool idleNudge,  bool? recordedMistake,  bool resumeInterrupted)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _TutorViewState() when $default != null:
return $default(_that.session,_that.loading,_that.responding,_that.statusText,_that.activities,_that.error,_that.lastInput,_that.idleNudge,_that.recordedMistake,_that.resumeInterrupted);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( TutorSession? session,  bool loading,  bool responding,  String? statusText,  List<TutorActivity> activities,  AppException? error,  StudentInput? lastInput,  bool idleNudge,  bool? recordedMistake,  bool resumeInterrupted)  $default,) {final _that = this;
switch (_that) {
case _TutorViewState():
return $default(_that.session,_that.loading,_that.responding,_that.statusText,_that.activities,_that.error,_that.lastInput,_that.idleNudge,_that.recordedMistake,_that.resumeInterrupted);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( TutorSession? session,  bool loading,  bool responding,  String? statusText,  List<TutorActivity> activities,  AppException? error,  StudentInput? lastInput,  bool idleNudge,  bool? recordedMistake,  bool resumeInterrupted)?  $default,) {final _that = this;
switch (_that) {
case _TutorViewState() when $default != null:
return $default(_that.session,_that.loading,_that.responding,_that.statusText,_that.activities,_that.error,_that.lastInput,_that.idleNudge,_that.recordedMistake,_that.resumeInterrupted);case _:
  return null;

}
}

}

/// @nodoc


class _TutorViewState implements TutorViewState {
  const _TutorViewState({this.session, this.loading = true, this.responding = false, this.statusText,  List<TutorActivity> activities = const <TutorActivity>[], this.error, this.lastInput, this.idleNudge = false, this.recordedMistake, this.resumeInterrupted = false}): _activities = activities;
  

@override final  TutorSession? session;
@override@JsonKey() final  bool loading;
/// 已发出请求、这一轮回复还没结束。
@override@JsonKey() final  bool responding;
/// AI 正在做什么（"正在看题…"），收到第一块内容后清空。
@override final  String? statusText;
 final  List<TutorActivity> _activities;
@override@JsonKey() List<TutorActivity> get activities {
  if (_activities is EqualUnmodifiableListView) return _activities;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_activities);
}

@override final  AppException? error;
/// 用于「重试」。
@override final  StudentInput? lastInput;
/// 学生 3 分钟没有操作时的轻提示。
@override@JsonKey() final  bool idleNudge;
/// 讲题结束时是否加入了错题本。
@override final  bool? recordedMistake;
/// 恢复会话时，上次的回复没有完整收到，界面提供「重试」。
@override@JsonKey() final  bool resumeInterrupted;

/// Create a copy of TutorViewState
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$TutorViewStateCopyWith<_TutorViewState> get copyWith => __$TutorViewStateCopyWithImpl<_TutorViewState>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _TutorViewState&&(identical(other.session, session) || other.session == session)&&(identical(other.loading, loading) || other.loading == loading)&&(identical(other.responding, responding) || other.responding == responding)&&(identical(other.statusText, statusText) || other.statusText == statusText)&&const DeepCollectionEquality().equals(other.activities, _activities)&&(identical(other.error, error) || other.error == error)&&(identical(other.lastInput, lastInput) || other.lastInput == lastInput)&&(identical(other.idleNudge, idleNudge) || other.idleNudge == idleNudge)&&(identical(other.recordedMistake, recordedMistake) || other.recordedMistake == recordedMistake)&&(identical(other.resumeInterrupted, resumeInterrupted) || other.resumeInterrupted == resumeInterrupted));
}


@override
int get hashCode {
    return Object.hash(runtimeType,session,loading,responding,statusText,const DeepCollectionEquality().hash(_activities),error,lastInput,idleNudge,recordedMistake,resumeInterrupted);
}

@override
String toString() {
    return 'TutorViewState(session: $session, loading: $loading, responding: $responding, statusText: $statusText, activities: $activities, error: $error, lastInput: $lastInput, idleNudge: $idleNudge, recordedMistake: $recordedMistake, resumeInterrupted: $resumeInterrupted)';
}


}

/// @nodoc
abstract mixin class _$TutorViewStateCopyWith<$Res> implements $TutorViewStateCopyWith<$Res> {
  factory _$TutorViewStateCopyWith(_TutorViewState value, $Res Function(_TutorViewState) _then) = __$TutorViewStateCopyWithImpl;
@override @useResult
$Res call({
 TutorSession? session, bool loading, bool responding, String? statusText, List<TutorActivity> activities, AppException? error, StudentInput? lastInput, bool idleNudge, bool? recordedMistake, bool resumeInterrupted
});


@override $TutorSessionCopyWith<$Res>? get session;@override $StudentInputCopyWith<$Res>? get lastInput;

}
/// @nodoc
class __$TutorViewStateCopyWithImpl<$Res>
    implements _$TutorViewStateCopyWith<$Res> {
  __$TutorViewStateCopyWithImpl(this._self, this._then);

  final _TutorViewState _self;
  final $Res Function(_TutorViewState) _then;

/// Create a copy of TutorViewState
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? session = freezed,Object? loading = null,Object? responding = null,Object? statusText = freezed,Object? activities = null,Object? error = freezed,Object? lastInput = freezed,Object? idleNudge = null,Object? recordedMistake = freezed,Object? resumeInterrupted = null,}) {
  return _then(_TutorViewState(
session: freezed == session ? _self.session : session // ignore: cast_nullable_to_non_nullable
as TutorSession?,loading: null == loading ? _self.loading : loading // ignore: cast_nullable_to_non_nullable
as bool,responding: null == responding ? _self.responding : responding // ignore: cast_nullable_to_non_nullable
as bool,statusText: freezed == statusText ? _self.statusText : statusText // ignore: cast_nullable_to_non_nullable
as String?,activities: null == activities ? _self._activities : activities // ignore: cast_nullable_to_non_nullable
as List<TutorActivity>,error: freezed == error ? _self.error : error // ignore: cast_nullable_to_non_nullable
as AppException?,lastInput: freezed == lastInput ? _self.lastInput : lastInput // ignore: cast_nullable_to_non_nullable
as StudentInput?,idleNudge: null == idleNudge ? _self.idleNudge : idleNudge // ignore: cast_nullable_to_non_nullable
as bool,recordedMistake: freezed == recordedMistake ? _self.recordedMistake : recordedMistake // ignore: cast_nullable_to_non_nullable
as bool?,resumeInterrupted: null == resumeInterrupted ? _self.resumeInterrupted : resumeInterrupted // ignore: cast_nullable_to_non_nullable
as bool,
  ));
}

/// Create a copy of TutorViewState
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$TutorSessionCopyWith<$Res>? get session {
    if (_self.session == null) {
    return null;
  }

  return $TutorSessionCopyWith<$Res>(_self.session!, (value) {
    return _then(_self.copyWith(session: value));
  });
}/// Create a copy of TutorViewState
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$StudentInputCopyWith<$Res>? get lastInput {
    if (_self.lastInput == null) {
    return null;
  }

  return $StudentInputCopyWith<$Res>(_self.lastInput!, (value) {
    return _then(_self.copyWith(lastInput: value));
  });
}
}

// dart format on
