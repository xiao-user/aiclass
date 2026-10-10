// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'practice_daily_counts.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;

/// @nodoc
mixin _$PracticeDailyCounts {

/// 这些数是哪一天的（`yyyy-MM-dd`）。
 String get day;/// 今天换了几次「换一组」。
 int get rerolls;/// 今天做完了几组。
 int get sets;
/// Create a copy of PracticeDailyCounts
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$PracticeDailyCountsCopyWith<PracticeDailyCounts> get copyWith => _$PracticeDailyCountsCopyWithImpl<PracticeDailyCounts>(this as PracticeDailyCounts, _$identity);

  /// Serializes this PracticeDailyCounts to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as PracticeDailyCounts;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is PracticeDailyCounts&&(identical(other.day, _this.day) || other.day == _this.day)&&(identical(other.rerolls, _this.rerolls) || other.rerolls == _this.rerolls)&&(identical(other.sets, _this.sets) || other.sets == _this.sets));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as PracticeDailyCounts;
  return Object.hash(runtimeType,_this.day,_this.rerolls,_this.sets);
}

@override
String toString() {
  final _this = this as PracticeDailyCounts;
  return 'PracticeDailyCounts(day: ${_this.day}, rerolls: ${_this.rerolls}, sets: ${_this.sets})';
}


}

/// @nodoc
abstract mixin class $PracticeDailyCountsCopyWith<$Res>  {
  factory $PracticeDailyCountsCopyWith(PracticeDailyCounts value, $Res Function(PracticeDailyCounts) _then) = _$PracticeDailyCountsCopyWithImpl;
@useResult
$Res call({
 String day, int rerolls, int sets
});




}
/// @nodoc
class _$PracticeDailyCountsCopyWithImpl<$Res>
    implements $PracticeDailyCountsCopyWith<$Res> {
  _$PracticeDailyCountsCopyWithImpl(this._self, this._then);

  final PracticeDailyCounts _self;
  final $Res Function(PracticeDailyCounts) _then;

/// Create a copy of PracticeDailyCounts
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? day = null,Object? rerolls = null,Object? sets = null,}) {
  return _then(PracticeDailyCounts(
day: null == day ? _self.day : day // ignore: cast_nullable_to_non_nullable
as String,rerolls: null == rerolls ? _self.rerolls : rerolls // ignore: cast_nullable_to_non_nullable
as int,sets: null == sets ? _self.sets : sets // ignore: cast_nullable_to_non_nullable
as int,
  ));
}

}


/// Adds pattern-matching-related methods to [PracticeDailyCounts].
extension PracticeDailyCountsPatterns on PracticeDailyCounts {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _PracticeDailyCounts value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _PracticeDailyCounts() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _PracticeDailyCounts value)  $default,){
final _that = this;
switch (_that) {
case _PracticeDailyCounts():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _PracticeDailyCounts value)?  $default,){
final _that = this;
switch (_that) {
case _PracticeDailyCounts() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String day,  int rerolls,  int sets)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _PracticeDailyCounts() when $default != null:
return $default(_that.day,_that.rerolls,_that.sets);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String day,  int rerolls,  int sets)  $default,) {final _that = this;
switch (_that) {
case _PracticeDailyCounts():
return $default(_that.day,_that.rerolls,_that.sets);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String day,  int rerolls,  int sets)?  $default,) {final _that = this;
switch (_that) {
case _PracticeDailyCounts() when $default != null:
return $default(_that.day,_that.rerolls,_that.sets);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _PracticeDailyCounts extends PracticeDailyCounts {
  const _PracticeDailyCounts({this.day = '', this.rerolls = 0, this.sets = 0}): super._();
  factory _PracticeDailyCounts.fromJson(Map<String, dynamic> json) => _$PracticeDailyCountsFromJson(json);

/// 这些数是哪一天的（`yyyy-MM-dd`）。
@override@JsonKey() final  String day;
/// 今天换了几次「换一组」。
@override@JsonKey() final  int rerolls;
/// 今天做完了几组。
@override@JsonKey() final  int sets;

/// Create a copy of PracticeDailyCounts
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$PracticeDailyCountsCopyWith<_PracticeDailyCounts> get copyWith => __$PracticeDailyCountsCopyWithImpl<_PracticeDailyCounts>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$PracticeDailyCountsToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _PracticeDailyCounts&&(identical(other.day, day) || other.day == day)&&(identical(other.rerolls, rerolls) || other.rerolls == rerolls)&&(identical(other.sets, sets) || other.sets == sets));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,day,rerolls,sets);
}

@override
String toString() {
    return 'PracticeDailyCounts(day: $day, rerolls: $rerolls, sets: $sets)';
}


}

/// @nodoc
abstract mixin class _$PracticeDailyCountsCopyWith<$Res> implements $PracticeDailyCountsCopyWith<$Res> {
  factory _$PracticeDailyCountsCopyWith(_PracticeDailyCounts value, $Res Function(_PracticeDailyCounts) _then) = __$PracticeDailyCountsCopyWithImpl;
@override @useResult
$Res call({
 String day, int rerolls, int sets
});




}
/// @nodoc
class __$PracticeDailyCountsCopyWithImpl<$Res>
    implements _$PracticeDailyCountsCopyWith<$Res> {
  __$PracticeDailyCountsCopyWithImpl(this._self, this._then);

  final _PracticeDailyCounts _self;
  final $Res Function(_PracticeDailyCounts) _then;

/// Create a copy of PracticeDailyCounts
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? day = null,Object? rerolls = null,Object? sets = null,}) {
  return _then(_PracticeDailyCounts(
day: null == day ? _self.day : day // ignore: cast_nullable_to_non_nullable
as String,rerolls: null == rerolls ? _self.rerolls : rerolls // ignore: cast_nullable_to_non_nullable
as int,sets: null == sets ? _self.sets : sets // ignore: cast_nullable_to_non_nullable
as int,
  ));
}


}

// dart format on
