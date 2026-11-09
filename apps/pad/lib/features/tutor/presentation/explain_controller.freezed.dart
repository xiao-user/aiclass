// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'explain_controller.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;
/// @nodoc
mixin _$ExplainViewState {

/// 到现在收到的拍，一拍一拍追加；页面按自己的节奏播，生成快慢不影响匀速。
 List<BeatBlock> get beats;/// 请求发出了，还没收完。
 bool get streaming;/// 整块板收完了。
 bool get complete;/// 网关正在做什么（"正在备课板书…"），收到第一拍后清空。
 String? get statusText;/// 没有可用解法时网关给的一句话。
 String? get notice; AppException? get error;
/// Create a copy of ExplainViewState
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$ExplainViewStateCopyWith<ExplainViewState> get copyWith => _$ExplainViewStateCopyWithImpl<ExplainViewState>(this as ExplainViewState, _$identity);



@override
bool operator ==(Object other) {
  final _this = this as ExplainViewState;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is ExplainViewState&&const DeepCollectionEquality().equals(other.beats, _this.beats)&&(identical(other.streaming, _this.streaming) || other.streaming == _this.streaming)&&(identical(other.complete, _this.complete) || other.complete == _this.complete)&&(identical(other.statusText, _this.statusText) || other.statusText == _this.statusText)&&(identical(other.notice, _this.notice) || other.notice == _this.notice)&&(identical(other.error, _this.error) || other.error == _this.error));
}


@override
int get hashCode {
  final _this = this as ExplainViewState;
  return Object.hash(runtimeType,const DeepCollectionEquality().hash(_this.beats),_this.streaming,_this.complete,_this.statusText,_this.notice,_this.error);
}

@override
String toString() {
  final _this = this as ExplainViewState;
  return 'ExplainViewState(beats: ${_this.beats}, streaming: ${_this.streaming}, complete: ${_this.complete}, statusText: ${_this.statusText}, notice: ${_this.notice}, error: ${_this.error})';
}


}

/// @nodoc
abstract mixin class $ExplainViewStateCopyWith<$Res>  {
  factory $ExplainViewStateCopyWith(ExplainViewState value, $Res Function(ExplainViewState) _then) = _$ExplainViewStateCopyWithImpl;
@useResult
$Res call({
 List<BeatBlock> beats, bool streaming, bool complete, String? statusText, String? notice, AppException? error
});




}
/// @nodoc
class _$ExplainViewStateCopyWithImpl<$Res>
    implements $ExplainViewStateCopyWith<$Res> {
  _$ExplainViewStateCopyWithImpl(this._self, this._then);

  final ExplainViewState _self;
  final $Res Function(ExplainViewState) _then;

/// Create a copy of ExplainViewState
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? beats = null,Object? streaming = null,Object? complete = null,Object? statusText = freezed,Object? notice = freezed,Object? error = freezed,}) {
  return _then(ExplainViewState(
beats: null == beats ? _self.beats : beats // ignore: cast_nullable_to_non_nullable
as List<BeatBlock>,streaming: null == streaming ? _self.streaming : streaming // ignore: cast_nullable_to_non_nullable
as bool,complete: null == complete ? _self.complete : complete // ignore: cast_nullable_to_non_nullable
as bool,statusText: freezed == statusText ? _self.statusText : statusText // ignore: cast_nullable_to_non_nullable
as String?,notice: freezed == notice ? _self.notice : notice // ignore: cast_nullable_to_non_nullable
as String?,error: freezed == error ? _self.error : error // ignore: cast_nullable_to_non_nullable
as AppException?,
  ));
}

}


/// Adds pattern-matching-related methods to [ExplainViewState].
extension ExplainViewStatePatterns on ExplainViewState {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _ExplainViewState value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _ExplainViewState() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _ExplainViewState value)  $default,){
final _that = this;
switch (_that) {
case _ExplainViewState():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _ExplainViewState value)?  $default,){
final _that = this;
switch (_that) {
case _ExplainViewState() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( List<BeatBlock> beats,  bool streaming,  bool complete,  String? statusText,  String? notice,  AppException? error)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _ExplainViewState() when $default != null:
return $default(_that.beats,_that.streaming,_that.complete,_that.statusText,_that.notice,_that.error);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( List<BeatBlock> beats,  bool streaming,  bool complete,  String? statusText,  String? notice,  AppException? error)  $default,) {final _that = this;
switch (_that) {
case _ExplainViewState():
return $default(_that.beats,_that.streaming,_that.complete,_that.statusText,_that.notice,_that.error);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( List<BeatBlock> beats,  bool streaming,  bool complete,  String? statusText,  String? notice,  AppException? error)?  $default,) {final _that = this;
switch (_that) {
case _ExplainViewState() when $default != null:
return $default(_that.beats,_that.streaming,_that.complete,_that.statusText,_that.notice,_that.error);case _:
  return null;

}
}

}

/// @nodoc


class _ExplainViewState implements ExplainViewState {
  const _ExplainViewState({ List<BeatBlock> beats = const <BeatBlock>[], this.streaming = true, this.complete = false, this.statusText, this.notice, this.error}): _beats = beats;
  

/// 到现在收到的拍，一拍一拍追加；页面按自己的节奏播，生成快慢不影响匀速。
 final  List<BeatBlock> _beats;
/// 到现在收到的拍，一拍一拍追加；页面按自己的节奏播，生成快慢不影响匀速。
@override@JsonKey() List<BeatBlock> get beats {
  if (_beats is EqualUnmodifiableListView) return _beats;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_beats);
}

/// 请求发出了，还没收完。
@override@JsonKey() final  bool streaming;
/// 整块板收完了。
@override@JsonKey() final  bool complete;
/// 网关正在做什么（"正在备课板书…"），收到第一拍后清空。
@override final  String? statusText;
/// 没有可用解法时网关给的一句话。
@override final  String? notice;
@override final  AppException? error;

/// Create a copy of ExplainViewState
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$ExplainViewStateCopyWith<_ExplainViewState> get copyWith => __$ExplainViewStateCopyWithImpl<_ExplainViewState>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _ExplainViewState&&const DeepCollectionEquality().equals(other.beats, _beats)&&(identical(other.streaming, streaming) || other.streaming == streaming)&&(identical(other.complete, complete) || other.complete == complete)&&(identical(other.statusText, statusText) || other.statusText == statusText)&&(identical(other.notice, notice) || other.notice == notice)&&(identical(other.error, error) || other.error == error));
}


@override
int get hashCode {
    return Object.hash(runtimeType,const DeepCollectionEquality().hash(_beats),streaming,complete,statusText,notice,error);
}

@override
String toString() {
    return 'ExplainViewState(beats: $beats, streaming: $streaming, complete: $complete, statusText: $statusText, notice: $notice, error: $error)';
}


}

/// @nodoc
abstract mixin class _$ExplainViewStateCopyWith<$Res> implements $ExplainViewStateCopyWith<$Res> {
  factory _$ExplainViewStateCopyWith(_ExplainViewState value, $Res Function(_ExplainViewState) _then) = __$ExplainViewStateCopyWithImpl;
@override @useResult
$Res call({
 List<BeatBlock> beats, bool streaming, bool complete, String? statusText, String? notice, AppException? error
});




}
/// @nodoc
class __$ExplainViewStateCopyWithImpl<$Res>
    implements _$ExplainViewStateCopyWith<$Res> {
  __$ExplainViewStateCopyWithImpl(this._self, this._then);

  final _ExplainViewState _self;
  final $Res Function(_ExplainViewState) _then;

/// Create a copy of ExplainViewState
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? beats = null,Object? streaming = null,Object? complete = null,Object? statusText = freezed,Object? notice = freezed,Object? error = freezed,}) {
  return _then(_ExplainViewState(
beats: null == beats ? _self._beats : beats // ignore: cast_nullable_to_non_nullable
as List<BeatBlock>,streaming: null == streaming ? _self.streaming : streaming // ignore: cast_nullable_to_non_nullable
as bool,complete: null == complete ? _self.complete : complete // ignore: cast_nullable_to_non_nullable
as bool,statusText: freezed == statusText ? _self.statusText : statusText // ignore: cast_nullable_to_non_nullable
as String?,notice: freezed == notice ? _self.notice : notice // ignore: cast_nullable_to_non_nullable
as String?,error: freezed == error ? _self.error : error // ignore: cast_nullable_to_non_nullable
as AppException?,
  ));
}


}

// dart format on
