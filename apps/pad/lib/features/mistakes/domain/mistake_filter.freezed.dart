// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'mistake_filter.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;
/// @nodoc
mixin _$MistakeFilter {

 MistakeStatusFilter get status; ErrorCause? get cause; String? get knowledgePointId;
/// Create a copy of MistakeFilter
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$MistakeFilterCopyWith<MistakeFilter> get copyWith => _$MistakeFilterCopyWithImpl<MistakeFilter>(this as MistakeFilter, _$identity);



@override
bool operator ==(Object other) {
  final _this = this as MistakeFilter;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is MistakeFilter&&(identical(other.status, _this.status) || other.status == _this.status)&&(identical(other.cause, _this.cause) || other.cause == _this.cause)&&(identical(other.knowledgePointId, _this.knowledgePointId) || other.knowledgePointId == _this.knowledgePointId));
}


@override
int get hashCode {
  final _this = this as MistakeFilter;
  return Object.hash(runtimeType,_this.status,_this.cause,_this.knowledgePointId);
}

@override
String toString() {
  final _this = this as MistakeFilter;
  return 'MistakeFilter(status: ${_this.status}, cause: ${_this.cause}, knowledgePointId: ${_this.knowledgePointId})';
}


}

/// @nodoc
abstract mixin class $MistakeFilterCopyWith<$Res>  {
  factory $MistakeFilterCopyWith(MistakeFilter value, $Res Function(MistakeFilter) _then) = _$MistakeFilterCopyWithImpl;
@useResult
$Res call({
 MistakeStatusFilter status, ErrorCause? cause, String? knowledgePointId
});




}
/// @nodoc
class _$MistakeFilterCopyWithImpl<$Res>
    implements $MistakeFilterCopyWith<$Res> {
  _$MistakeFilterCopyWithImpl(this._self, this._then);

  final MistakeFilter _self;
  final $Res Function(MistakeFilter) _then;

/// Create a copy of MistakeFilter
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? status = null,Object? cause = freezed,Object? knowledgePointId = freezed,}) {
  return _then(MistakeFilter(
status: null == status ? _self.status : status // ignore: cast_nullable_to_non_nullable
as MistakeStatusFilter,cause: freezed == cause ? _self.cause : cause // ignore: cast_nullable_to_non_nullable
as ErrorCause?,knowledgePointId: freezed == knowledgePointId ? _self.knowledgePointId : knowledgePointId // ignore: cast_nullable_to_non_nullable
as String?,
  ));
}

}


/// Adds pattern-matching-related methods to [MistakeFilter].
extension MistakeFilterPatterns on MistakeFilter {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _MistakeFilter value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _MistakeFilter() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _MistakeFilter value)  $default,){
final _that = this;
switch (_that) {
case _MistakeFilter():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _MistakeFilter value)?  $default,){
final _that = this;
switch (_that) {
case _MistakeFilter() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( MistakeStatusFilter status,  ErrorCause? cause,  String? knowledgePointId)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _MistakeFilter() when $default != null:
return $default(_that.status,_that.cause,_that.knowledgePointId);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( MistakeStatusFilter status,  ErrorCause? cause,  String? knowledgePointId)  $default,) {final _that = this;
switch (_that) {
case _MistakeFilter():
return $default(_that.status,_that.cause,_that.knowledgePointId);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( MistakeStatusFilter status,  ErrorCause? cause,  String? knowledgePointId)?  $default,) {final _that = this;
switch (_that) {
case _MistakeFilter() when $default != null:
return $default(_that.status,_that.cause,_that.knowledgePointId);case _:
  return null;

}
}

}

/// @nodoc


class _MistakeFilter extends MistakeFilter {
  const _MistakeFilter({this.status = MistakeStatusFilter.all, this.cause, this.knowledgePointId}): super._();
  

@override@JsonKey() final  MistakeStatusFilter status;
@override final  ErrorCause? cause;
@override final  String? knowledgePointId;

/// Create a copy of MistakeFilter
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$MistakeFilterCopyWith<_MistakeFilter> get copyWith => __$MistakeFilterCopyWithImpl<_MistakeFilter>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _MistakeFilter&&(identical(other.status, status) || other.status == status)&&(identical(other.cause, cause) || other.cause == cause)&&(identical(other.knowledgePointId, knowledgePointId) || other.knowledgePointId == knowledgePointId));
}


@override
int get hashCode {
    return Object.hash(runtimeType,status,cause,knowledgePointId);
}

@override
String toString() {
    return 'MistakeFilter(status: $status, cause: $cause, knowledgePointId: $knowledgePointId)';
}


}

/// @nodoc
abstract mixin class _$MistakeFilterCopyWith<$Res> implements $MistakeFilterCopyWith<$Res> {
  factory _$MistakeFilterCopyWith(_MistakeFilter value, $Res Function(_MistakeFilter) _then) = __$MistakeFilterCopyWithImpl;
@override @useResult
$Res call({
 MistakeStatusFilter status, ErrorCause? cause, String? knowledgePointId
});




}
/// @nodoc
class __$MistakeFilterCopyWithImpl<$Res>
    implements _$MistakeFilterCopyWith<$Res> {
  __$MistakeFilterCopyWithImpl(this._self, this._then);

  final _MistakeFilter _self;
  final $Res Function(_MistakeFilter) _then;

/// Create a copy of MistakeFilter
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? status = null,Object? cause = freezed,Object? knowledgePointId = freezed,}) {
  return _then(_MistakeFilter(
status: null == status ? _self.status : status // ignore: cast_nullable_to_non_nullable
as MistakeStatusFilter,cause: freezed == cause ? _self.cause : cause // ignore: cast_nullable_to_non_nullable
as ErrorCause?,knowledgePointId: freezed == knowledgePointId ? _self.knowledgePointId : knowledgePointId // ignore: cast_nullable_to_non_nullable
as String?,
  ));
}


}

// dart format on
