// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'kp_mastery.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;

/// @nodoc
mixin _$KpMastery {

 String get kpId;/// 能力值 θ（对数几率）。掌握度 = σ(θ)。
 double get theta;/// 证据量：有效作答的次数（带权）。
 double get n; DateTime? get lastAt;/// 最近几次是否答对（最新的在后面，最多保留 5 个）：判断"卡点"用。
 List<bool> get recent;/// 达到"有把握"之后的知识点级间隔复习（规则同错题复习，[ReviewScheduler]）。
 ReviewState? get review;/// 通过了间隔复习最后一级（30 天）的时间；有它才算"已掌握"。
 DateTime? get masteredAt;
/// Create a copy of KpMastery
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$KpMasteryCopyWith<KpMastery> get copyWith => _$KpMasteryCopyWithImpl<KpMastery>(this as KpMastery, _$identity);

  /// Serializes this KpMastery to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as KpMastery;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is KpMastery&&(identical(other.kpId, _this.kpId) || other.kpId == _this.kpId)&&(identical(other.theta, _this.theta) || other.theta == _this.theta)&&(identical(other.n, _this.n) || other.n == _this.n)&&(identical(other.lastAt, _this.lastAt) || other.lastAt == _this.lastAt)&&const DeepCollectionEquality().equals(other.recent, _this.recent)&&(identical(other.review, _this.review) || other.review == _this.review)&&(identical(other.masteredAt, _this.masteredAt) || other.masteredAt == _this.masteredAt));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as KpMastery;
  return Object.hash(runtimeType,_this.kpId,_this.theta,_this.n,_this.lastAt,const DeepCollectionEquality().hash(_this.recent),_this.review,_this.masteredAt);
}

@override
String toString() {
  final _this = this as KpMastery;
  return 'KpMastery(kpId: ${_this.kpId}, theta: ${_this.theta}, n: ${_this.n}, lastAt: ${_this.lastAt}, recent: ${_this.recent}, review: ${_this.review}, masteredAt: ${_this.masteredAt})';
}


}

/// @nodoc
abstract mixin class $KpMasteryCopyWith<$Res>  {
  factory $KpMasteryCopyWith(KpMastery value, $Res Function(KpMastery) _then) = _$KpMasteryCopyWithImpl;
@useResult
$Res call({
 String kpId, double theta, double n, DateTime? lastAt, List<bool> recent, ReviewState? review, DateTime? masteredAt
});


$ReviewStateCopyWith<$Res>? get review;

}
/// @nodoc
class _$KpMasteryCopyWithImpl<$Res>
    implements $KpMasteryCopyWith<$Res> {
  _$KpMasteryCopyWithImpl(this._self, this._then);

  final KpMastery _self;
  final $Res Function(KpMastery) _then;

/// Create a copy of KpMastery
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? kpId = null,Object? theta = null,Object? n = null,Object? lastAt = freezed,Object? recent = null,Object? review = freezed,Object? masteredAt = freezed,}) {
  return _then(KpMastery(
kpId: null == kpId ? _self.kpId : kpId // ignore: cast_nullable_to_non_nullable
as String,theta: null == theta ? _self.theta : theta // ignore: cast_nullable_to_non_nullable
as double,n: null == n ? _self.n : n // ignore: cast_nullable_to_non_nullable
as double,lastAt: freezed == lastAt ? _self.lastAt : lastAt // ignore: cast_nullable_to_non_nullable
as DateTime?,recent: null == recent ? _self.recent : recent // ignore: cast_nullable_to_non_nullable
as List<bool>,review: freezed == review ? _self.review : review // ignore: cast_nullable_to_non_nullable
as ReviewState?,masteredAt: freezed == masteredAt ? _self.masteredAt : masteredAt // ignore: cast_nullable_to_non_nullable
as DateTime?,
  ));
}
/// Create a copy of KpMastery
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$ReviewStateCopyWith<$Res>? get review {
    if (_self.review == null) {
    return null;
  }

  return $ReviewStateCopyWith<$Res>(_self.review!, (value) {
    return _then(_self.copyWith(review: value));
  });
}
}


/// Adds pattern-matching-related methods to [KpMastery].
extension KpMasteryPatterns on KpMastery {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _KpMastery value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _KpMastery() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _KpMastery value)  $default,){
final _that = this;
switch (_that) {
case _KpMastery():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _KpMastery value)?  $default,){
final _that = this;
switch (_that) {
case _KpMastery() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String kpId,  double theta,  double n,  DateTime? lastAt,  List<bool> recent,  ReviewState? review,  DateTime? masteredAt)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _KpMastery() when $default != null:
return $default(_that.kpId,_that.theta,_that.n,_that.lastAt,_that.recent,_that.review,_that.masteredAt);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String kpId,  double theta,  double n,  DateTime? lastAt,  List<bool> recent,  ReviewState? review,  DateTime? masteredAt)  $default,) {final _that = this;
switch (_that) {
case _KpMastery():
return $default(_that.kpId,_that.theta,_that.n,_that.lastAt,_that.recent,_that.review,_that.masteredAt);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String kpId,  double theta,  double n,  DateTime? lastAt,  List<bool> recent,  ReviewState? review,  DateTime? masteredAt)?  $default,) {final _that = this;
switch (_that) {
case _KpMastery() when $default != null:
return $default(_that.kpId,_that.theta,_that.n,_that.lastAt,_that.recent,_that.review,_that.masteredAt);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _KpMastery extends KpMastery {
  const _KpMastery({required this.kpId, required this.theta, this.n = 0, this.lastAt,  List<bool> recent = const <bool>[], this.review, this.masteredAt}): _recent = recent,super._();
  factory _KpMastery.fromJson(Map<String, dynamic> json) => _$KpMasteryFromJson(json);

@override final  String kpId;
/// 能力值 θ（对数几率）。掌握度 = σ(θ)。
@override final  double theta;
/// 证据量：有效作答的次数（带权）。
@override@JsonKey() final  double n;
@override final  DateTime? lastAt;
/// 最近几次是否答对（最新的在后面，最多保留 5 个）：判断"卡点"用。
 final  List<bool> _recent;
/// 最近几次是否答对（最新的在后面，最多保留 5 个）：判断"卡点"用。
@override@JsonKey() List<bool> get recent {
  if (_recent is EqualUnmodifiableListView) return _recent;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_recent);
}

/// 达到"有把握"之后的知识点级间隔复习（规则同错题复习，[ReviewScheduler]）。
@override final  ReviewState? review;
/// 通过了间隔复习最后一级（30 天）的时间；有它才算"已掌握"。
@override final  DateTime? masteredAt;

/// Create a copy of KpMastery
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$KpMasteryCopyWith<_KpMastery> get copyWith => __$KpMasteryCopyWithImpl<_KpMastery>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$KpMasteryToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _KpMastery&&(identical(other.kpId, kpId) || other.kpId == kpId)&&(identical(other.theta, theta) || other.theta == theta)&&(identical(other.n, n) || other.n == n)&&(identical(other.lastAt, lastAt) || other.lastAt == lastAt)&&const DeepCollectionEquality().equals(other.recent, _recent)&&(identical(other.review, review) || other.review == review)&&(identical(other.masteredAt, masteredAt) || other.masteredAt == masteredAt));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,kpId,theta,n,lastAt,const DeepCollectionEquality().hash(_recent),review,masteredAt);
}

@override
String toString() {
    return 'KpMastery(kpId: $kpId, theta: $theta, n: $n, lastAt: $lastAt, recent: $recent, review: $review, masteredAt: $masteredAt)';
}


}

/// @nodoc
abstract mixin class _$KpMasteryCopyWith<$Res> implements $KpMasteryCopyWith<$Res> {
  factory _$KpMasteryCopyWith(_KpMastery value, $Res Function(_KpMastery) _then) = __$KpMasteryCopyWithImpl;
@override @useResult
$Res call({
 String kpId, double theta, double n, DateTime? lastAt, List<bool> recent, ReviewState? review, DateTime? masteredAt
});


@override $ReviewStateCopyWith<$Res>? get review;

}
/// @nodoc
class __$KpMasteryCopyWithImpl<$Res>
    implements _$KpMasteryCopyWith<$Res> {
  __$KpMasteryCopyWithImpl(this._self, this._then);

  final _KpMastery _self;
  final $Res Function(_KpMastery) _then;

/// Create a copy of KpMastery
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? kpId = null,Object? theta = null,Object? n = null,Object? lastAt = freezed,Object? recent = null,Object? review = freezed,Object? masteredAt = freezed,}) {
  return _then(_KpMastery(
kpId: null == kpId ? _self.kpId : kpId // ignore: cast_nullable_to_non_nullable
as String,theta: null == theta ? _self.theta : theta // ignore: cast_nullable_to_non_nullable
as double,n: null == n ? _self.n : n // ignore: cast_nullable_to_non_nullable
as double,lastAt: freezed == lastAt ? _self.lastAt : lastAt // ignore: cast_nullable_to_non_nullable
as DateTime?,recent: null == recent ? _self._recent : recent // ignore: cast_nullable_to_non_nullable
as List<bool>,review: freezed == review ? _self.review : review // ignore: cast_nullable_to_non_nullable
as ReviewState?,masteredAt: freezed == masteredAt ? _self.masteredAt : masteredAt // ignore: cast_nullable_to_non_nullable
as DateTime?,
  ));
}

/// Create a copy of KpMastery
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$ReviewStateCopyWith<$Res>? get review {
    if (_self.review == null) {
    return null;
  }

  return $ReviewStateCopyWith<$Res>(_self.review!, (value) {
    return _then(_self.copyWith(review: value));
  });
}
}

// dart format on
