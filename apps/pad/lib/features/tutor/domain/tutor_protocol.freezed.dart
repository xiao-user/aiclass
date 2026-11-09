// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'tutor_protocol.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;

/// @nodoc
mixin _$AwaitingInput {

 AwaitingKind get kind; List<InputChoice> get choices; String? get placeholder;/// 数字答案的单位，例如"元"。
 String? get unit;
/// Create a copy of AwaitingInput
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$AwaitingInputCopyWith<AwaitingInput> get copyWith => _$AwaitingInputCopyWithImpl<AwaitingInput>(this as AwaitingInput, _$identity);

  /// Serializes this AwaitingInput to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as AwaitingInput;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is AwaitingInput&&(identical(other.kind, _this.kind) || other.kind == _this.kind)&&const DeepCollectionEquality().equals(other.choices, _this.choices)&&(identical(other.placeholder, _this.placeholder) || other.placeholder == _this.placeholder)&&(identical(other.unit, _this.unit) || other.unit == _this.unit));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as AwaitingInput;
  return Object.hash(runtimeType,_this.kind,const DeepCollectionEquality().hash(_this.choices),_this.placeholder,_this.unit);
}

@override
String toString() {
  final _this = this as AwaitingInput;
  return 'AwaitingInput(kind: ${_this.kind}, choices: ${_this.choices}, placeholder: ${_this.placeholder}, unit: ${_this.unit})';
}


}

/// @nodoc
abstract mixin class $AwaitingInputCopyWith<$Res>  {
  factory $AwaitingInputCopyWith(AwaitingInput value, $Res Function(AwaitingInput) _then) = _$AwaitingInputCopyWithImpl;
@useResult
$Res call({
 AwaitingKind kind, List<InputChoice> choices, String? placeholder, String? unit
});




}
/// @nodoc
class _$AwaitingInputCopyWithImpl<$Res>
    implements $AwaitingInputCopyWith<$Res> {
  _$AwaitingInputCopyWithImpl(this._self, this._then);

  final AwaitingInput _self;
  final $Res Function(AwaitingInput) _then;

/// Create a copy of AwaitingInput
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? kind = null,Object? choices = null,Object? placeholder = freezed,Object? unit = freezed,}) {
  return _then(AwaitingInput(
kind: null == kind ? _self.kind : kind // ignore: cast_nullable_to_non_nullable
as AwaitingKind,choices: null == choices ? _self.choices : choices // ignore: cast_nullable_to_non_nullable
as List<InputChoice>,placeholder: freezed == placeholder ? _self.placeholder : placeholder // ignore: cast_nullable_to_non_nullable
as String?,unit: freezed == unit ? _self.unit : unit // ignore: cast_nullable_to_non_nullable
as String?,
  ));
}

}


/// Adds pattern-matching-related methods to [AwaitingInput].
extension AwaitingInputPatterns on AwaitingInput {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _AwaitingInput value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _AwaitingInput() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _AwaitingInput value)  $default,){
final _that = this;
switch (_that) {
case _AwaitingInput():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _AwaitingInput value)?  $default,){
final _that = this;
switch (_that) {
case _AwaitingInput() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( AwaitingKind kind,  List<InputChoice> choices,  String? placeholder,  String? unit)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _AwaitingInput() when $default != null:
return $default(_that.kind,_that.choices,_that.placeholder,_that.unit);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( AwaitingKind kind,  List<InputChoice> choices,  String? placeholder,  String? unit)  $default,) {final _that = this;
switch (_that) {
case _AwaitingInput():
return $default(_that.kind,_that.choices,_that.placeholder,_that.unit);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( AwaitingKind kind,  List<InputChoice> choices,  String? placeholder,  String? unit)?  $default,) {final _that = this;
switch (_that) {
case _AwaitingInput() when $default != null:
return $default(_that.kind,_that.choices,_that.placeholder,_that.unit);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _AwaitingInput implements AwaitingInput {
  const _AwaitingInput({this.kind = AwaitingKind.none,  List<InputChoice> choices = const <InputChoice>[], this.placeholder, this.unit}): _choices = choices;
  factory _AwaitingInput.fromJson(Map<String, dynamic> json) => _$AwaitingInputFromJson(json);

@override@JsonKey() final  AwaitingKind kind;
 final  List<InputChoice> _choices;
@override@JsonKey() List<InputChoice> get choices {
  if (_choices is EqualUnmodifiableListView) return _choices;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_choices);
}

@override final  String? placeholder;
/// 数字答案的单位，例如"元"。
@override final  String? unit;

/// Create a copy of AwaitingInput
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$AwaitingInputCopyWith<_AwaitingInput> get copyWith => __$AwaitingInputCopyWithImpl<_AwaitingInput>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$AwaitingInputToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _AwaitingInput&&(identical(other.kind, kind) || other.kind == kind)&&const DeepCollectionEquality().equals(other.choices, _choices)&&(identical(other.placeholder, placeholder) || other.placeholder == placeholder)&&(identical(other.unit, unit) || other.unit == unit));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,kind,const DeepCollectionEquality().hash(_choices),placeholder,unit);
}

@override
String toString() {
    return 'AwaitingInput(kind: $kind, choices: $choices, placeholder: $placeholder, unit: $unit)';
}


}

/// @nodoc
abstract mixin class _$AwaitingInputCopyWith<$Res> implements $AwaitingInputCopyWith<$Res> {
  factory _$AwaitingInputCopyWith(_AwaitingInput value, $Res Function(_AwaitingInput) _then) = __$AwaitingInputCopyWithImpl;
@override @useResult
$Res call({
 AwaitingKind kind, List<InputChoice> choices, String? placeholder, String? unit
});




}
/// @nodoc
class __$AwaitingInputCopyWithImpl<$Res>
    implements _$AwaitingInputCopyWith<$Res> {
  __$AwaitingInputCopyWithImpl(this._self, this._then);

  final _AwaitingInput _self;
  final $Res Function(_AwaitingInput) _then;

/// Create a copy of AwaitingInput
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? kind = null,Object? choices = null,Object? placeholder = freezed,Object? unit = freezed,}) {
  return _then(_AwaitingInput(
kind: null == kind ? _self.kind : kind // ignore: cast_nullable_to_non_nullable
as AwaitingKind,choices: null == choices ? _self._choices : choices // ignore: cast_nullable_to_non_nullable
as List<InputChoice>,placeholder: freezed == placeholder ? _self.placeholder : placeholder // ignore: cast_nullable_to_non_nullable
as String?,unit: freezed == unit ? _self.unit : unit // ignore: cast_nullable_to_non_nullable
as String?,
  ));
}


}


/// @nodoc
mixin _$InputChoice {

 String get key; String get text;
/// Create a copy of InputChoice
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$InputChoiceCopyWith<InputChoice> get copyWith => _$InputChoiceCopyWithImpl<InputChoice>(this as InputChoice, _$identity);

  /// Serializes this InputChoice to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as InputChoice;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is InputChoice&&(identical(other.key, _this.key) || other.key == _this.key)&&(identical(other.text, _this.text) || other.text == _this.text));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as InputChoice;
  return Object.hash(runtimeType,_this.key,_this.text);
}

@override
String toString() {
  final _this = this as InputChoice;
  return 'InputChoice(key: ${_this.key}, text: ${_this.text})';
}


}

/// @nodoc
abstract mixin class $InputChoiceCopyWith<$Res>  {
  factory $InputChoiceCopyWith(InputChoice value, $Res Function(InputChoice) _then) = _$InputChoiceCopyWithImpl;
@useResult
$Res call({
 String key, String text
});




}
/// @nodoc
class _$InputChoiceCopyWithImpl<$Res>
    implements $InputChoiceCopyWith<$Res> {
  _$InputChoiceCopyWithImpl(this._self, this._then);

  final InputChoice _self;
  final $Res Function(InputChoice) _then;

/// Create a copy of InputChoice
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? key = null,Object? text = null,}) {
  return _then(InputChoice(
key: null == key ? _self.key : key // ignore: cast_nullable_to_non_nullable
as String,text: null == text ? _self.text : text // ignore: cast_nullable_to_non_nullable
as String,
  ));
}

}


/// Adds pattern-matching-related methods to [InputChoice].
extension InputChoicePatterns on InputChoice {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _InputChoice value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _InputChoice() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _InputChoice value)  $default,){
final _that = this;
switch (_that) {
case _InputChoice():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _InputChoice value)?  $default,){
final _that = this;
switch (_that) {
case _InputChoice() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String key,  String text)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _InputChoice() when $default != null:
return $default(_that.key,_that.text);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String key,  String text)  $default,) {final _that = this;
switch (_that) {
case _InputChoice():
return $default(_that.key,_that.text);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String key,  String text)?  $default,) {final _that = this;
switch (_that) {
case _InputChoice() when $default != null:
return $default(_that.key,_that.text);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _InputChoice implements InputChoice {
  const _InputChoice({required this.key, required this.text});
  factory _InputChoice.fromJson(Map<String, dynamic> json) => _$InputChoiceFromJson(json);

@override final  String key;
@override final  String text;

/// Create a copy of InputChoice
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$InputChoiceCopyWith<_InputChoice> get copyWith => __$InputChoiceCopyWithImpl<_InputChoice>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$InputChoiceToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _InputChoice&&(identical(other.key, key) || other.key == key)&&(identical(other.text, text) || other.text == text));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,key,text);
}

@override
String toString() {
    return 'InputChoice(key: $key, text: $text)';
}


}

/// @nodoc
abstract mixin class _$InputChoiceCopyWith<$Res> implements $InputChoiceCopyWith<$Res> {
  factory _$InputChoiceCopyWith(_InputChoice value, $Res Function(_InputChoice) _then) = __$InputChoiceCopyWithImpl;
@override @useResult
$Res call({
 String key, String text
});




}
/// @nodoc
class __$InputChoiceCopyWithImpl<$Res>
    implements _$InputChoiceCopyWith<$Res> {
  __$InputChoiceCopyWithImpl(this._self, this._then);

  final _InputChoice _self;
  final $Res Function(_InputChoice) _then;

/// Create a copy of InputChoice
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? key = null,Object? text = null,}) {
  return _then(_InputChoice(
key: null == key ? _self.key : key // ignore: cast_nullable_to_non_nullable
as String,text: null == text ? _self.text : text // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}


/// @nodoc
mixin _$HintState {

/// 这一步已经用到的最高级别（0 表示还没用）。
 int get usedLevel; int get nextLevel; bool get available; HintLockReason? get lockedReason;/// 还需要再尝试几次才能解锁（L4 完整讲解）。
 int? get attemptsNeeded;/// 多少秒后自动解锁（学生停留过久时，L2/L3 会自动解锁）。
 int? get unlockAfterSeconds;
/// Create a copy of HintState
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$HintStateCopyWith<HintState> get copyWith => _$HintStateCopyWithImpl<HintState>(this as HintState, _$identity);

  /// Serializes this HintState to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as HintState;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is HintState&&(identical(other.usedLevel, _this.usedLevel) || other.usedLevel == _this.usedLevel)&&(identical(other.nextLevel, _this.nextLevel) || other.nextLevel == _this.nextLevel)&&(identical(other.available, _this.available) || other.available == _this.available)&&(identical(other.lockedReason, _this.lockedReason) || other.lockedReason == _this.lockedReason)&&(identical(other.attemptsNeeded, _this.attemptsNeeded) || other.attemptsNeeded == _this.attemptsNeeded)&&(identical(other.unlockAfterSeconds, _this.unlockAfterSeconds) || other.unlockAfterSeconds == _this.unlockAfterSeconds));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as HintState;
  return Object.hash(runtimeType,_this.usedLevel,_this.nextLevel,_this.available,_this.lockedReason,_this.attemptsNeeded,_this.unlockAfterSeconds);
}

@override
String toString() {
  final _this = this as HintState;
  return 'HintState(usedLevel: ${_this.usedLevel}, nextLevel: ${_this.nextLevel}, available: ${_this.available}, lockedReason: ${_this.lockedReason}, attemptsNeeded: ${_this.attemptsNeeded}, unlockAfterSeconds: ${_this.unlockAfterSeconds})';
}


}

/// @nodoc
abstract mixin class $HintStateCopyWith<$Res>  {
  factory $HintStateCopyWith(HintState value, $Res Function(HintState) _then) = _$HintStateCopyWithImpl;
@useResult
$Res call({
 int usedLevel, int nextLevel, bool available, HintLockReason? lockedReason, int? attemptsNeeded, int? unlockAfterSeconds
});




}
/// @nodoc
class _$HintStateCopyWithImpl<$Res>
    implements $HintStateCopyWith<$Res> {
  _$HintStateCopyWithImpl(this._self, this._then);

  final HintState _self;
  final $Res Function(HintState) _then;

/// Create a copy of HintState
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? usedLevel = null,Object? nextLevel = null,Object? available = null,Object? lockedReason = freezed,Object? attemptsNeeded = freezed,Object? unlockAfterSeconds = freezed,}) {
  return _then(HintState(
usedLevel: null == usedLevel ? _self.usedLevel : usedLevel // ignore: cast_nullable_to_non_nullable
as int,nextLevel: null == nextLevel ? _self.nextLevel : nextLevel // ignore: cast_nullable_to_non_nullable
as int,available: null == available ? _self.available : available // ignore: cast_nullable_to_non_nullable
as bool,lockedReason: freezed == lockedReason ? _self.lockedReason : lockedReason // ignore: cast_nullable_to_non_nullable
as HintLockReason?,attemptsNeeded: freezed == attemptsNeeded ? _self.attemptsNeeded : attemptsNeeded // ignore: cast_nullable_to_non_nullable
as int?,unlockAfterSeconds: freezed == unlockAfterSeconds ? _self.unlockAfterSeconds : unlockAfterSeconds // ignore: cast_nullable_to_non_nullable
as int?,
  ));
}

}


/// Adds pattern-matching-related methods to [HintState].
extension HintStatePatterns on HintState {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _HintState value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _HintState() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _HintState value)  $default,){
final _that = this;
switch (_that) {
case _HintState():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _HintState value)?  $default,){
final _that = this;
switch (_that) {
case _HintState() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( int usedLevel,  int nextLevel,  bool available,  HintLockReason? lockedReason,  int? attemptsNeeded,  int? unlockAfterSeconds)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _HintState() when $default != null:
return $default(_that.usedLevel,_that.nextLevel,_that.available,_that.lockedReason,_that.attemptsNeeded,_that.unlockAfterSeconds);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( int usedLevel,  int nextLevel,  bool available,  HintLockReason? lockedReason,  int? attemptsNeeded,  int? unlockAfterSeconds)  $default,) {final _that = this;
switch (_that) {
case _HintState():
return $default(_that.usedLevel,_that.nextLevel,_that.available,_that.lockedReason,_that.attemptsNeeded,_that.unlockAfterSeconds);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( int usedLevel,  int nextLevel,  bool available,  HintLockReason? lockedReason,  int? attemptsNeeded,  int? unlockAfterSeconds)?  $default,) {final _that = this;
switch (_that) {
case _HintState() when $default != null:
return $default(_that.usedLevel,_that.nextLevel,_that.available,_that.lockedReason,_that.attemptsNeeded,_that.unlockAfterSeconds);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _HintState extends HintState {
  const _HintState({this.usedLevel = 0, this.nextLevel = 1, this.available = true, this.lockedReason, this.attemptsNeeded, this.unlockAfterSeconds}): super._();
  factory _HintState.fromJson(Map<String, dynamic> json) => _$HintStateFromJson(json);

/// 这一步已经用到的最高级别（0 表示还没用）。
@override@JsonKey() final  int usedLevel;
@override@JsonKey() final  int nextLevel;
@override@JsonKey() final  bool available;
@override final  HintLockReason? lockedReason;
/// 还需要再尝试几次才能解锁（L4 完整讲解）。
@override final  int? attemptsNeeded;
/// 多少秒后自动解锁（学生停留过久时，L2/L3 会自动解锁）。
@override final  int? unlockAfterSeconds;

/// Create a copy of HintState
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$HintStateCopyWith<_HintState> get copyWith => __$HintStateCopyWithImpl<_HintState>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$HintStateToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _HintState&&(identical(other.usedLevel, usedLevel) || other.usedLevel == usedLevel)&&(identical(other.nextLevel, nextLevel) || other.nextLevel == nextLevel)&&(identical(other.available, available) || other.available == available)&&(identical(other.lockedReason, lockedReason) || other.lockedReason == lockedReason)&&(identical(other.attemptsNeeded, attemptsNeeded) || other.attemptsNeeded == attemptsNeeded)&&(identical(other.unlockAfterSeconds, unlockAfterSeconds) || other.unlockAfterSeconds == unlockAfterSeconds));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,usedLevel,nextLevel,available,lockedReason,attemptsNeeded,unlockAfterSeconds);
}

@override
String toString() {
    return 'HintState(usedLevel: $usedLevel, nextLevel: $nextLevel, available: $available, lockedReason: $lockedReason, attemptsNeeded: $attemptsNeeded, unlockAfterSeconds: $unlockAfterSeconds)';
}


}

/// @nodoc
abstract mixin class _$HintStateCopyWith<$Res> implements $HintStateCopyWith<$Res> {
  factory _$HintStateCopyWith(_HintState value, $Res Function(_HintState) _then) = __$HintStateCopyWithImpl;
@override @useResult
$Res call({
 int usedLevel, int nextLevel, bool available, HintLockReason? lockedReason, int? attemptsNeeded, int? unlockAfterSeconds
});




}
/// @nodoc
class __$HintStateCopyWithImpl<$Res>
    implements _$HintStateCopyWith<$Res> {
  __$HintStateCopyWithImpl(this._self, this._then);

  final _HintState _self;
  final $Res Function(_HintState) _then;

/// Create a copy of HintState
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? usedLevel = null,Object? nextLevel = null,Object? available = null,Object? lockedReason = freezed,Object? attemptsNeeded = freezed,Object? unlockAfterSeconds = freezed,}) {
  return _then(_HintState(
usedLevel: null == usedLevel ? _self.usedLevel : usedLevel // ignore: cast_nullable_to_non_nullable
as int,nextLevel: null == nextLevel ? _self.nextLevel : nextLevel // ignore: cast_nullable_to_non_nullable
as int,available: null == available ? _self.available : available // ignore: cast_nullable_to_non_nullable
as bool,lockedReason: freezed == lockedReason ? _self.lockedReason : lockedReason // ignore: cast_nullable_to_non_nullable
as HintLockReason?,attemptsNeeded: freezed == attemptsNeeded ? _self.attemptsNeeded : attemptsNeeded // ignore: cast_nullable_to_non_nullable
as int?,unlockAfterSeconds: freezed == unlockAfterSeconds ? _self.unlockAfterSeconds : unlockAfterSeconds // ignore: cast_nullable_to_non_nullable
as int?,
  ));
}


}


/// @nodoc
mixin _$TutorProgress {

 int get done; int get total;
/// Create a copy of TutorProgress
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$TutorProgressCopyWith<TutorProgress> get copyWith => _$TutorProgressCopyWithImpl<TutorProgress>(this as TutorProgress, _$identity);

  /// Serializes this TutorProgress to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as TutorProgress;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is TutorProgress&&(identical(other.done, _this.done) || other.done == _this.done)&&(identical(other.total, _this.total) || other.total == _this.total));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as TutorProgress;
  return Object.hash(runtimeType,_this.done,_this.total);
}

@override
String toString() {
  final _this = this as TutorProgress;
  return 'TutorProgress(done: ${_this.done}, total: ${_this.total})';
}


}

/// @nodoc
abstract mixin class $TutorProgressCopyWith<$Res>  {
  factory $TutorProgressCopyWith(TutorProgress value, $Res Function(TutorProgress) _then) = _$TutorProgressCopyWithImpl;
@useResult
$Res call({
 int done, int total
});




}
/// @nodoc
class _$TutorProgressCopyWithImpl<$Res>
    implements $TutorProgressCopyWith<$Res> {
  _$TutorProgressCopyWithImpl(this._self, this._then);

  final TutorProgress _self;
  final $Res Function(TutorProgress) _then;

/// Create a copy of TutorProgress
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? done = null,Object? total = null,}) {
  return _then(TutorProgress(
done: null == done ? _self.done : done // ignore: cast_nullable_to_non_nullable
as int,total: null == total ? _self.total : total // ignore: cast_nullable_to_non_nullable
as int,
  ));
}

}


/// Adds pattern-matching-related methods to [TutorProgress].
extension TutorProgressPatterns on TutorProgress {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _TutorProgress value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _TutorProgress() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _TutorProgress value)  $default,){
final _that = this;
switch (_that) {
case _TutorProgress():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _TutorProgress value)?  $default,){
final _that = this;
switch (_that) {
case _TutorProgress() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( int done,  int total)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _TutorProgress() when $default != null:
return $default(_that.done,_that.total);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( int done,  int total)  $default,) {final _that = this;
switch (_that) {
case _TutorProgress():
return $default(_that.done,_that.total);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( int done,  int total)?  $default,) {final _that = this;
switch (_that) {
case _TutorProgress() when $default != null:
return $default(_that.done,_that.total);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _TutorProgress implements TutorProgress {
  const _TutorProgress({required this.done, required this.total});
  factory _TutorProgress.fromJson(Map<String, dynamic> json) => _$TutorProgressFromJson(json);

@override final  int done;
@override final  int total;

/// Create a copy of TutorProgress
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$TutorProgressCopyWith<_TutorProgress> get copyWith => __$TutorProgressCopyWithImpl<_TutorProgress>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$TutorProgressToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _TutorProgress&&(identical(other.done, done) || other.done == done)&&(identical(other.total, total) || other.total == total));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,done,total);
}

@override
String toString() {
    return 'TutorProgress(done: $done, total: $total)';
}


}

/// @nodoc
abstract mixin class _$TutorProgressCopyWith<$Res> implements $TutorProgressCopyWith<$Res> {
  factory _$TutorProgressCopyWith(_TutorProgress value, $Res Function(_TutorProgress) _then) = __$TutorProgressCopyWithImpl;
@override @useResult
$Res call({
 int done, int total
});




}
/// @nodoc
class __$TutorProgressCopyWithImpl<$Res>
    implements _$TutorProgressCopyWith<$Res> {
  __$TutorProgressCopyWithImpl(this._self, this._then);

  final _TutorProgress _self;
  final $Res Function(_TutorProgress) _then;

/// Create a copy of TutorProgress
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? done = null,Object? total = null,}) {
  return _then(_TutorProgress(
done: null == done ? _self.done : done // ignore: cast_nullable_to_non_nullable
as int,total: null == total ? _self.total : total // ignore: cast_nullable_to_non_nullable
as int,
  ));
}


}


/// @nodoc
mixin _$SessionOutcome {

 bool get solved; int get hintsUsed; int get maxHintLevel; int get wrongAttempts; bool? get variantCorrect;/// 讲题结束后才下发的标准答案与方法要点。
 String? get finalAnswer; List<String> get methodPoints; List<String> get knowledgePointIds; ErrorCause? get suggestedErrorCause;/// 讲题中按答错推断的具体误解（不是审定的确认），一句学生听得懂的话（AI 生成）；只有答错过或看过 L3 以上提示时才有，
/// [suggestedErrorCause] 是它的错因类别（ai-protocol.md 4.7）。
 String? get diagnosis;/// 这条误解落在哪个细分知识点上（收尾时从这道题的章级知识点里选、网关已校验）；
/// 客户端随错题存下，用来推一组针对这个误解的练习。
 String? get focusSkill;/// 讲完时学生看到的那段收尾的话（AI 生成，两三句）：只有解出原题、收尾不是降级时才有；
/// 常写着原题答案，客户端随错题存下、揭开答案后才显示（ai-protocol.md 4.7）。
 String? get recap; bool get evidenceEligible;/// 帮助记录完整且无帮助时才为真。旧协议缺字段时不能推断独立完成。
 bool get independenceEligible; String get answerStatus; String get answerSource; VariantOutcome? get variantOutcome;
/// Create a copy of SessionOutcome
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$SessionOutcomeCopyWith<SessionOutcome> get copyWith => _$SessionOutcomeCopyWithImpl<SessionOutcome>(this as SessionOutcome, _$identity);

  /// Serializes this SessionOutcome to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as SessionOutcome;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is SessionOutcome&&(identical(other.solved, _this.solved) || other.solved == _this.solved)&&(identical(other.hintsUsed, _this.hintsUsed) || other.hintsUsed == _this.hintsUsed)&&(identical(other.maxHintLevel, _this.maxHintLevel) || other.maxHintLevel == _this.maxHintLevel)&&(identical(other.wrongAttempts, _this.wrongAttempts) || other.wrongAttempts == _this.wrongAttempts)&&(identical(other.variantCorrect, _this.variantCorrect) || other.variantCorrect == _this.variantCorrect)&&(identical(other.finalAnswer, _this.finalAnswer) || other.finalAnswer == _this.finalAnswer)&&const DeepCollectionEquality().equals(other.methodPoints, _this.methodPoints)&&const DeepCollectionEquality().equals(other.knowledgePointIds, _this.knowledgePointIds)&&(identical(other.suggestedErrorCause, _this.suggestedErrorCause) || other.suggestedErrorCause == _this.suggestedErrorCause)&&(identical(other.diagnosis, _this.diagnosis) || other.diagnosis == _this.diagnosis)&&(identical(other.focusSkill, _this.focusSkill) || other.focusSkill == _this.focusSkill)&&(identical(other.recap, _this.recap) || other.recap == _this.recap)&&(identical(other.evidenceEligible, _this.evidenceEligible) || other.evidenceEligible == _this.evidenceEligible)&&(identical(other.independenceEligible, _this.independenceEligible) || other.independenceEligible == _this.independenceEligible)&&(identical(other.answerStatus, _this.answerStatus) || other.answerStatus == _this.answerStatus)&&(identical(other.answerSource, _this.answerSource) || other.answerSource == _this.answerSource)&&(identical(other.variantOutcome, _this.variantOutcome) || other.variantOutcome == _this.variantOutcome));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as SessionOutcome;
  return Object.hash(runtimeType,_this.solved,_this.hintsUsed,_this.maxHintLevel,_this.wrongAttempts,_this.variantCorrect,_this.finalAnswer,const DeepCollectionEquality().hash(_this.methodPoints),const DeepCollectionEquality().hash(_this.knowledgePointIds),_this.suggestedErrorCause,_this.diagnosis,_this.focusSkill,_this.recap,_this.evidenceEligible,_this.independenceEligible,_this.answerStatus,_this.answerSource,_this.variantOutcome);
}

@override
String toString() {
  final _this = this as SessionOutcome;
  return 'SessionOutcome(solved: ${_this.solved}, hintsUsed: ${_this.hintsUsed}, maxHintLevel: ${_this.maxHintLevel}, wrongAttempts: ${_this.wrongAttempts}, variantCorrect: ${_this.variantCorrect}, finalAnswer: ${_this.finalAnswer}, methodPoints: ${_this.methodPoints}, knowledgePointIds: ${_this.knowledgePointIds}, suggestedErrorCause: ${_this.suggestedErrorCause}, diagnosis: ${_this.diagnosis}, focusSkill: ${_this.focusSkill}, recap: ${_this.recap}, evidenceEligible: ${_this.evidenceEligible}, independenceEligible: ${_this.independenceEligible}, answerStatus: ${_this.answerStatus}, answerSource: ${_this.answerSource}, variantOutcome: ${_this.variantOutcome})';
}


}

/// @nodoc
abstract mixin class $SessionOutcomeCopyWith<$Res>  {
  factory $SessionOutcomeCopyWith(SessionOutcome value, $Res Function(SessionOutcome) _then) = _$SessionOutcomeCopyWithImpl;
@useResult
$Res call({
 bool solved, int hintsUsed, int maxHintLevel, int wrongAttempts, bool? variantCorrect, String? finalAnswer, List<String> methodPoints, List<String> knowledgePointIds, ErrorCause? suggestedErrorCause, String? diagnosis, String? focusSkill, String? recap, bool evidenceEligible, bool independenceEligible, String answerStatus, String answerSource, VariantOutcome? variantOutcome
});


$VariantOutcomeCopyWith<$Res>? get variantOutcome;

}
/// @nodoc
class _$SessionOutcomeCopyWithImpl<$Res>
    implements $SessionOutcomeCopyWith<$Res> {
  _$SessionOutcomeCopyWithImpl(this._self, this._then);

  final SessionOutcome _self;
  final $Res Function(SessionOutcome) _then;

/// Create a copy of SessionOutcome
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? solved = null,Object? hintsUsed = null,Object? maxHintLevel = null,Object? wrongAttempts = null,Object? variantCorrect = freezed,Object? finalAnswer = freezed,Object? methodPoints = null,Object? knowledgePointIds = null,Object? suggestedErrorCause = freezed,Object? diagnosis = freezed,Object? focusSkill = freezed,Object? recap = freezed,Object? evidenceEligible = null,Object? independenceEligible = null,Object? answerStatus = null,Object? answerSource = null,Object? variantOutcome = freezed,}) {
  return _then(SessionOutcome(
solved: null == solved ? _self.solved : solved // ignore: cast_nullable_to_non_nullable
as bool,hintsUsed: null == hintsUsed ? _self.hintsUsed : hintsUsed // ignore: cast_nullable_to_non_nullable
as int,maxHintLevel: null == maxHintLevel ? _self.maxHintLevel : maxHintLevel // ignore: cast_nullable_to_non_nullable
as int,wrongAttempts: null == wrongAttempts ? _self.wrongAttempts : wrongAttempts // ignore: cast_nullable_to_non_nullable
as int,variantCorrect: freezed == variantCorrect ? _self.variantCorrect : variantCorrect // ignore: cast_nullable_to_non_nullable
as bool?,finalAnswer: freezed == finalAnswer ? _self.finalAnswer : finalAnswer // ignore: cast_nullable_to_non_nullable
as String?,methodPoints: null == methodPoints ? _self.methodPoints : methodPoints // ignore: cast_nullable_to_non_nullable
as List<String>,knowledgePointIds: null == knowledgePointIds ? _self.knowledgePointIds : knowledgePointIds // ignore: cast_nullable_to_non_nullable
as List<String>,suggestedErrorCause: freezed == suggestedErrorCause ? _self.suggestedErrorCause : suggestedErrorCause // ignore: cast_nullable_to_non_nullable
as ErrorCause?,diagnosis: freezed == diagnosis ? _self.diagnosis : diagnosis // ignore: cast_nullable_to_non_nullable
as String?,focusSkill: freezed == focusSkill ? _self.focusSkill : focusSkill // ignore: cast_nullable_to_non_nullable
as String?,recap: freezed == recap ? _self.recap : recap // ignore: cast_nullable_to_non_nullable
as String?,evidenceEligible: null == evidenceEligible ? _self.evidenceEligible : evidenceEligible // ignore: cast_nullable_to_non_nullable
as bool,independenceEligible: null == independenceEligible ? _self.independenceEligible : independenceEligible // ignore: cast_nullable_to_non_nullable
as bool,answerStatus: null == answerStatus ? _self.answerStatus : answerStatus // ignore: cast_nullable_to_non_nullable
as String,answerSource: null == answerSource ? _self.answerSource : answerSource // ignore: cast_nullable_to_non_nullable
as String,variantOutcome: freezed == variantOutcome ? _self.variantOutcome : variantOutcome // ignore: cast_nullable_to_non_nullable
as VariantOutcome?,
  ));
}
/// Create a copy of SessionOutcome
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$VariantOutcomeCopyWith<$Res>? get variantOutcome {
    if (_self.variantOutcome == null) {
    return null;
  }

  return $VariantOutcomeCopyWith<$Res>(_self.variantOutcome!, (value) {
    return _then(_self.copyWith(variantOutcome: value));
  });
}
}


/// Adds pattern-matching-related methods to [SessionOutcome].
extension SessionOutcomePatterns on SessionOutcome {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _SessionOutcome value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _SessionOutcome() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _SessionOutcome value)  $default,){
final _that = this;
switch (_that) {
case _SessionOutcome():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _SessionOutcome value)?  $default,){
final _that = this;
switch (_that) {
case _SessionOutcome() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( bool solved,  int hintsUsed,  int maxHintLevel,  int wrongAttempts,  bool? variantCorrect,  String? finalAnswer,  List<String> methodPoints,  List<String> knowledgePointIds,  ErrorCause? suggestedErrorCause,  String? diagnosis,  String? focusSkill,  String? recap,  bool evidenceEligible,  bool independenceEligible,  String answerStatus,  String answerSource,  VariantOutcome? variantOutcome)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _SessionOutcome() when $default != null:
return $default(_that.solved,_that.hintsUsed,_that.maxHintLevel,_that.wrongAttempts,_that.variantCorrect,_that.finalAnswer,_that.methodPoints,_that.knowledgePointIds,_that.suggestedErrorCause,_that.diagnosis,_that.focusSkill,_that.recap,_that.evidenceEligible,_that.independenceEligible,_that.answerStatus,_that.answerSource,_that.variantOutcome);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( bool solved,  int hintsUsed,  int maxHintLevel,  int wrongAttempts,  bool? variantCorrect,  String? finalAnswer,  List<String> methodPoints,  List<String> knowledgePointIds,  ErrorCause? suggestedErrorCause,  String? diagnosis,  String? focusSkill,  String? recap,  bool evidenceEligible,  bool independenceEligible,  String answerStatus,  String answerSource,  VariantOutcome? variantOutcome)  $default,) {final _that = this;
switch (_that) {
case _SessionOutcome():
return $default(_that.solved,_that.hintsUsed,_that.maxHintLevel,_that.wrongAttempts,_that.variantCorrect,_that.finalAnswer,_that.methodPoints,_that.knowledgePointIds,_that.suggestedErrorCause,_that.diagnosis,_that.focusSkill,_that.recap,_that.evidenceEligible,_that.independenceEligible,_that.answerStatus,_that.answerSource,_that.variantOutcome);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( bool solved,  int hintsUsed,  int maxHintLevel,  int wrongAttempts,  bool? variantCorrect,  String? finalAnswer,  List<String> methodPoints,  List<String> knowledgePointIds,  ErrorCause? suggestedErrorCause,  String? diagnosis,  String? focusSkill,  String? recap,  bool evidenceEligible,  bool independenceEligible,  String answerStatus,  String answerSource,  VariantOutcome? variantOutcome)?  $default,) {final _that = this;
switch (_that) {
case _SessionOutcome() when $default != null:
return $default(_that.solved,_that.hintsUsed,_that.maxHintLevel,_that.wrongAttempts,_that.variantCorrect,_that.finalAnswer,_that.methodPoints,_that.knowledgePointIds,_that.suggestedErrorCause,_that.diagnosis,_that.focusSkill,_that.recap,_that.evidenceEligible,_that.independenceEligible,_that.answerStatus,_that.answerSource,_that.variantOutcome);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _SessionOutcome extends SessionOutcome {
  const _SessionOutcome({required this.solved, required this.hintsUsed, required this.maxHintLevel, required this.wrongAttempts, this.variantCorrect, this.finalAnswer,  List<String> methodPoints = const <String>[],  List<String> knowledgePointIds = const <String>[], this.suggestedErrorCause, this.diagnosis, this.focusSkill, this.recap, this.evidenceEligible = true, this.independenceEligible = false, this.answerStatus = 'unverified', this.answerSource = 'legacy_or_missing', this.variantOutcome}): _methodPoints = methodPoints,_knowledgePointIds = knowledgePointIds,super._();
  factory _SessionOutcome.fromJson(Map<String, dynamic> json) => _$SessionOutcomeFromJson(json);

@override final  bool solved;
@override final  int hintsUsed;
@override final  int maxHintLevel;
@override final  int wrongAttempts;
@override final  bool? variantCorrect;
/// 讲题结束后才下发的标准答案与方法要点。
@override final  String? finalAnswer;
 final  List<String> _methodPoints;
@override@JsonKey() List<String> get methodPoints {
  if (_methodPoints is EqualUnmodifiableListView) return _methodPoints;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_methodPoints);
}

 final  List<String> _knowledgePointIds;
@override@JsonKey() List<String> get knowledgePointIds {
  if (_knowledgePointIds is EqualUnmodifiableListView) return _knowledgePointIds;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_knowledgePointIds);
}

@override final  ErrorCause? suggestedErrorCause;
/// 讲题中按答错推断的具体误解（不是审定的确认），一句学生听得懂的话（AI 生成）；只有答错过或看过 L3 以上提示时才有，
/// [suggestedErrorCause] 是它的错因类别（ai-protocol.md 4.7）。
@override final  String? diagnosis;
/// 这条误解落在哪个细分知识点上（收尾时从这道题的章级知识点里选、网关已校验）；
/// 客户端随错题存下，用来推一组针对这个误解的练习。
@override final  String? focusSkill;
/// 讲完时学生看到的那段收尾的话（AI 生成，两三句）：只有解出原题、收尾不是降级时才有；
/// 常写着原题答案，客户端随错题存下、揭开答案后才显示（ai-protocol.md 4.7）。
@override final  String? recap;
@override@JsonKey() final  bool evidenceEligible;
/// 帮助记录完整且无帮助时才为真。旧协议缺字段时不能推断独立完成。
@override@JsonKey() final  bool independenceEligible;
@override@JsonKey() final  String answerStatus;
@override@JsonKey() final  String answerSource;
@override final  VariantOutcome? variantOutcome;

/// Create a copy of SessionOutcome
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$SessionOutcomeCopyWith<_SessionOutcome> get copyWith => __$SessionOutcomeCopyWithImpl<_SessionOutcome>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$SessionOutcomeToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _SessionOutcome&&(identical(other.solved, solved) || other.solved == solved)&&(identical(other.hintsUsed, hintsUsed) || other.hintsUsed == hintsUsed)&&(identical(other.maxHintLevel, maxHintLevel) || other.maxHintLevel == maxHintLevel)&&(identical(other.wrongAttempts, wrongAttempts) || other.wrongAttempts == wrongAttempts)&&(identical(other.variantCorrect, variantCorrect) || other.variantCorrect == variantCorrect)&&(identical(other.finalAnswer, finalAnswer) || other.finalAnswer == finalAnswer)&&const DeepCollectionEquality().equals(other.methodPoints, _methodPoints)&&const DeepCollectionEquality().equals(other.knowledgePointIds, _knowledgePointIds)&&(identical(other.suggestedErrorCause, suggestedErrorCause) || other.suggestedErrorCause == suggestedErrorCause)&&(identical(other.diagnosis, diagnosis) || other.diagnosis == diagnosis)&&(identical(other.focusSkill, focusSkill) || other.focusSkill == focusSkill)&&(identical(other.recap, recap) || other.recap == recap)&&(identical(other.evidenceEligible, evidenceEligible) || other.evidenceEligible == evidenceEligible)&&(identical(other.independenceEligible, independenceEligible) || other.independenceEligible == independenceEligible)&&(identical(other.answerStatus, answerStatus) || other.answerStatus == answerStatus)&&(identical(other.answerSource, answerSource) || other.answerSource == answerSource)&&(identical(other.variantOutcome, variantOutcome) || other.variantOutcome == variantOutcome));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,solved,hintsUsed,maxHintLevel,wrongAttempts,variantCorrect,finalAnswer,const DeepCollectionEquality().hash(_methodPoints),const DeepCollectionEquality().hash(_knowledgePointIds),suggestedErrorCause,diagnosis,focusSkill,recap,evidenceEligible,independenceEligible,answerStatus,answerSource,variantOutcome);
}

@override
String toString() {
    return 'SessionOutcome(solved: $solved, hintsUsed: $hintsUsed, maxHintLevel: $maxHintLevel, wrongAttempts: $wrongAttempts, variantCorrect: $variantCorrect, finalAnswer: $finalAnswer, methodPoints: $methodPoints, knowledgePointIds: $knowledgePointIds, suggestedErrorCause: $suggestedErrorCause, diagnosis: $diagnosis, focusSkill: $focusSkill, recap: $recap, evidenceEligible: $evidenceEligible, independenceEligible: $independenceEligible, answerStatus: $answerStatus, answerSource: $answerSource, variantOutcome: $variantOutcome)';
}


}

/// @nodoc
abstract mixin class _$SessionOutcomeCopyWith<$Res> implements $SessionOutcomeCopyWith<$Res> {
  factory _$SessionOutcomeCopyWith(_SessionOutcome value, $Res Function(_SessionOutcome) _then) = __$SessionOutcomeCopyWithImpl;
@override @useResult
$Res call({
 bool solved, int hintsUsed, int maxHintLevel, int wrongAttempts, bool? variantCorrect, String? finalAnswer, List<String> methodPoints, List<String> knowledgePointIds, ErrorCause? suggestedErrorCause, String? diagnosis, String? focusSkill, String? recap, bool evidenceEligible, bool independenceEligible, String answerStatus, String answerSource, VariantOutcome? variantOutcome
});


@override $VariantOutcomeCopyWith<$Res>? get variantOutcome;

}
/// @nodoc
class __$SessionOutcomeCopyWithImpl<$Res>
    implements _$SessionOutcomeCopyWith<$Res> {
  __$SessionOutcomeCopyWithImpl(this._self, this._then);

  final _SessionOutcome _self;
  final $Res Function(_SessionOutcome) _then;

/// Create a copy of SessionOutcome
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? solved = null,Object? hintsUsed = null,Object? maxHintLevel = null,Object? wrongAttempts = null,Object? variantCorrect = freezed,Object? finalAnswer = freezed,Object? methodPoints = null,Object? knowledgePointIds = null,Object? suggestedErrorCause = freezed,Object? diagnosis = freezed,Object? focusSkill = freezed,Object? recap = freezed,Object? evidenceEligible = null,Object? independenceEligible = null,Object? answerStatus = null,Object? answerSource = null,Object? variantOutcome = freezed,}) {
  return _then(_SessionOutcome(
solved: null == solved ? _self.solved : solved // ignore: cast_nullable_to_non_nullable
as bool,hintsUsed: null == hintsUsed ? _self.hintsUsed : hintsUsed // ignore: cast_nullable_to_non_nullable
as int,maxHintLevel: null == maxHintLevel ? _self.maxHintLevel : maxHintLevel // ignore: cast_nullable_to_non_nullable
as int,wrongAttempts: null == wrongAttempts ? _self.wrongAttempts : wrongAttempts // ignore: cast_nullable_to_non_nullable
as int,variantCorrect: freezed == variantCorrect ? _self.variantCorrect : variantCorrect // ignore: cast_nullable_to_non_nullable
as bool?,finalAnswer: freezed == finalAnswer ? _self.finalAnswer : finalAnswer // ignore: cast_nullable_to_non_nullable
as String?,methodPoints: null == methodPoints ? _self._methodPoints : methodPoints // ignore: cast_nullable_to_non_nullable
as List<String>,knowledgePointIds: null == knowledgePointIds ? _self._knowledgePointIds : knowledgePointIds // ignore: cast_nullable_to_non_nullable
as List<String>,suggestedErrorCause: freezed == suggestedErrorCause ? _self.suggestedErrorCause : suggestedErrorCause // ignore: cast_nullable_to_non_nullable
as ErrorCause?,diagnosis: freezed == diagnosis ? _self.diagnosis : diagnosis // ignore: cast_nullable_to_non_nullable
as String?,focusSkill: freezed == focusSkill ? _self.focusSkill : focusSkill // ignore: cast_nullable_to_non_nullable
as String?,recap: freezed == recap ? _self.recap : recap // ignore: cast_nullable_to_non_nullable
as String?,evidenceEligible: null == evidenceEligible ? _self.evidenceEligible : evidenceEligible // ignore: cast_nullable_to_non_nullable
as bool,independenceEligible: null == independenceEligible ? _self.independenceEligible : independenceEligible // ignore: cast_nullable_to_non_nullable
as bool,answerStatus: null == answerStatus ? _self.answerStatus : answerStatus // ignore: cast_nullable_to_non_nullable
as String,answerSource: null == answerSource ? _self.answerSource : answerSource // ignore: cast_nullable_to_non_nullable
as String,variantOutcome: freezed == variantOutcome ? _self.variantOutcome : variantOutcome // ignore: cast_nullable_to_non_nullable
as VariantOutcome?,
  ));
}

/// Create a copy of SessionOutcome
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$VariantOutcomeCopyWith<$Res>? get variantOutcome {
    if (_self.variantOutcome == null) {
    return null;
  }

  return $VariantOutcomeCopyWith<$Res>(_self.variantOutcome!, (value) {
    return _then(_self.copyWith(variantOutcome: value));
  });
}
}


/// @nodoc
mixin _$VariantOutcome {

 Problem get problem; bool? get correct; int get hintsUsed; int get maxHintLevel; int get wrongAttempts; String? get finalAnswer; List<String> get methodPoints; bool get evidenceEligible; bool get independenceEligible; String get answerStatus;
/// Create a copy of VariantOutcome
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$VariantOutcomeCopyWith<VariantOutcome> get copyWith => _$VariantOutcomeCopyWithImpl<VariantOutcome>(this as VariantOutcome, _$identity);

  /// Serializes this VariantOutcome to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as VariantOutcome;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is VariantOutcome&&(identical(other.problem, _this.problem) || other.problem == _this.problem)&&(identical(other.correct, _this.correct) || other.correct == _this.correct)&&(identical(other.hintsUsed, _this.hintsUsed) || other.hintsUsed == _this.hintsUsed)&&(identical(other.maxHintLevel, _this.maxHintLevel) || other.maxHintLevel == _this.maxHintLevel)&&(identical(other.wrongAttempts, _this.wrongAttempts) || other.wrongAttempts == _this.wrongAttempts)&&(identical(other.finalAnswer, _this.finalAnswer) || other.finalAnswer == _this.finalAnswer)&&const DeepCollectionEquality().equals(other.methodPoints, _this.methodPoints)&&(identical(other.evidenceEligible, _this.evidenceEligible) || other.evidenceEligible == _this.evidenceEligible)&&(identical(other.independenceEligible, _this.independenceEligible) || other.independenceEligible == _this.independenceEligible)&&(identical(other.answerStatus, _this.answerStatus) || other.answerStatus == _this.answerStatus));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as VariantOutcome;
  return Object.hash(runtimeType,_this.problem,_this.correct,_this.hintsUsed,_this.maxHintLevel,_this.wrongAttempts,_this.finalAnswer,const DeepCollectionEquality().hash(_this.methodPoints),_this.evidenceEligible,_this.independenceEligible,_this.answerStatus);
}

@override
String toString() {
  final _this = this as VariantOutcome;
  return 'VariantOutcome(problem: ${_this.problem}, correct: ${_this.correct}, hintsUsed: ${_this.hintsUsed}, maxHintLevel: ${_this.maxHintLevel}, wrongAttempts: ${_this.wrongAttempts}, finalAnswer: ${_this.finalAnswer}, methodPoints: ${_this.methodPoints}, evidenceEligible: ${_this.evidenceEligible}, independenceEligible: ${_this.independenceEligible}, answerStatus: ${_this.answerStatus})';
}


}

/// @nodoc
abstract mixin class $VariantOutcomeCopyWith<$Res>  {
  factory $VariantOutcomeCopyWith(VariantOutcome value, $Res Function(VariantOutcome) _then) = _$VariantOutcomeCopyWithImpl;
@useResult
$Res call({
 Problem problem, bool? correct, int hintsUsed, int maxHintLevel, int wrongAttempts, String? finalAnswer, List<String> methodPoints, bool evidenceEligible, bool independenceEligible, String answerStatus
});


$ProblemCopyWith<$Res> get problem;

}
/// @nodoc
class _$VariantOutcomeCopyWithImpl<$Res>
    implements $VariantOutcomeCopyWith<$Res> {
  _$VariantOutcomeCopyWithImpl(this._self, this._then);

  final VariantOutcome _self;
  final $Res Function(VariantOutcome) _then;

/// Create a copy of VariantOutcome
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? problem = null,Object? correct = freezed,Object? hintsUsed = null,Object? maxHintLevel = null,Object? wrongAttempts = null,Object? finalAnswer = freezed,Object? methodPoints = null,Object? evidenceEligible = null,Object? independenceEligible = null,Object? answerStatus = null,}) {
  return _then(VariantOutcome(
problem: null == problem ? _self.problem : problem // ignore: cast_nullable_to_non_nullable
as Problem,correct: freezed == correct ? _self.correct : correct // ignore: cast_nullable_to_non_nullable
as bool?,hintsUsed: null == hintsUsed ? _self.hintsUsed : hintsUsed // ignore: cast_nullable_to_non_nullable
as int,maxHintLevel: null == maxHintLevel ? _self.maxHintLevel : maxHintLevel // ignore: cast_nullable_to_non_nullable
as int,wrongAttempts: null == wrongAttempts ? _self.wrongAttempts : wrongAttempts // ignore: cast_nullable_to_non_nullable
as int,finalAnswer: freezed == finalAnswer ? _self.finalAnswer : finalAnswer // ignore: cast_nullable_to_non_nullable
as String?,methodPoints: null == methodPoints ? _self.methodPoints : methodPoints // ignore: cast_nullable_to_non_nullable
as List<String>,evidenceEligible: null == evidenceEligible ? _self.evidenceEligible : evidenceEligible // ignore: cast_nullable_to_non_nullable
as bool,independenceEligible: null == independenceEligible ? _self.independenceEligible : independenceEligible // ignore: cast_nullable_to_non_nullable
as bool,answerStatus: null == answerStatus ? _self.answerStatus : answerStatus // ignore: cast_nullable_to_non_nullable
as String,
  ));
}
/// Create a copy of VariantOutcome
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$ProblemCopyWith<$Res> get problem {
  
  return $ProblemCopyWith<$Res>(_self.problem, (value) {
    return _then(_self.copyWith(problem: value));
  });
}
}


/// Adds pattern-matching-related methods to [VariantOutcome].
extension VariantOutcomePatterns on VariantOutcome {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _VariantOutcome value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _VariantOutcome() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _VariantOutcome value)  $default,){
final _that = this;
switch (_that) {
case _VariantOutcome():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _VariantOutcome value)?  $default,){
final _that = this;
switch (_that) {
case _VariantOutcome() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( Problem problem,  bool? correct,  int hintsUsed,  int maxHintLevel,  int wrongAttempts,  String? finalAnswer,  List<String> methodPoints,  bool evidenceEligible,  bool independenceEligible,  String answerStatus)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _VariantOutcome() when $default != null:
return $default(_that.problem,_that.correct,_that.hintsUsed,_that.maxHintLevel,_that.wrongAttempts,_that.finalAnswer,_that.methodPoints,_that.evidenceEligible,_that.independenceEligible,_that.answerStatus);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( Problem problem,  bool? correct,  int hintsUsed,  int maxHintLevel,  int wrongAttempts,  String? finalAnswer,  List<String> methodPoints,  bool evidenceEligible,  bool independenceEligible,  String answerStatus)  $default,) {final _that = this;
switch (_that) {
case _VariantOutcome():
return $default(_that.problem,_that.correct,_that.hintsUsed,_that.maxHintLevel,_that.wrongAttempts,_that.finalAnswer,_that.methodPoints,_that.evidenceEligible,_that.independenceEligible,_that.answerStatus);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( Problem problem,  bool? correct,  int hintsUsed,  int maxHintLevel,  int wrongAttempts,  String? finalAnswer,  List<String> methodPoints,  bool evidenceEligible,  bool independenceEligible,  String answerStatus)?  $default,) {final _that = this;
switch (_that) {
case _VariantOutcome() when $default != null:
return $default(_that.problem,_that.correct,_that.hintsUsed,_that.maxHintLevel,_that.wrongAttempts,_that.finalAnswer,_that.methodPoints,_that.evidenceEligible,_that.independenceEligible,_that.answerStatus);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _VariantOutcome implements VariantOutcome {
  const _VariantOutcome({required this.problem, this.correct, this.hintsUsed = 0, this.maxHintLevel = 0, this.wrongAttempts = 0, this.finalAnswer,  List<String> methodPoints = const <String>[], this.evidenceEligible = true, this.independenceEligible = false, this.answerStatus = 'unverified'}): _methodPoints = methodPoints;
  factory _VariantOutcome.fromJson(Map<String, dynamic> json) => _$VariantOutcomeFromJson(json);

@override final  Problem problem;
@override final  bool? correct;
@override@JsonKey() final  int hintsUsed;
@override@JsonKey() final  int maxHintLevel;
@override@JsonKey() final  int wrongAttempts;
@override final  String? finalAnswer;
 final  List<String> _methodPoints;
@override@JsonKey() List<String> get methodPoints {
  if (_methodPoints is EqualUnmodifiableListView) return _methodPoints;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_methodPoints);
}

@override@JsonKey() final  bool evidenceEligible;
@override@JsonKey() final  bool independenceEligible;
@override@JsonKey() final  String answerStatus;

/// Create a copy of VariantOutcome
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$VariantOutcomeCopyWith<_VariantOutcome> get copyWith => __$VariantOutcomeCopyWithImpl<_VariantOutcome>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$VariantOutcomeToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _VariantOutcome&&(identical(other.problem, problem) || other.problem == problem)&&(identical(other.correct, correct) || other.correct == correct)&&(identical(other.hintsUsed, hintsUsed) || other.hintsUsed == hintsUsed)&&(identical(other.maxHintLevel, maxHintLevel) || other.maxHintLevel == maxHintLevel)&&(identical(other.wrongAttempts, wrongAttempts) || other.wrongAttempts == wrongAttempts)&&(identical(other.finalAnswer, finalAnswer) || other.finalAnswer == finalAnswer)&&const DeepCollectionEquality().equals(other.methodPoints, _methodPoints)&&(identical(other.evidenceEligible, evidenceEligible) || other.evidenceEligible == evidenceEligible)&&(identical(other.independenceEligible, independenceEligible) || other.independenceEligible == independenceEligible)&&(identical(other.answerStatus, answerStatus) || other.answerStatus == answerStatus));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,problem,correct,hintsUsed,maxHintLevel,wrongAttempts,finalAnswer,const DeepCollectionEquality().hash(_methodPoints),evidenceEligible,independenceEligible,answerStatus);
}

@override
String toString() {
    return 'VariantOutcome(problem: $problem, correct: $correct, hintsUsed: $hintsUsed, maxHintLevel: $maxHintLevel, wrongAttempts: $wrongAttempts, finalAnswer: $finalAnswer, methodPoints: $methodPoints, evidenceEligible: $evidenceEligible, independenceEligible: $independenceEligible, answerStatus: $answerStatus)';
}


}

/// @nodoc
abstract mixin class _$VariantOutcomeCopyWith<$Res> implements $VariantOutcomeCopyWith<$Res> {
  factory _$VariantOutcomeCopyWith(_VariantOutcome value, $Res Function(_VariantOutcome) _then) = __$VariantOutcomeCopyWithImpl;
@override @useResult
$Res call({
 Problem problem, bool? correct, int hintsUsed, int maxHintLevel, int wrongAttempts, String? finalAnswer, List<String> methodPoints, bool evidenceEligible, bool independenceEligible, String answerStatus
});


@override $ProblemCopyWith<$Res> get problem;

}
/// @nodoc
class __$VariantOutcomeCopyWithImpl<$Res>
    implements _$VariantOutcomeCopyWith<$Res> {
  __$VariantOutcomeCopyWithImpl(this._self, this._then);

  final _VariantOutcome _self;
  final $Res Function(_VariantOutcome) _then;

/// Create a copy of VariantOutcome
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? problem = null,Object? correct = freezed,Object? hintsUsed = null,Object? maxHintLevel = null,Object? wrongAttempts = null,Object? finalAnswer = freezed,Object? methodPoints = null,Object? evidenceEligible = null,Object? independenceEligible = null,Object? answerStatus = null,}) {
  return _then(_VariantOutcome(
problem: null == problem ? _self.problem : problem // ignore: cast_nullable_to_non_nullable
as Problem,correct: freezed == correct ? _self.correct : correct // ignore: cast_nullable_to_non_nullable
as bool?,hintsUsed: null == hintsUsed ? _self.hintsUsed : hintsUsed // ignore: cast_nullable_to_non_nullable
as int,maxHintLevel: null == maxHintLevel ? _self.maxHintLevel : maxHintLevel // ignore: cast_nullable_to_non_nullable
as int,wrongAttempts: null == wrongAttempts ? _self.wrongAttempts : wrongAttempts // ignore: cast_nullable_to_non_nullable
as int,finalAnswer: freezed == finalAnswer ? _self.finalAnswer : finalAnswer // ignore: cast_nullable_to_non_nullable
as String?,methodPoints: null == methodPoints ? _self._methodPoints : methodPoints // ignore: cast_nullable_to_non_nullable
as List<String>,evidenceEligible: null == evidenceEligible ? _self.evidenceEligible : evidenceEligible // ignore: cast_nullable_to_non_nullable
as bool,independenceEligible: null == independenceEligible ? _self.independenceEligible : independenceEligible // ignore: cast_nullable_to_non_nullable
as bool,answerStatus: null == answerStatus ? _self.answerStatus : answerStatus // ignore: cast_nullable_to_non_nullable
as String,
  ));
}

/// Create a copy of VariantOutcome
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$ProblemCopyWith<$Res> get problem {
  
  return $ProblemCopyWith<$Res>(_self.problem, (value) {
    return _then(_self.copyWith(problem: value));
  });
}
}


/// @nodoc
mixin _$TutorKnowledgeState {

 String get knowledgePointId; double get mastery; double get evidenceCount;
/// Create a copy of TutorKnowledgeState
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$TutorKnowledgeStateCopyWith<TutorKnowledgeState> get copyWith => _$TutorKnowledgeStateCopyWithImpl<TutorKnowledgeState>(this as TutorKnowledgeState, _$identity);

  /// Serializes this TutorKnowledgeState to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as TutorKnowledgeState;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is TutorKnowledgeState&&(identical(other.knowledgePointId, _this.knowledgePointId) || other.knowledgePointId == _this.knowledgePointId)&&(identical(other.mastery, _this.mastery) || other.mastery == _this.mastery)&&(identical(other.evidenceCount, _this.evidenceCount) || other.evidenceCount == _this.evidenceCount));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as TutorKnowledgeState;
  return Object.hash(runtimeType,_this.knowledgePointId,_this.mastery,_this.evidenceCount);
}

@override
String toString() {
  final _this = this as TutorKnowledgeState;
  return 'TutorKnowledgeState(knowledgePointId: ${_this.knowledgePointId}, mastery: ${_this.mastery}, evidenceCount: ${_this.evidenceCount})';
}


}

/// @nodoc
abstract mixin class $TutorKnowledgeStateCopyWith<$Res>  {
  factory $TutorKnowledgeStateCopyWith(TutorKnowledgeState value, $Res Function(TutorKnowledgeState) _then) = _$TutorKnowledgeStateCopyWithImpl;
@useResult
$Res call({
 String knowledgePointId, double mastery, double evidenceCount
});




}
/// @nodoc
class _$TutorKnowledgeStateCopyWithImpl<$Res>
    implements $TutorKnowledgeStateCopyWith<$Res> {
  _$TutorKnowledgeStateCopyWithImpl(this._self, this._then);

  final TutorKnowledgeState _self;
  final $Res Function(TutorKnowledgeState) _then;

/// Create a copy of TutorKnowledgeState
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? knowledgePointId = null,Object? mastery = null,Object? evidenceCount = null,}) {
  return _then(TutorKnowledgeState(
knowledgePointId: null == knowledgePointId ? _self.knowledgePointId : knowledgePointId // ignore: cast_nullable_to_non_nullable
as String,mastery: null == mastery ? _self.mastery : mastery // ignore: cast_nullable_to_non_nullable
as double,evidenceCount: null == evidenceCount ? _self.evidenceCount : evidenceCount // ignore: cast_nullable_to_non_nullable
as double,
  ));
}

}


/// Adds pattern-matching-related methods to [TutorKnowledgeState].
extension TutorKnowledgeStatePatterns on TutorKnowledgeState {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _TutorKnowledgeState value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _TutorKnowledgeState() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _TutorKnowledgeState value)  $default,){
final _that = this;
switch (_that) {
case _TutorKnowledgeState():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _TutorKnowledgeState value)?  $default,){
final _that = this;
switch (_that) {
case _TutorKnowledgeState() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String knowledgePointId,  double mastery,  double evidenceCount)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _TutorKnowledgeState() when $default != null:
return $default(_that.knowledgePointId,_that.mastery,_that.evidenceCount);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String knowledgePointId,  double mastery,  double evidenceCount)  $default,) {final _that = this;
switch (_that) {
case _TutorKnowledgeState():
return $default(_that.knowledgePointId,_that.mastery,_that.evidenceCount);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String knowledgePointId,  double mastery,  double evidenceCount)?  $default,) {final _that = this;
switch (_that) {
case _TutorKnowledgeState() when $default != null:
return $default(_that.knowledgePointId,_that.mastery,_that.evidenceCount);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _TutorKnowledgeState implements TutorKnowledgeState {
  const _TutorKnowledgeState({required this.knowledgePointId, required this.mastery, required this.evidenceCount});
  factory _TutorKnowledgeState.fromJson(Map<String, dynamic> json) => _$TutorKnowledgeStateFromJson(json);

@override final  String knowledgePointId;
@override final  double mastery;
@override final  double evidenceCount;

/// Create a copy of TutorKnowledgeState
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$TutorKnowledgeStateCopyWith<_TutorKnowledgeState> get copyWith => __$TutorKnowledgeStateCopyWithImpl<_TutorKnowledgeState>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$TutorKnowledgeStateToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _TutorKnowledgeState&&(identical(other.knowledgePointId, knowledgePointId) || other.knowledgePointId == knowledgePointId)&&(identical(other.mastery, mastery) || other.mastery == mastery)&&(identical(other.evidenceCount, evidenceCount) || other.evidenceCount == evidenceCount));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,knowledgePointId,mastery,evidenceCount);
}

@override
String toString() {
    return 'TutorKnowledgeState(knowledgePointId: $knowledgePointId, mastery: $mastery, evidenceCount: $evidenceCount)';
}


}

/// @nodoc
abstract mixin class _$TutorKnowledgeStateCopyWith<$Res> implements $TutorKnowledgeStateCopyWith<$Res> {
  factory _$TutorKnowledgeStateCopyWith(_TutorKnowledgeState value, $Res Function(_TutorKnowledgeState) _then) = __$TutorKnowledgeStateCopyWithImpl;
@override @useResult
$Res call({
 String knowledgePointId, double mastery, double evidenceCount
});




}
/// @nodoc
class __$TutorKnowledgeStateCopyWithImpl<$Res>
    implements _$TutorKnowledgeStateCopyWith<$Res> {
  __$TutorKnowledgeStateCopyWithImpl(this._self, this._then);

  final _TutorKnowledgeState _self;
  final $Res Function(_TutorKnowledgeState) _then;

/// Create a copy of TutorKnowledgeState
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? knowledgePointId = null,Object? mastery = null,Object? evidenceCount = null,}) {
  return _then(_TutorKnowledgeState(
knowledgePointId: null == knowledgePointId ? _self.knowledgePointId : knowledgePointId // ignore: cast_nullable_to_non_nullable
as String,mastery: null == mastery ? _self.mastery : mastery // ignore: cast_nullable_to_non_nullable
as double,evidenceCount: null == evidenceCount ? _self.evidenceCount : evidenceCount // ignore: cast_nullable_to_non_nullable
as double,
  ));
}


}


/// @nodoc
mixin _$TutorConversationMessage {

 String get role; String get content;
/// Create a copy of TutorConversationMessage
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$TutorConversationMessageCopyWith<TutorConversationMessage> get copyWith => _$TutorConversationMessageCopyWithImpl<TutorConversationMessage>(this as TutorConversationMessage, _$identity);

  /// Serializes this TutorConversationMessage to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as TutorConversationMessage;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is TutorConversationMessage&&(identical(other.role, _this.role) || other.role == _this.role)&&(identical(other.content, _this.content) || other.content == _this.content));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as TutorConversationMessage;
  return Object.hash(runtimeType,_this.role,_this.content);
}

@override
String toString() {
  final _this = this as TutorConversationMessage;
  return 'TutorConversationMessage(role: ${_this.role}, content: ${_this.content})';
}


}

/// @nodoc
abstract mixin class $TutorConversationMessageCopyWith<$Res>  {
  factory $TutorConversationMessageCopyWith(TutorConversationMessage value, $Res Function(TutorConversationMessage) _then) = _$TutorConversationMessageCopyWithImpl;
@useResult
$Res call({
 String role, String content
});




}
/// @nodoc
class _$TutorConversationMessageCopyWithImpl<$Res>
    implements $TutorConversationMessageCopyWith<$Res> {
  _$TutorConversationMessageCopyWithImpl(this._self, this._then);

  final TutorConversationMessage _self;
  final $Res Function(TutorConversationMessage) _then;

/// Create a copy of TutorConversationMessage
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? role = null,Object? content = null,}) {
  return _then(TutorConversationMessage(
role: null == role ? _self.role : role // ignore: cast_nullable_to_non_nullable
as String,content: null == content ? _self.content : content // ignore: cast_nullable_to_non_nullable
as String,
  ));
}

}


/// Adds pattern-matching-related methods to [TutorConversationMessage].
extension TutorConversationMessagePatterns on TutorConversationMessage {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _TutorConversationMessage value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _TutorConversationMessage() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _TutorConversationMessage value)  $default,){
final _that = this;
switch (_that) {
case _TutorConversationMessage():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _TutorConversationMessage value)?  $default,){
final _that = this;
switch (_that) {
case _TutorConversationMessage() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String role,  String content)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _TutorConversationMessage() when $default != null:
return $default(_that.role,_that.content);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String role,  String content)  $default,) {final _that = this;
switch (_that) {
case _TutorConversationMessage():
return $default(_that.role,_that.content);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String role,  String content)?  $default,) {final _that = this;
switch (_that) {
case _TutorConversationMessage() when $default != null:
return $default(_that.role,_that.content);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _TutorConversationMessage implements TutorConversationMessage {
  const _TutorConversationMessage({required this.role, required this.content});
  factory _TutorConversationMessage.fromJson(Map<String, dynamic> json) => _$TutorConversationMessageFromJson(json);

@override final  String role;
@override final  String content;

/// Create a copy of TutorConversationMessage
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$TutorConversationMessageCopyWith<_TutorConversationMessage> get copyWith => __$TutorConversationMessageCopyWithImpl<_TutorConversationMessage>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$TutorConversationMessageToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _TutorConversationMessage&&(identical(other.role, role) || other.role == role)&&(identical(other.content, content) || other.content == content));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,role,content);
}

@override
String toString() {
    return 'TutorConversationMessage(role: $role, content: $content)';
}


}

/// @nodoc
abstract mixin class _$TutorConversationMessageCopyWith<$Res> implements $TutorConversationMessageCopyWith<$Res> {
  factory _$TutorConversationMessageCopyWith(_TutorConversationMessage value, $Res Function(_TutorConversationMessage) _then) = __$TutorConversationMessageCopyWithImpl;
@override @useResult
$Res call({
 String role, String content
});




}
/// @nodoc
class __$TutorConversationMessageCopyWithImpl<$Res>
    implements _$TutorConversationMessageCopyWith<$Res> {
  __$TutorConversationMessageCopyWithImpl(this._self, this._then);

  final _TutorConversationMessage _self;
  final $Res Function(_TutorConversationMessage) _then;

/// Create a copy of TutorConversationMessage
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? role = null,Object? content = null,}) {
  return _then(_TutorConversationMessage(
role: null == role ? _self.role : role // ignore: cast_nullable_to_non_nullable
as String,content: null == content ? _self.content : content // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}

StudentInput _$StudentInputFromJson(
  Map<String, dynamic> json
) {
        switch (json['type']) {
                  case 'text':
          return TextInput.fromJson(
            json
          );
                case 'number':
          return NumberInput.fromJson(
            json
          );
                case 'choice':
          return ChoiceInput.fromJson(
            json
          );
                case 'hint_request':
          return HintRequestInput.fromJson(
            json
          );
                case 'command':
          return CommandInput.fromJson(
            json
          );
        
          default:
            throw CheckedFromJsonException(
  json,
  'type',
  'StudentInput',
  'Invalid union type "${json['type']}"!'
);
        }
      
}

/// @nodoc
mixin _$StudentInput {



  /// Serializes this StudentInput to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is StudentInput);
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
    return 'StudentInput()';
}


}

/// @nodoc
class $StudentInputCopyWith<$Res>  {
$StudentInputCopyWith(StudentInput _, $Res Function(StudentInput) __);
}


/// Adds pattern-matching-related methods to [StudentInput].
extension StudentInputPatterns on StudentInput {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>({TResult Function( TextInput value)?  text,TResult Function( NumberInput value)?  number,TResult Function( ChoiceInput value)?  choice,TResult Function( HintRequestInput value)?  hintRequest,TResult Function( CommandInput value)?  command,required TResult orElse(),}){
final _that = this;
switch (_that) {
case TextInput() when text != null:
return text(_that);case NumberInput() when number != null:
return number(_that);case ChoiceInput() when choice != null:
return choice(_that);case HintRequestInput() when hintRequest != null:
return hintRequest(_that);case CommandInput() when command != null:
return command(_that);case _:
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

@optionalTypeArgs TResult map<TResult extends Object?>({required TResult Function( TextInput value)  text,required TResult Function( NumberInput value)  number,required TResult Function( ChoiceInput value)  choice,required TResult Function( HintRequestInput value)  hintRequest,required TResult Function( CommandInput value)  command,}){
final _that = this;
switch (_that) {
case TextInput():
return text(_that);case NumberInput():
return number(_that);case ChoiceInput():
return choice(_that);case HintRequestInput():
return hintRequest(_that);case CommandInput():
return command(_that);}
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>({TResult? Function( TextInput value)?  text,TResult? Function( NumberInput value)?  number,TResult? Function( ChoiceInput value)?  choice,TResult? Function( HintRequestInput value)?  hintRequest,TResult? Function( CommandInput value)?  command,}){
final _that = this;
switch (_that) {
case TextInput() when text != null:
return text(_that);case NumberInput() when number != null:
return number(_that);case ChoiceInput() when choice != null:
return choice(_that);case HintRequestInput() when hintRequest != null:
return hintRequest(_that);case CommandInput() when command != null:
return command(_that);case _:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>({TResult Function( String text)?  text,TResult Function( String value)?  number,TResult Function( String key)?  choice,TResult Function( int level)?  hintRequest,TResult Function( TutorCommand command,  String? focusText)?  command,required TResult orElse(),}) {final _that = this;
switch (_that) {
case TextInput() when text != null:
return text(_that.text);case NumberInput() when number != null:
return number(_that.value);case ChoiceInput() when choice != null:
return choice(_that.key);case HintRequestInput() when hintRequest != null:
return hintRequest(_that.level);case CommandInput() when command != null:
return command(_that.command,_that.focusText);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>({required TResult Function( String text)  text,required TResult Function( String value)  number,required TResult Function( String key)  choice,required TResult Function( int level)  hintRequest,required TResult Function( TutorCommand command,  String? focusText)  command,}) {final _that = this;
switch (_that) {
case TextInput():
return text(_that.text);case NumberInput():
return number(_that.value);case ChoiceInput():
return choice(_that.key);case HintRequestInput():
return hintRequest(_that.level);case CommandInput():
return command(_that.command,_that.focusText);}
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>({TResult? Function( String text)?  text,TResult? Function( String value)?  number,TResult? Function( String key)?  choice,TResult? Function( int level)?  hintRequest,TResult? Function( TutorCommand command,  String? focusText)?  command,}) {final _that = this;
switch (_that) {
case TextInput() when text != null:
return text(_that.text);case NumberInput() when number != null:
return number(_that.value);case ChoiceInput() when choice != null:
return choice(_that.key);case HintRequestInput() when hintRequest != null:
return hintRequest(_that.level);case CommandInput() when command != null:
return command(_that.command,_that.focusText);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class TextInput implements StudentInput {
  const TextInput({required this.text,  String? $type}): $type = $type ?? 'text';
  factory TextInput.fromJson(Map<String, dynamic> json) => _$TextInputFromJson(json);

 final  String text;

@JsonKey(name: 'type')
final String $type;


/// Create a copy of StudentInput
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$TextInputCopyWith<TextInput> get copyWith => _$TextInputCopyWithImpl<TextInput>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$TextInputToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is TextInput&&(identical(other.text, text) || other.text == text));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,text);
}

@override
String toString() {
    return 'StudentInput.text(text: $text)';
}


}

/// @nodoc
abstract mixin class $TextInputCopyWith<$Res> implements $StudentInputCopyWith<$Res> {
  factory $TextInputCopyWith(TextInput value, $Res Function(TextInput) _then) = _$TextInputCopyWithImpl;
@useResult
$Res call({
 String text
});




}
/// @nodoc
class _$TextInputCopyWithImpl<$Res>
    implements $TextInputCopyWith<$Res> {
  _$TextInputCopyWithImpl(this._self, this._then);

  final TextInput _self;
  final $Res Function(TextInput) _then;

/// Create a copy of StudentInput
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? text = null,}) {
  return _then(TextInput(
text: null == text ? _self.text : text // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}

/// @nodoc
@JsonSerializable()

class NumberInput implements StudentInput {
  const NumberInput({required this.value,  String? $type}): $type = $type ?? 'number';
  factory NumberInput.fromJson(Map<String, dynamic> json) => _$NumberInputFromJson(json);

 final  String value;

@JsonKey(name: 'type')
final String $type;


/// Create a copy of StudentInput
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$NumberInputCopyWith<NumberInput> get copyWith => _$NumberInputCopyWithImpl<NumberInput>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$NumberInputToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is NumberInput&&(identical(other.value, value) || other.value == value));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,value);
}

@override
String toString() {
    return 'StudentInput.number(value: $value)';
}


}

/// @nodoc
abstract mixin class $NumberInputCopyWith<$Res> implements $StudentInputCopyWith<$Res> {
  factory $NumberInputCopyWith(NumberInput value, $Res Function(NumberInput) _then) = _$NumberInputCopyWithImpl;
@useResult
$Res call({
 String value
});




}
/// @nodoc
class _$NumberInputCopyWithImpl<$Res>
    implements $NumberInputCopyWith<$Res> {
  _$NumberInputCopyWithImpl(this._self, this._then);

  final NumberInput _self;
  final $Res Function(NumberInput) _then;

/// Create a copy of StudentInput
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? value = null,}) {
  return _then(NumberInput(
value: null == value ? _self.value : value // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}

/// @nodoc
@JsonSerializable()

class ChoiceInput implements StudentInput {
  const ChoiceInput({required this.key,  String? $type}): $type = $type ?? 'choice';
  factory ChoiceInput.fromJson(Map<String, dynamic> json) => _$ChoiceInputFromJson(json);

 final  String key;

@JsonKey(name: 'type')
final String $type;


/// Create a copy of StudentInput
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$ChoiceInputCopyWith<ChoiceInput> get copyWith => _$ChoiceInputCopyWithImpl<ChoiceInput>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$ChoiceInputToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is ChoiceInput&&(identical(other.key, key) || other.key == key));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,key);
}

@override
String toString() {
    return 'StudentInput.choice(key: $key)';
}


}

/// @nodoc
abstract mixin class $ChoiceInputCopyWith<$Res> implements $StudentInputCopyWith<$Res> {
  factory $ChoiceInputCopyWith(ChoiceInput value, $Res Function(ChoiceInput) _then) = _$ChoiceInputCopyWithImpl;
@useResult
$Res call({
 String key
});




}
/// @nodoc
class _$ChoiceInputCopyWithImpl<$Res>
    implements $ChoiceInputCopyWith<$Res> {
  _$ChoiceInputCopyWithImpl(this._self, this._then);

  final ChoiceInput _self;
  final $Res Function(ChoiceInput) _then;

/// Create a copy of StudentInput
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? key = null,}) {
  return _then(ChoiceInput(
key: null == key ? _self.key : key // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}

/// @nodoc
@JsonSerializable()

class HintRequestInput implements StudentInput {
  const HintRequestInput({required this.level,  String? $type}): $type = $type ?? 'hint_request';
  factory HintRequestInput.fromJson(Map<String, dynamic> json) => _$HintRequestInputFromJson(json);

 final  int level;

@JsonKey(name: 'type')
final String $type;


/// Create a copy of StudentInput
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$HintRequestInputCopyWith<HintRequestInput> get copyWith => _$HintRequestInputCopyWithImpl<HintRequestInput>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$HintRequestInputToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is HintRequestInput&&(identical(other.level, level) || other.level == level));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,level);
}

@override
String toString() {
    return 'StudentInput.hintRequest(level: $level)';
}


}

/// @nodoc
abstract mixin class $HintRequestInputCopyWith<$Res> implements $StudentInputCopyWith<$Res> {
  factory $HintRequestInputCopyWith(HintRequestInput value, $Res Function(HintRequestInput) _then) = _$HintRequestInputCopyWithImpl;
@useResult
$Res call({
 int level
});




}
/// @nodoc
class _$HintRequestInputCopyWithImpl<$Res>
    implements $HintRequestInputCopyWith<$Res> {
  _$HintRequestInputCopyWithImpl(this._self, this._then);

  final HintRequestInput _self;
  final $Res Function(HintRequestInput) _then;

/// Create a copy of StudentInput
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? level = null,}) {
  return _then(HintRequestInput(
level: null == level ? _self.level : level // ignore: cast_nullable_to_non_nullable
as int,
  ));
}


}

/// @nodoc
@JsonSerializable()

class CommandInput implements StudentInput {
  const CommandInput({required this.command, this.focusText,  String? $type}): $type = $type ?? 'command';
  factory CommandInput.fromJson(Map<String, dynamic> json) => _$CommandInputFromJson(json);

 final  TutorCommand command;
 final  String? focusText;

@JsonKey(name: 'type')
final String $type;


/// Create a copy of StudentInput
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$CommandInputCopyWith<CommandInput> get copyWith => _$CommandInputCopyWithImpl<CommandInput>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$CommandInputToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is CommandInput&&(identical(other.command, command) || other.command == command)&&(identical(other.focusText, focusText) || other.focusText == focusText));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,command,focusText);
}

@override
String toString() {
    return 'StudentInput.command(command: $command, focusText: $focusText)';
}


}

/// @nodoc
abstract mixin class $CommandInputCopyWith<$Res> implements $StudentInputCopyWith<$Res> {
  factory $CommandInputCopyWith(CommandInput value, $Res Function(CommandInput) _then) = _$CommandInputCopyWithImpl;
@useResult
$Res call({
 TutorCommand command, String? focusText
});




}
/// @nodoc
class _$CommandInputCopyWithImpl<$Res>
    implements $CommandInputCopyWith<$Res> {
  _$CommandInputCopyWithImpl(this._self, this._then);

  final CommandInput _self;
  final $Res Function(CommandInput) _then;

/// Create a copy of StudentInput
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? command = null,Object? focusText = freezed,}) {
  return _then(CommandInput(
command: null == command ? _self.command : command // ignore: cast_nullable_to_non_nullable
as TutorCommand,focusText: freezed == focusText ? _self.focusText : focusText // ignore: cast_nullable_to_non_nullable
as String?,
  ));
}


}


/// @nodoc
mixin _$TutorActivity {

 String get id; String get skill; String get operation; String get state; String? get tool; String? get summary;
/// Create a copy of TutorActivity
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$TutorActivityCopyWith<TutorActivity> get copyWith => _$TutorActivityCopyWithImpl<TutorActivity>(this as TutorActivity, _$identity);

  /// Serializes this TutorActivity to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as TutorActivity;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is TutorActivity&&(identical(other.id, _this.id) || other.id == _this.id)&&(identical(other.skill, _this.skill) || other.skill == _this.skill)&&(identical(other.operation, _this.operation) || other.operation == _this.operation)&&(identical(other.state, _this.state) || other.state == _this.state)&&(identical(other.tool, _this.tool) || other.tool == _this.tool)&&(identical(other.summary, _this.summary) || other.summary == _this.summary));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as TutorActivity;
  return Object.hash(runtimeType,_this.id,_this.skill,_this.operation,_this.state,_this.tool,_this.summary);
}

@override
String toString() {
  final _this = this as TutorActivity;
  return 'TutorActivity(id: ${_this.id}, skill: ${_this.skill}, operation: ${_this.operation}, state: ${_this.state}, tool: ${_this.tool}, summary: ${_this.summary})';
}


}

/// @nodoc
abstract mixin class $TutorActivityCopyWith<$Res>  {
  factory $TutorActivityCopyWith(TutorActivity value, $Res Function(TutorActivity) _then) = _$TutorActivityCopyWithImpl;
@useResult
$Res call({
 String id, String skill, String operation, String state, String? tool, String? summary
});




}
/// @nodoc
class _$TutorActivityCopyWithImpl<$Res>
    implements $TutorActivityCopyWith<$Res> {
  _$TutorActivityCopyWithImpl(this._self, this._then);

  final TutorActivity _self;
  final $Res Function(TutorActivity) _then;

/// Create a copy of TutorActivity
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? id = null,Object? skill = null,Object? operation = null,Object? state = null,Object? tool = freezed,Object? summary = freezed,}) {
  return _then(TutorActivity(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,skill: null == skill ? _self.skill : skill // ignore: cast_nullable_to_non_nullable
as String,operation: null == operation ? _self.operation : operation // ignore: cast_nullable_to_non_nullable
as String,state: null == state ? _self.state : state // ignore: cast_nullable_to_non_nullable
as String,tool: freezed == tool ? _self.tool : tool // ignore: cast_nullable_to_non_nullable
as String?,summary: freezed == summary ? _self.summary : summary // ignore: cast_nullable_to_non_nullable
as String?,
  ));
}

}


/// Adds pattern-matching-related methods to [TutorActivity].
extension TutorActivityPatterns on TutorActivity {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _TutorActivity value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _TutorActivity() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _TutorActivity value)  $default,){
final _that = this;
switch (_that) {
case _TutorActivity():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _TutorActivity value)?  $default,){
final _that = this;
switch (_that) {
case _TutorActivity() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String id,  String skill,  String operation,  String state,  String? tool,  String? summary)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _TutorActivity() when $default != null:
return $default(_that.id,_that.skill,_that.operation,_that.state,_that.tool,_that.summary);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String id,  String skill,  String operation,  String state,  String? tool,  String? summary)  $default,) {final _that = this;
switch (_that) {
case _TutorActivity():
return $default(_that.id,_that.skill,_that.operation,_that.state,_that.tool,_that.summary);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String id,  String skill,  String operation,  String state,  String? tool,  String? summary)?  $default,) {final _that = this;
switch (_that) {
case _TutorActivity() when $default != null:
return $default(_that.id,_that.skill,_that.operation,_that.state,_that.tool,_that.summary);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _TutorActivity implements TutorActivity {
  const _TutorActivity({required this.id, required this.skill, required this.operation, required this.state, this.tool, this.summary});
  factory _TutorActivity.fromJson(Map<String, dynamic> json) => _$TutorActivityFromJson(json);

@override final  String id;
@override final  String skill;
@override final  String operation;
@override final  String state;
@override final  String? tool;
@override final  String? summary;

/// Create a copy of TutorActivity
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$TutorActivityCopyWith<_TutorActivity> get copyWith => __$TutorActivityCopyWithImpl<_TutorActivity>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$TutorActivityToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _TutorActivity&&(identical(other.id, id) || other.id == id)&&(identical(other.skill, skill) || other.skill == skill)&&(identical(other.operation, operation) || other.operation == operation)&&(identical(other.state, state) || other.state == state)&&(identical(other.tool, tool) || other.tool == tool)&&(identical(other.summary, summary) || other.summary == summary));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,id,skill,operation,state,tool,summary);
}

@override
String toString() {
    return 'TutorActivity(id: $id, skill: $skill, operation: $operation, state: $state, tool: $tool, summary: $summary)';
}


}

/// @nodoc
abstract mixin class _$TutorActivityCopyWith<$Res> implements $TutorActivityCopyWith<$Res> {
  factory _$TutorActivityCopyWith(_TutorActivity value, $Res Function(_TutorActivity) _then) = __$TutorActivityCopyWithImpl;
@override @useResult
$Res call({
 String id, String skill, String operation, String state, String? tool, String? summary
});




}
/// @nodoc
class __$TutorActivityCopyWithImpl<$Res>
    implements _$TutorActivityCopyWith<$Res> {
  __$TutorActivityCopyWithImpl(this._self, this._then);

  final _TutorActivity _self;
  final $Res Function(_TutorActivity) _then;

/// Create a copy of TutorActivity
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? id = null,Object? skill = null,Object? operation = null,Object? state = null,Object? tool = freezed,Object? summary = freezed,}) {
  return _then(_TutorActivity(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,skill: null == skill ? _self.skill : skill // ignore: cast_nullable_to_non_nullable
as String,operation: null == operation ? _self.operation : operation // ignore: cast_nullable_to_non_nullable
as String,state: null == state ? _self.state : state // ignore: cast_nullable_to_non_nullable
as String,tool: freezed == tool ? _self.tool : tool // ignore: cast_nullable_to_non_nullable
as String?,summary: freezed == summary ? _self.summary : summary // ignore: cast_nullable_to_non_nullable
as String?,
  ));
}


}

TutorEvent _$TutorEventFromJson(
  Map<String, dynamic> json
) {
        switch (json['event']) {
                  case 'turn_started':
          return TurnStarted.fromJson(
            json
          );
                case 'status':
          return StatusEvent.fromJson(
            json
          );
                case 'block_started':
          return BlockStarted.fromJson(
            json
          );
                case 'block_delta':
          return BlockDelta.fromJson(
            json
          );
                case 'block_completed':
          return BlockCompleted.fromJson(
            json
          );
                case 'turn_completed':
          return TurnCompleted.fromJson(
            json
          );
                case 'error':
          return TutorErrorEvent.fromJson(
            json
          );
        
          default:
            return UnknownTutorEvent.fromJson(
  json
);
        }
      
}

/// @nodoc
mixin _$TutorEvent {



  /// Serializes this TutorEvent to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is TutorEvent);
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
    return 'TutorEvent()';
}


}

/// @nodoc
class $TutorEventCopyWith<$Res>  {
$TutorEventCopyWith(TutorEvent _, $Res Function(TutorEvent) __);
}


/// Adds pattern-matching-related methods to [TutorEvent].
extension TutorEventPatterns on TutorEvent {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>({TResult Function( TurnStarted value)?  turnStarted,TResult Function( StatusEvent value)?  status,TResult Function( BlockStarted value)?  blockStarted,TResult Function( BlockDelta value)?  blockDelta,TResult Function( BlockCompleted value)?  blockCompleted,TResult Function( TurnCompleted value)?  turnCompleted,TResult Function( TutorErrorEvent value)?  error,TResult Function( UnknownTutorEvent value)?  unknown,required TResult orElse(),}){
final _that = this;
switch (_that) {
case TurnStarted() when turnStarted != null:
return turnStarted(_that);case StatusEvent() when status != null:
return status(_that);case BlockStarted() when blockStarted != null:
return blockStarted(_that);case BlockDelta() when blockDelta != null:
return blockDelta(_that);case BlockCompleted() when blockCompleted != null:
return blockCompleted(_that);case TurnCompleted() when turnCompleted != null:
return turnCompleted(_that);case TutorErrorEvent() when error != null:
return error(_that);case UnknownTutorEvent() when unknown != null:
return unknown(_that);case _:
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

@optionalTypeArgs TResult map<TResult extends Object?>({required TResult Function( TurnStarted value)  turnStarted,required TResult Function( StatusEvent value)  status,required TResult Function( BlockStarted value)  blockStarted,required TResult Function( BlockDelta value)  blockDelta,required TResult Function( BlockCompleted value)  blockCompleted,required TResult Function( TurnCompleted value)  turnCompleted,required TResult Function( TutorErrorEvent value)  error,required TResult Function( UnknownTutorEvent value)  unknown,}){
final _that = this;
switch (_that) {
case TurnStarted():
return turnStarted(_that);case StatusEvent():
return status(_that);case BlockStarted():
return blockStarted(_that);case BlockDelta():
return blockDelta(_that);case BlockCompleted():
return blockCompleted(_that);case TurnCompleted():
return turnCompleted(_that);case TutorErrorEvent():
return error(_that);case UnknownTutorEvent():
return unknown(_that);}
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>({TResult? Function( TurnStarted value)?  turnStarted,TResult? Function( StatusEvent value)?  status,TResult? Function( BlockStarted value)?  blockStarted,TResult? Function( BlockDelta value)?  blockDelta,TResult? Function( BlockCompleted value)?  blockCompleted,TResult? Function( TurnCompleted value)?  turnCompleted,TResult? Function( TutorErrorEvent value)?  error,TResult? Function( UnknownTutorEvent value)?  unknown,}){
final _that = this;
switch (_that) {
case TurnStarted() when turnStarted != null:
return turnStarted(_that);case StatusEvent() when status != null:
return status(_that);case BlockStarted() when blockStarted != null:
return blockStarted(_that);case BlockDelta() when blockDelta != null:
return blockDelta(_that);case BlockCompleted() when blockCompleted != null:
return blockCompleted(_that);case TurnCompleted() when turnCompleted != null:
return turnCompleted(_that);case TutorErrorEvent() when error != null:
return error(_that);case UnknownTutorEvent() when unknown != null:
return unknown(_that);case _:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>({TResult Function( String turnId,  TutorPhase? phase,  String? status)?  turnStarted,TResult Function( String turnId,  String text,  TutorActivity? activity)?  status,TResult Function( String turnId,  String blockId,  String blockType,  int? level,  FeedbackTone? tone)?  blockStarted,TResult Function( String turnId,  String blockId,  String delta)?  blockDelta,TResult Function( String turnId,  TutorBlock block)?  blockCompleted,TResult Function( String turnId,  TutorPhase phase,  AwaitingInput awaiting,  HintState hint,  TutorProgress? progress,  SessionOutcome? outcome)?  turnCompleted,TResult Function( String code,  String message,  bool retryable)?  error,TResult Function()?  unknown,required TResult orElse(),}) {final _that = this;
switch (_that) {
case TurnStarted() when turnStarted != null:
return turnStarted(_that.turnId,_that.phase,_that.status);case StatusEvent() when status != null:
return status(_that.turnId,_that.text,_that.activity);case BlockStarted() when blockStarted != null:
return blockStarted(_that.turnId,_that.blockId,_that.blockType,_that.level,_that.tone);case BlockDelta() when blockDelta != null:
return blockDelta(_that.turnId,_that.blockId,_that.delta);case BlockCompleted() when blockCompleted != null:
return blockCompleted(_that.turnId,_that.block);case TurnCompleted() when turnCompleted != null:
return turnCompleted(_that.turnId,_that.phase,_that.awaiting,_that.hint,_that.progress,_that.outcome);case TutorErrorEvent() when error != null:
return error(_that.code,_that.message,_that.retryable);case UnknownTutorEvent() when unknown != null:
return unknown();case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>({required TResult Function( String turnId,  TutorPhase? phase,  String? status)  turnStarted,required TResult Function( String turnId,  String text,  TutorActivity? activity)  status,required TResult Function( String turnId,  String blockId,  String blockType,  int? level,  FeedbackTone? tone)  blockStarted,required TResult Function( String turnId,  String blockId,  String delta)  blockDelta,required TResult Function( String turnId,  TutorBlock block)  blockCompleted,required TResult Function( String turnId,  TutorPhase phase,  AwaitingInput awaiting,  HintState hint,  TutorProgress? progress,  SessionOutcome? outcome)  turnCompleted,required TResult Function( String code,  String message,  bool retryable)  error,required TResult Function()  unknown,}) {final _that = this;
switch (_that) {
case TurnStarted():
return turnStarted(_that.turnId,_that.phase,_that.status);case StatusEvent():
return status(_that.turnId,_that.text,_that.activity);case BlockStarted():
return blockStarted(_that.turnId,_that.blockId,_that.blockType,_that.level,_that.tone);case BlockDelta():
return blockDelta(_that.turnId,_that.blockId,_that.delta);case BlockCompleted():
return blockCompleted(_that.turnId,_that.block);case TurnCompleted():
return turnCompleted(_that.turnId,_that.phase,_that.awaiting,_that.hint,_that.progress,_that.outcome);case TutorErrorEvent():
return error(_that.code,_that.message,_that.retryable);case UnknownTutorEvent():
return unknown();}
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>({TResult? Function( String turnId,  TutorPhase? phase,  String? status)?  turnStarted,TResult? Function( String turnId,  String text,  TutorActivity? activity)?  status,TResult? Function( String turnId,  String blockId,  String blockType,  int? level,  FeedbackTone? tone)?  blockStarted,TResult? Function( String turnId,  String blockId,  String delta)?  blockDelta,TResult? Function( String turnId,  TutorBlock block)?  blockCompleted,TResult? Function( String turnId,  TutorPhase phase,  AwaitingInput awaiting,  HintState hint,  TutorProgress? progress,  SessionOutcome? outcome)?  turnCompleted,TResult? Function( String code,  String message,  bool retryable)?  error,TResult? Function()?  unknown,}) {final _that = this;
switch (_that) {
case TurnStarted() when turnStarted != null:
return turnStarted(_that.turnId,_that.phase,_that.status);case StatusEvent() when status != null:
return status(_that.turnId,_that.text,_that.activity);case BlockStarted() when blockStarted != null:
return blockStarted(_that.turnId,_that.blockId,_that.blockType,_that.level,_that.tone);case BlockDelta() when blockDelta != null:
return blockDelta(_that.turnId,_that.blockId,_that.delta);case BlockCompleted() when blockCompleted != null:
return blockCompleted(_that.turnId,_that.block);case TurnCompleted() when turnCompleted != null:
return turnCompleted(_that.turnId,_that.phase,_that.awaiting,_that.hint,_that.progress,_that.outcome);case TutorErrorEvent() when error != null:
return error(_that.code,_that.message,_that.retryable);case UnknownTutorEvent() when unknown != null:
return unknown();case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class TurnStarted implements TutorEvent {
  const TurnStarted({required this.turnId, this.phase, this.status,  String? $type}): $type = $type ?? 'turn_started';
  factory TurnStarted.fromJson(Map<String, dynamic> json) => _$TurnStartedFromJson(json);

 final  String turnId;
 final  TutorPhase? phase;
/// 给学生看的进度说明，例如"正在看题…"。
 final  String? status;

@JsonKey(name: 'event')
final String $type;


/// Create a copy of TutorEvent
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$TurnStartedCopyWith<TurnStarted> get copyWith => _$TurnStartedCopyWithImpl<TurnStarted>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$TurnStartedToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is TurnStarted&&(identical(other.turnId, turnId) || other.turnId == turnId)&&(identical(other.phase, phase) || other.phase == phase)&&(identical(other.status, status) || other.status == status));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,turnId,phase,status);
}

@override
String toString() {
    return 'TutorEvent.turnStarted(turnId: $turnId, phase: $phase, status: $status)';
}


}

/// @nodoc
abstract mixin class $TurnStartedCopyWith<$Res> implements $TutorEventCopyWith<$Res> {
  factory $TurnStartedCopyWith(TurnStarted value, $Res Function(TurnStarted) _then) = _$TurnStartedCopyWithImpl;
@useResult
$Res call({
 String turnId, TutorPhase? phase, String? status
});




}
/// @nodoc
class _$TurnStartedCopyWithImpl<$Res>
    implements $TurnStartedCopyWith<$Res> {
  _$TurnStartedCopyWithImpl(this._self, this._then);

  final TurnStarted _self;
  final $Res Function(TurnStarted) _then;

/// Create a copy of TutorEvent
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? turnId = null,Object? phase = freezed,Object? status = freezed,}) {
  return _then(TurnStarted(
turnId: null == turnId ? _self.turnId : turnId // ignore: cast_nullable_to_non_nullable
as String,phase: freezed == phase ? _self.phase : phase // ignore: cast_nullable_to_non_nullable
as TutorPhase?,status: freezed == status ? _self.status : status // ignore: cast_nullable_to_non_nullable
as String?,
  ));
}


}

/// @nodoc
@JsonSerializable()

class StatusEvent implements TutorEvent {
  const StatusEvent({required this.turnId, required this.text, this.activity,  String? $type}): $type = $type ?? 'status';
  factory StatusEvent.fromJson(Map<String, dynamic> json) => _$StatusEventFromJson(json);

 final  String turnId;
 final  String text;
 final  TutorActivity? activity;

@JsonKey(name: 'event')
final String $type;


/// Create a copy of TutorEvent
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$StatusEventCopyWith<StatusEvent> get copyWith => _$StatusEventCopyWithImpl<StatusEvent>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$StatusEventToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is StatusEvent&&(identical(other.turnId, turnId) || other.turnId == turnId)&&(identical(other.text, text) || other.text == text)&&(identical(other.activity, activity) || other.activity == activity));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,turnId,text,activity);
}

@override
String toString() {
    return 'TutorEvent.status(turnId: $turnId, text: $text, activity: $activity)';
}


}

/// @nodoc
abstract mixin class $StatusEventCopyWith<$Res> implements $TutorEventCopyWith<$Res> {
  factory $StatusEventCopyWith(StatusEvent value, $Res Function(StatusEvent) _then) = _$StatusEventCopyWithImpl;
@useResult
$Res call({
 String turnId, String text, TutorActivity? activity
});


$TutorActivityCopyWith<$Res>? get activity;

}
/// @nodoc
class _$StatusEventCopyWithImpl<$Res>
    implements $StatusEventCopyWith<$Res> {
  _$StatusEventCopyWithImpl(this._self, this._then);

  final StatusEvent _self;
  final $Res Function(StatusEvent) _then;

/// Create a copy of TutorEvent
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? turnId = null,Object? text = null,Object? activity = freezed,}) {
  return _then(StatusEvent(
turnId: null == turnId ? _self.turnId : turnId // ignore: cast_nullable_to_non_nullable
as String,text: null == text ? _self.text : text // ignore: cast_nullable_to_non_nullable
as String,activity: freezed == activity ? _self.activity : activity // ignore: cast_nullable_to_non_nullable
as TutorActivity?,
  ));
}

/// Create a copy of TutorEvent
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$TutorActivityCopyWith<$Res>? get activity {
    if (_self.activity == null) {
    return null;
  }

  return $TutorActivityCopyWith<$Res>(_self.activity!, (value) {
    return _then(_self.copyWith(activity: value));
  });
}
}

/// @nodoc
@JsonSerializable()

class BlockStarted implements TutorEvent {
  const BlockStarted({required this.turnId, required this.blockId, required this.blockType, this.level, this.tone,  String? $type}): $type = $type ?? 'block_started';
  factory BlockStarted.fromJson(Map<String, dynamic> json) => _$BlockStartedFromJson(json);

 final  String turnId;
 final  String blockId;
 final  String blockType;
 final  int? level;
 final  FeedbackTone? tone;

@JsonKey(name: 'event')
final String $type;


/// Create a copy of TutorEvent
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$BlockStartedCopyWith<BlockStarted> get copyWith => _$BlockStartedCopyWithImpl<BlockStarted>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$BlockStartedToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is BlockStarted&&(identical(other.turnId, turnId) || other.turnId == turnId)&&(identical(other.blockId, blockId) || other.blockId == blockId)&&(identical(other.blockType, blockType) || other.blockType == blockType)&&(identical(other.level, level) || other.level == level)&&(identical(other.tone, tone) || other.tone == tone));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,turnId,blockId,blockType,level,tone);
}

@override
String toString() {
    return 'TutorEvent.blockStarted(turnId: $turnId, blockId: $blockId, blockType: $blockType, level: $level, tone: $tone)';
}


}

/// @nodoc
abstract mixin class $BlockStartedCopyWith<$Res> implements $TutorEventCopyWith<$Res> {
  factory $BlockStartedCopyWith(BlockStarted value, $Res Function(BlockStarted) _then) = _$BlockStartedCopyWithImpl;
@useResult
$Res call({
 String turnId, String blockId, String blockType, int? level, FeedbackTone? tone
});




}
/// @nodoc
class _$BlockStartedCopyWithImpl<$Res>
    implements $BlockStartedCopyWith<$Res> {
  _$BlockStartedCopyWithImpl(this._self, this._then);

  final BlockStarted _self;
  final $Res Function(BlockStarted) _then;

/// Create a copy of TutorEvent
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? turnId = null,Object? blockId = null,Object? blockType = null,Object? level = freezed,Object? tone = freezed,}) {
  return _then(BlockStarted(
turnId: null == turnId ? _self.turnId : turnId // ignore: cast_nullable_to_non_nullable
as String,blockId: null == blockId ? _self.blockId : blockId // ignore: cast_nullable_to_non_nullable
as String,blockType: null == blockType ? _self.blockType : blockType // ignore: cast_nullable_to_non_nullable
as String,level: freezed == level ? _self.level : level // ignore: cast_nullable_to_non_nullable
as int?,tone: freezed == tone ? _self.tone : tone // ignore: cast_nullable_to_non_nullable
as FeedbackTone?,
  ));
}


}

/// @nodoc
@JsonSerializable()

class BlockDelta implements TutorEvent {
  const BlockDelta({required this.turnId, required this.blockId, required this.delta,  String? $type}): $type = $type ?? 'block_delta';
  factory BlockDelta.fromJson(Map<String, dynamic> json) => _$BlockDeltaFromJson(json);

 final  String turnId;
 final  String blockId;
 final  String delta;

@JsonKey(name: 'event')
final String $type;


/// Create a copy of TutorEvent
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$BlockDeltaCopyWith<BlockDelta> get copyWith => _$BlockDeltaCopyWithImpl<BlockDelta>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$BlockDeltaToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is BlockDelta&&(identical(other.turnId, turnId) || other.turnId == turnId)&&(identical(other.blockId, blockId) || other.blockId == blockId)&&(identical(other.delta, delta) || other.delta == delta));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,turnId,blockId,delta);
}

@override
String toString() {
    return 'TutorEvent.blockDelta(turnId: $turnId, blockId: $blockId, delta: $delta)';
}


}

/// @nodoc
abstract mixin class $BlockDeltaCopyWith<$Res> implements $TutorEventCopyWith<$Res> {
  factory $BlockDeltaCopyWith(BlockDelta value, $Res Function(BlockDelta) _then) = _$BlockDeltaCopyWithImpl;
@useResult
$Res call({
 String turnId, String blockId, String delta
});




}
/// @nodoc
class _$BlockDeltaCopyWithImpl<$Res>
    implements $BlockDeltaCopyWith<$Res> {
  _$BlockDeltaCopyWithImpl(this._self, this._then);

  final BlockDelta _self;
  final $Res Function(BlockDelta) _then;

/// Create a copy of TutorEvent
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? turnId = null,Object? blockId = null,Object? delta = null,}) {
  return _then(BlockDelta(
turnId: null == turnId ? _self.turnId : turnId // ignore: cast_nullable_to_non_nullable
as String,blockId: null == blockId ? _self.blockId : blockId // ignore: cast_nullable_to_non_nullable
as String,delta: null == delta ? _self.delta : delta // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}

/// @nodoc
@JsonSerializable()

class BlockCompleted implements TutorEvent {
  const BlockCompleted({required this.turnId, required this.block,  String? $type}): $type = $type ?? 'block_completed';
  factory BlockCompleted.fromJson(Map<String, dynamic> json) => _$BlockCompletedFromJson(json);

 final  String turnId;
 final  TutorBlock block;

@JsonKey(name: 'event')
final String $type;


/// Create a copy of TutorEvent
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$BlockCompletedCopyWith<BlockCompleted> get copyWith => _$BlockCompletedCopyWithImpl<BlockCompleted>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$BlockCompletedToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is BlockCompleted&&(identical(other.turnId, turnId) || other.turnId == turnId)&&(identical(other.block, block) || other.block == block));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,turnId,block);
}

@override
String toString() {
    return 'TutorEvent.blockCompleted(turnId: $turnId, block: $block)';
}


}

/// @nodoc
abstract mixin class $BlockCompletedCopyWith<$Res> implements $TutorEventCopyWith<$Res> {
  factory $BlockCompletedCopyWith(BlockCompleted value, $Res Function(BlockCompleted) _then) = _$BlockCompletedCopyWithImpl;
@useResult
$Res call({
 String turnId, TutorBlock block
});


$TutorBlockCopyWith<$Res> get block;

}
/// @nodoc
class _$BlockCompletedCopyWithImpl<$Res>
    implements $BlockCompletedCopyWith<$Res> {
  _$BlockCompletedCopyWithImpl(this._self, this._then);

  final BlockCompleted _self;
  final $Res Function(BlockCompleted) _then;

/// Create a copy of TutorEvent
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? turnId = null,Object? block = null,}) {
  return _then(BlockCompleted(
turnId: null == turnId ? _self.turnId : turnId // ignore: cast_nullable_to_non_nullable
as String,block: null == block ? _self.block : block // ignore: cast_nullable_to_non_nullable
as TutorBlock,
  ));
}

/// Create a copy of TutorEvent
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$TutorBlockCopyWith<$Res> get block {
  
  return $TutorBlockCopyWith<$Res>(_self.block, (value) {
    return _then(_self.copyWith(block: value));
  });
}
}

/// @nodoc
@JsonSerializable()

class TurnCompleted implements TutorEvent {
  const TurnCompleted({required this.turnId, required this.phase, required this.awaiting, required this.hint, this.progress, this.outcome,  String? $type}): $type = $type ?? 'turn_completed';
  factory TurnCompleted.fromJson(Map<String, dynamic> json) => _$TurnCompletedFromJson(json);

 final  String turnId;
 final  TutorPhase phase;
 final  AwaitingInput awaiting;
 final  HintState hint;
 final  TutorProgress? progress;
 final  SessionOutcome? outcome;

@JsonKey(name: 'event')
final String $type;


/// Create a copy of TutorEvent
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$TurnCompletedCopyWith<TurnCompleted> get copyWith => _$TurnCompletedCopyWithImpl<TurnCompleted>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$TurnCompletedToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is TurnCompleted&&(identical(other.turnId, turnId) || other.turnId == turnId)&&(identical(other.phase, phase) || other.phase == phase)&&(identical(other.awaiting, awaiting) || other.awaiting == awaiting)&&(identical(other.hint, hint) || other.hint == hint)&&(identical(other.progress, progress) || other.progress == progress)&&(identical(other.outcome, outcome) || other.outcome == outcome));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,turnId,phase,awaiting,hint,progress,outcome);
}

@override
String toString() {
    return 'TutorEvent.turnCompleted(turnId: $turnId, phase: $phase, awaiting: $awaiting, hint: $hint, progress: $progress, outcome: $outcome)';
}


}

/// @nodoc
abstract mixin class $TurnCompletedCopyWith<$Res> implements $TutorEventCopyWith<$Res> {
  factory $TurnCompletedCopyWith(TurnCompleted value, $Res Function(TurnCompleted) _then) = _$TurnCompletedCopyWithImpl;
@useResult
$Res call({
 String turnId, TutorPhase phase, AwaitingInput awaiting, HintState hint, TutorProgress? progress, SessionOutcome? outcome
});


$AwaitingInputCopyWith<$Res> get awaiting;$HintStateCopyWith<$Res> get hint;$TutorProgressCopyWith<$Res>? get progress;$SessionOutcomeCopyWith<$Res>? get outcome;

}
/// @nodoc
class _$TurnCompletedCopyWithImpl<$Res>
    implements $TurnCompletedCopyWith<$Res> {
  _$TurnCompletedCopyWithImpl(this._self, this._then);

  final TurnCompleted _self;
  final $Res Function(TurnCompleted) _then;

/// Create a copy of TutorEvent
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? turnId = null,Object? phase = null,Object? awaiting = null,Object? hint = null,Object? progress = freezed,Object? outcome = freezed,}) {
  return _then(TurnCompleted(
turnId: null == turnId ? _self.turnId : turnId // ignore: cast_nullable_to_non_nullable
as String,phase: null == phase ? _self.phase : phase // ignore: cast_nullable_to_non_nullable
as TutorPhase,awaiting: null == awaiting ? _self.awaiting : awaiting // ignore: cast_nullable_to_non_nullable
as AwaitingInput,hint: null == hint ? _self.hint : hint // ignore: cast_nullable_to_non_nullable
as HintState,progress: freezed == progress ? _self.progress : progress // ignore: cast_nullable_to_non_nullable
as TutorProgress?,outcome: freezed == outcome ? _self.outcome : outcome // ignore: cast_nullable_to_non_nullable
as SessionOutcome?,
  ));
}

/// Create a copy of TutorEvent
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$AwaitingInputCopyWith<$Res> get awaiting {
  
  return $AwaitingInputCopyWith<$Res>(_self.awaiting, (value) {
    return _then(_self.copyWith(awaiting: value));
  });
}/// Create a copy of TutorEvent
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$HintStateCopyWith<$Res> get hint {
  
  return $HintStateCopyWith<$Res>(_self.hint, (value) {
    return _then(_self.copyWith(hint: value));
  });
}/// Create a copy of TutorEvent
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
}/// Create a copy of TutorEvent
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
}
}

/// @nodoc
@JsonSerializable()

class TutorErrorEvent implements TutorEvent {
  const TutorErrorEvent({required this.code, required this.message, this.retryable = false,  String? $type}): $type = $type ?? 'error';
  factory TutorErrorEvent.fromJson(Map<String, dynamic> json) => _$TutorErrorEventFromJson(json);

 final  String code;
 final  String message;
@JsonKey() final  bool retryable;

@JsonKey(name: 'event')
final String $type;


/// Create a copy of TutorEvent
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$TutorErrorEventCopyWith<TutorErrorEvent> get copyWith => _$TutorErrorEventCopyWithImpl<TutorErrorEvent>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$TutorErrorEventToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is TutorErrorEvent&&(identical(other.code, code) || other.code == code)&&(identical(other.message, message) || other.message == message)&&(identical(other.retryable, retryable) || other.retryable == retryable));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,code,message,retryable);
}

@override
String toString() {
    return 'TutorEvent.error(code: $code, message: $message, retryable: $retryable)';
}


}

/// @nodoc
abstract mixin class $TutorErrorEventCopyWith<$Res> implements $TutorEventCopyWith<$Res> {
  factory $TutorErrorEventCopyWith(TutorErrorEvent value, $Res Function(TutorErrorEvent) _then) = _$TutorErrorEventCopyWithImpl;
@useResult
$Res call({
 String code, String message, bool retryable
});




}
/// @nodoc
class _$TutorErrorEventCopyWithImpl<$Res>
    implements $TutorErrorEventCopyWith<$Res> {
  _$TutorErrorEventCopyWithImpl(this._self, this._then);

  final TutorErrorEvent _self;
  final $Res Function(TutorErrorEvent) _then;

/// Create a copy of TutorEvent
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? code = null,Object? message = null,Object? retryable = null,}) {
  return _then(TutorErrorEvent(
code: null == code ? _self.code : code // ignore: cast_nullable_to_non_nullable
as String,message: null == message ? _self.message : message // ignore: cast_nullable_to_non_nullable
as String,retryable: null == retryable ? _self.retryable : retryable // ignore: cast_nullable_to_non_nullable
as bool,
  ));
}


}

/// @nodoc
@JsonSerializable()

class UnknownTutorEvent implements TutorEvent {
  const UnknownTutorEvent({ String? $type}): $type = $type ?? 'unknown';
  factory UnknownTutorEvent.fromJson(Map<String, dynamic> json) => _$UnknownTutorEventFromJson(json);



@JsonKey(name: 'event')
final String $type;



@override
Map<String, dynamic> toJson() {
  return _$UnknownTutorEventToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is UnknownTutorEvent);
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
    return 'TutorEvent.unknown()';
}


}




// dart format on
