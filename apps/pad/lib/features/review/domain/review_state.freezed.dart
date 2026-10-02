// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'review_state.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;

/// @nodoc
mixin _$ReviewState {

/// 当前所在的间隔级别，下标对应 [ReviewScheduler.intervals]。
 int get level; DateTime get dueAt; List<ReviewRecord> get history;
/// Create a copy of ReviewState
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$ReviewStateCopyWith<ReviewState> get copyWith => _$ReviewStateCopyWithImpl<ReviewState>(this as ReviewState, _$identity);

  /// Serializes this ReviewState to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as ReviewState;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is ReviewState&&(identical(other.level, _this.level) || other.level == _this.level)&&(identical(other.dueAt, _this.dueAt) || other.dueAt == _this.dueAt)&&const DeepCollectionEquality().equals(other.history, _this.history));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as ReviewState;
  return Object.hash(runtimeType,_this.level,_this.dueAt,const DeepCollectionEquality().hash(_this.history));
}

@override
String toString() {
  final _this = this as ReviewState;
  return 'ReviewState(level: ${_this.level}, dueAt: ${_this.dueAt}, history: ${_this.history})';
}


}

/// @nodoc
abstract mixin class $ReviewStateCopyWith<$Res>  {
  factory $ReviewStateCopyWith(ReviewState value, $Res Function(ReviewState) _then) = _$ReviewStateCopyWithImpl;
@useResult
$Res call({
 int level, DateTime dueAt, List<ReviewRecord> history
});




}
/// @nodoc
class _$ReviewStateCopyWithImpl<$Res>
    implements $ReviewStateCopyWith<$Res> {
  _$ReviewStateCopyWithImpl(this._self, this._then);

  final ReviewState _self;
  final $Res Function(ReviewState) _then;

/// Create a copy of ReviewState
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? level = null,Object? dueAt = null,Object? history = null,}) {
  return _then(ReviewState(
level: null == level ? _self.level : level // ignore: cast_nullable_to_non_nullable
as int,dueAt: null == dueAt ? _self.dueAt : dueAt // ignore: cast_nullable_to_non_nullable
as DateTime,history: null == history ? _self.history : history // ignore: cast_nullable_to_non_nullable
as List<ReviewRecord>,
  ));
}

}


/// Adds pattern-matching-related methods to [ReviewState].
extension ReviewStatePatterns on ReviewState {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _ReviewState value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _ReviewState() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _ReviewState value)  $default,){
final _that = this;
switch (_that) {
case _ReviewState():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _ReviewState value)?  $default,){
final _that = this;
switch (_that) {
case _ReviewState() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( int level,  DateTime dueAt,  List<ReviewRecord> history)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _ReviewState() when $default != null:
return $default(_that.level,_that.dueAt,_that.history);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( int level,  DateTime dueAt,  List<ReviewRecord> history)  $default,) {final _that = this;
switch (_that) {
case _ReviewState():
return $default(_that.level,_that.dueAt,_that.history);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( int level,  DateTime dueAt,  List<ReviewRecord> history)?  $default,) {final _that = this;
switch (_that) {
case _ReviewState() when $default != null:
return $default(_that.level,_that.dueAt,_that.history);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _ReviewState implements ReviewState {
  const _ReviewState({this.level = 0, required this.dueAt,  List<ReviewRecord> history = const <ReviewRecord>[]}): _history = history;
  factory _ReviewState.fromJson(Map<String, dynamic> json) => _$ReviewStateFromJson(json);

/// 当前所在的间隔级别，下标对应 [ReviewScheduler.intervals]。
@override@JsonKey() final  int level;
@override final  DateTime dueAt;
 final  List<ReviewRecord> _history;
@override@JsonKey() List<ReviewRecord> get history {
  if (_history is EqualUnmodifiableListView) return _history;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_history);
}


/// Create a copy of ReviewState
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$ReviewStateCopyWith<_ReviewState> get copyWith => __$ReviewStateCopyWithImpl<_ReviewState>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$ReviewStateToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _ReviewState&&(identical(other.level, level) || other.level == level)&&(identical(other.dueAt, dueAt) || other.dueAt == dueAt)&&const DeepCollectionEquality().equals(other.history, _history));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,level,dueAt,const DeepCollectionEquality().hash(_history));
}

@override
String toString() {
    return 'ReviewState(level: $level, dueAt: $dueAt, history: $history)';
}


}

/// @nodoc
abstract mixin class _$ReviewStateCopyWith<$Res> implements $ReviewStateCopyWith<$Res> {
  factory _$ReviewStateCopyWith(_ReviewState value, $Res Function(_ReviewState) _then) = __$ReviewStateCopyWithImpl;
@override @useResult
$Res call({
 int level, DateTime dueAt, List<ReviewRecord> history
});




}
/// @nodoc
class __$ReviewStateCopyWithImpl<$Res>
    implements _$ReviewStateCopyWith<$Res> {
  __$ReviewStateCopyWithImpl(this._self, this._then);

  final _ReviewState _self;
  final $Res Function(_ReviewState) _then;

/// Create a copy of ReviewState
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? level = null,Object? dueAt = null,Object? history = null,}) {
  return _then(_ReviewState(
level: null == level ? _self.level : level // ignore: cast_nullable_to_non_nullable
as int,dueAt: null == dueAt ? _self.dueAt : dueAt // ignore: cast_nullable_to_non_nullable
as DateTime,history: null == history ? _self._history : history // ignore: cast_nullable_to_non_nullable
as List<ReviewRecord>,
  ));
}


}


/// @nodoc
mixin _$ReviewRecord {

 DateTime get at; ReviewOutcome get outcome; int get level;
/// Create a copy of ReviewRecord
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$ReviewRecordCopyWith<ReviewRecord> get copyWith => _$ReviewRecordCopyWithImpl<ReviewRecord>(this as ReviewRecord, _$identity);

  /// Serializes this ReviewRecord to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as ReviewRecord;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is ReviewRecord&&(identical(other.at, _this.at) || other.at == _this.at)&&(identical(other.outcome, _this.outcome) || other.outcome == _this.outcome)&&(identical(other.level, _this.level) || other.level == _this.level));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as ReviewRecord;
  return Object.hash(runtimeType,_this.at,_this.outcome,_this.level);
}

@override
String toString() {
  final _this = this as ReviewRecord;
  return 'ReviewRecord(at: ${_this.at}, outcome: ${_this.outcome}, level: ${_this.level})';
}


}

/// @nodoc
abstract mixin class $ReviewRecordCopyWith<$Res>  {
  factory $ReviewRecordCopyWith(ReviewRecord value, $Res Function(ReviewRecord) _then) = _$ReviewRecordCopyWithImpl;
@useResult
$Res call({
 DateTime at, ReviewOutcome outcome, int level
});




}
/// @nodoc
class _$ReviewRecordCopyWithImpl<$Res>
    implements $ReviewRecordCopyWith<$Res> {
  _$ReviewRecordCopyWithImpl(this._self, this._then);

  final ReviewRecord _self;
  final $Res Function(ReviewRecord) _then;

/// Create a copy of ReviewRecord
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? at = null,Object? outcome = null,Object? level = null,}) {
  return _then(ReviewRecord(
at: null == at ? _self.at : at // ignore: cast_nullable_to_non_nullable
as DateTime,outcome: null == outcome ? _self.outcome : outcome // ignore: cast_nullable_to_non_nullable
as ReviewOutcome,level: null == level ? _self.level : level // ignore: cast_nullable_to_non_nullable
as int,
  ));
}

}


/// Adds pattern-matching-related methods to [ReviewRecord].
extension ReviewRecordPatterns on ReviewRecord {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _ReviewRecord value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _ReviewRecord() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _ReviewRecord value)  $default,){
final _that = this;
switch (_that) {
case _ReviewRecord():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _ReviewRecord value)?  $default,){
final _that = this;
switch (_that) {
case _ReviewRecord() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( DateTime at,  ReviewOutcome outcome,  int level)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _ReviewRecord() when $default != null:
return $default(_that.at,_that.outcome,_that.level);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( DateTime at,  ReviewOutcome outcome,  int level)  $default,) {final _that = this;
switch (_that) {
case _ReviewRecord():
return $default(_that.at,_that.outcome,_that.level);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( DateTime at,  ReviewOutcome outcome,  int level)?  $default,) {final _that = this;
switch (_that) {
case _ReviewRecord() when $default != null:
return $default(_that.at,_that.outcome,_that.level);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _ReviewRecord implements ReviewRecord {
  const _ReviewRecord({required this.at, required this.outcome, required this.level});
  factory _ReviewRecord.fromJson(Map<String, dynamic> json) => _$ReviewRecordFromJson(json);

@override final  DateTime at;
@override final  ReviewOutcome outcome;
@override final  int level;

/// Create a copy of ReviewRecord
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$ReviewRecordCopyWith<_ReviewRecord> get copyWith => __$ReviewRecordCopyWithImpl<_ReviewRecord>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$ReviewRecordToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _ReviewRecord&&(identical(other.at, at) || other.at == at)&&(identical(other.outcome, outcome) || other.outcome == outcome)&&(identical(other.level, level) || other.level == level));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,at,outcome,level);
}

@override
String toString() {
    return 'ReviewRecord(at: $at, outcome: $outcome, level: $level)';
}


}

/// @nodoc
abstract mixin class _$ReviewRecordCopyWith<$Res> implements $ReviewRecordCopyWith<$Res> {
  factory _$ReviewRecordCopyWith(_ReviewRecord value, $Res Function(_ReviewRecord) _then) = __$ReviewRecordCopyWithImpl;
@override @useResult
$Res call({
 DateTime at, ReviewOutcome outcome, int level
});




}
/// @nodoc
class __$ReviewRecordCopyWithImpl<$Res>
    implements _$ReviewRecordCopyWith<$Res> {
  __$ReviewRecordCopyWithImpl(this._self, this._then);

  final _ReviewRecord _self;
  final $Res Function(_ReviewRecord) _then;

/// Create a copy of ReviewRecord
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? at = null,Object? outcome = null,Object? level = null,}) {
  return _then(_ReviewRecord(
at: null == at ? _self.at : at // ignore: cast_nullable_to_non_nullable
as DateTime,outcome: null == outcome ? _self.outcome : outcome // ignore: cast_nullable_to_non_nullable
as ReviewOutcome,level: null == level ? _self.level : level // ignore: cast_nullable_to_non_nullable
as int,
  ));
}


}

// dart format on
