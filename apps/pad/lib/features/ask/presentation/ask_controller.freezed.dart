// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'ask_controller.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;
/// @nodoc
mixin _$AskViewState {

 TutorSession? get session;/// 正在取学情、还没开始（第一轮回复之前）。
 bool get loading;/// 已发出请求、这一轮回复还没结束。
 bool get responding;/// AI 正在做什么（"想想怎么讲"），收到第一块内容后清空。
 String? get statusText; List<TutorActivity> get activities; AppException? get error;/// 用于「重试」。
 StudentInput? get lastInput;
/// Create a copy of AskViewState
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$AskViewStateCopyWith<AskViewState> get copyWith => _$AskViewStateCopyWithImpl<AskViewState>(this as AskViewState, _$identity);



@override
bool operator ==(Object other) {
  final _this = this as AskViewState;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is AskViewState&&(identical(other.session, _this.session) || other.session == _this.session)&&(identical(other.loading, _this.loading) || other.loading == _this.loading)&&(identical(other.responding, _this.responding) || other.responding == _this.responding)&&(identical(other.statusText, _this.statusText) || other.statusText == _this.statusText)&&const DeepCollectionEquality().equals(other.activities, _this.activities)&&(identical(other.error, _this.error) || other.error == _this.error)&&(identical(other.lastInput, _this.lastInput) || other.lastInput == _this.lastInput));
}


@override
int get hashCode {
  final _this = this as AskViewState;
  return Object.hash(runtimeType,_this.session,_this.loading,_this.responding,_this.statusText,const DeepCollectionEquality().hash(_this.activities),_this.error,_this.lastInput);
}

@override
String toString() {
  final _this = this as AskViewState;
  return 'AskViewState(session: ${_this.session}, loading: ${_this.loading}, responding: ${_this.responding}, statusText: ${_this.statusText}, activities: ${_this.activities}, error: ${_this.error}, lastInput: ${_this.lastInput})';
}


}

/// @nodoc
abstract mixin class $AskViewStateCopyWith<$Res>  {
  factory $AskViewStateCopyWith(AskViewState value, $Res Function(AskViewState) _then) = _$AskViewStateCopyWithImpl;
@useResult
$Res call({
 TutorSession? session, bool loading, bool responding, String? statusText, List<TutorActivity> activities, AppException? error, StudentInput? lastInput
});


$TutorSessionCopyWith<$Res>? get session;$StudentInputCopyWith<$Res>? get lastInput;

}
/// @nodoc
class _$AskViewStateCopyWithImpl<$Res>
    implements $AskViewStateCopyWith<$Res> {
  _$AskViewStateCopyWithImpl(this._self, this._then);

  final AskViewState _self;
  final $Res Function(AskViewState) _then;

/// Create a copy of AskViewState
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? session = freezed,Object? loading = null,Object? responding = null,Object? statusText = freezed,Object? activities = null,Object? error = freezed,Object? lastInput = freezed,}) {
  return _then(AskViewState(
session: freezed == session ? _self.session : session // ignore: cast_nullable_to_non_nullable
as TutorSession?,loading: null == loading ? _self.loading : loading // ignore: cast_nullable_to_non_nullable
as bool,responding: null == responding ? _self.responding : responding // ignore: cast_nullable_to_non_nullable
as bool,statusText: freezed == statusText ? _self.statusText : statusText // ignore: cast_nullable_to_non_nullable
as String?,activities: null == activities ? _self.activities : activities // ignore: cast_nullable_to_non_nullable
as List<TutorActivity>,error: freezed == error ? _self.error : error // ignore: cast_nullable_to_non_nullable
as AppException?,lastInput: freezed == lastInput ? _self.lastInput : lastInput // ignore: cast_nullable_to_non_nullable
as StudentInput?,
  ));
}
/// Create a copy of AskViewState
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
}/// Create a copy of AskViewState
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


/// Adds pattern-matching-related methods to [AskViewState].
extension AskViewStatePatterns on AskViewState {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _AskViewState value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _AskViewState() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _AskViewState value)  $default,){
final _that = this;
switch (_that) {
case _AskViewState():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _AskViewState value)?  $default,){
final _that = this;
switch (_that) {
case _AskViewState() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( TutorSession? session,  bool loading,  bool responding,  String? statusText,  List<TutorActivity> activities,  AppException? error,  StudentInput? lastInput)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _AskViewState() when $default != null:
return $default(_that.session,_that.loading,_that.responding,_that.statusText,_that.activities,_that.error,_that.lastInput);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( TutorSession? session,  bool loading,  bool responding,  String? statusText,  List<TutorActivity> activities,  AppException? error,  StudentInput? lastInput)  $default,) {final _that = this;
switch (_that) {
case _AskViewState():
return $default(_that.session,_that.loading,_that.responding,_that.statusText,_that.activities,_that.error,_that.lastInput);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( TutorSession? session,  bool loading,  bool responding,  String? statusText,  List<TutorActivity> activities,  AppException? error,  StudentInput? lastInput)?  $default,) {final _that = this;
switch (_that) {
case _AskViewState() when $default != null:
return $default(_that.session,_that.loading,_that.responding,_that.statusText,_that.activities,_that.error,_that.lastInput);case _:
  return null;

}
}

}

/// @nodoc


class _AskViewState implements AskViewState {
  const _AskViewState({this.session, this.loading = true, this.responding = false, this.statusText,  List<TutorActivity> activities = const <TutorActivity>[], this.error, this.lastInput}): _activities = activities;
  

@override final  TutorSession? session;
/// 正在取学情、还没开始（第一轮回复之前）。
@override@JsonKey() final  bool loading;
/// 已发出请求、这一轮回复还没结束。
@override@JsonKey() final  bool responding;
/// AI 正在做什么（"想想怎么讲"），收到第一块内容后清空。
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

/// Create a copy of AskViewState
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$AskViewStateCopyWith<_AskViewState> get copyWith => __$AskViewStateCopyWithImpl<_AskViewState>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _AskViewState&&(identical(other.session, session) || other.session == session)&&(identical(other.loading, loading) || other.loading == loading)&&(identical(other.responding, responding) || other.responding == responding)&&(identical(other.statusText, statusText) || other.statusText == statusText)&&const DeepCollectionEquality().equals(other.activities, _activities)&&(identical(other.error, error) || other.error == error)&&(identical(other.lastInput, lastInput) || other.lastInput == lastInput));
}


@override
int get hashCode {
    return Object.hash(runtimeType,session,loading,responding,statusText,const DeepCollectionEquality().hash(_activities),error,lastInput);
}

@override
String toString() {
    return 'AskViewState(session: $session, loading: $loading, responding: $responding, statusText: $statusText, activities: $activities, error: $error, lastInput: $lastInput)';
}


}

/// @nodoc
abstract mixin class _$AskViewStateCopyWith<$Res> implements $AskViewStateCopyWith<$Res> {
  factory _$AskViewStateCopyWith(_AskViewState value, $Res Function(_AskViewState) _then) = __$AskViewStateCopyWithImpl;
@override @useResult
$Res call({
 TutorSession? session, bool loading, bool responding, String? statusText, List<TutorActivity> activities, AppException? error, StudentInput? lastInput
});


@override $TutorSessionCopyWith<$Res>? get session;@override $StudentInputCopyWith<$Res>? get lastInput;

}
/// @nodoc
class __$AskViewStateCopyWithImpl<$Res>
    implements _$AskViewStateCopyWith<$Res> {
  __$AskViewStateCopyWithImpl(this._self, this._then);

  final _AskViewState _self;
  final $Res Function(_AskViewState) _then;

/// Create a copy of AskViewState
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? session = freezed,Object? loading = null,Object? responding = null,Object? statusText = freezed,Object? activities = null,Object? error = freezed,Object? lastInput = freezed,}) {
  return _then(_AskViewState(
session: freezed == session ? _self.session : session // ignore: cast_nullable_to_non_nullable
as TutorSession?,loading: null == loading ? _self.loading : loading // ignore: cast_nullable_to_non_nullable
as bool,responding: null == responding ? _self.responding : responding // ignore: cast_nullable_to_non_nullable
as bool,statusText: freezed == statusText ? _self.statusText : statusText // ignore: cast_nullable_to_non_nullable
as String?,activities: null == activities ? _self._activities : activities // ignore: cast_nullable_to_non_nullable
as List<TutorActivity>,error: freezed == error ? _self.error : error // ignore: cast_nullable_to_non_nullable
as AppException?,lastInput: freezed == lastInput ? _self.lastInput : lastInput // ignore: cast_nullable_to_non_nullable
as StudentInput?,
  ));
}

/// Create a copy of AskViewState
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
}/// Create a copy of AskViewState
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
