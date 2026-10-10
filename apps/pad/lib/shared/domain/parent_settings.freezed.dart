// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'parent_settings.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;

/// @nodoc
mixin _$ParentSettings {

/// 每日使用上限（分钟），0 表示不限。
 int get dailyLimitMinutes; int get breakIntervalMinutes; HintStrictness get hintStrictness;/// 允许播放音效。家长关掉就是总开关：孩子自己的音效开关不再起作用（触感不受影响）。
 bool get soundAllowed;/// 每天最多练几组（只管练习，不管错题复习），0 表示不限。
 int get dailySetLimit;
/// Create a copy of ParentSettings
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$ParentSettingsCopyWith<ParentSettings> get copyWith => _$ParentSettingsCopyWithImpl<ParentSettings>(this as ParentSettings, _$identity);

  /// Serializes this ParentSettings to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as ParentSettings;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is ParentSettings&&(identical(other.dailyLimitMinutes, _this.dailyLimitMinutes) || other.dailyLimitMinutes == _this.dailyLimitMinutes)&&(identical(other.breakIntervalMinutes, _this.breakIntervalMinutes) || other.breakIntervalMinutes == _this.breakIntervalMinutes)&&(identical(other.hintStrictness, _this.hintStrictness) || other.hintStrictness == _this.hintStrictness)&&(identical(other.soundAllowed, _this.soundAllowed) || other.soundAllowed == _this.soundAllowed)&&(identical(other.dailySetLimit, _this.dailySetLimit) || other.dailySetLimit == _this.dailySetLimit));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as ParentSettings;
  return Object.hash(runtimeType,_this.dailyLimitMinutes,_this.breakIntervalMinutes,_this.hintStrictness,_this.soundAllowed,_this.dailySetLimit);
}

@override
String toString() {
  final _this = this as ParentSettings;
  return 'ParentSettings(dailyLimitMinutes: ${_this.dailyLimitMinutes}, breakIntervalMinutes: ${_this.breakIntervalMinutes}, hintStrictness: ${_this.hintStrictness}, soundAllowed: ${_this.soundAllowed}, dailySetLimit: ${_this.dailySetLimit})';
}


}

/// @nodoc
abstract mixin class $ParentSettingsCopyWith<$Res>  {
  factory $ParentSettingsCopyWith(ParentSettings value, $Res Function(ParentSettings) _then) = _$ParentSettingsCopyWithImpl;
@useResult
$Res call({
 int dailyLimitMinutes, int breakIntervalMinutes, HintStrictness hintStrictness, bool soundAllowed, int dailySetLimit
});




}
/// @nodoc
class _$ParentSettingsCopyWithImpl<$Res>
    implements $ParentSettingsCopyWith<$Res> {
  _$ParentSettingsCopyWithImpl(this._self, this._then);

  final ParentSettings _self;
  final $Res Function(ParentSettings) _then;

/// Create a copy of ParentSettings
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? dailyLimitMinutes = null,Object? breakIntervalMinutes = null,Object? hintStrictness = null,Object? soundAllowed = null,Object? dailySetLimit = null,}) {
  return _then(ParentSettings(
dailyLimitMinutes: null == dailyLimitMinutes ? _self.dailyLimitMinutes : dailyLimitMinutes // ignore: cast_nullable_to_non_nullable
as int,breakIntervalMinutes: null == breakIntervalMinutes ? _self.breakIntervalMinutes : breakIntervalMinutes // ignore: cast_nullable_to_non_nullable
as int,hintStrictness: null == hintStrictness ? _self.hintStrictness : hintStrictness // ignore: cast_nullable_to_non_nullable
as HintStrictness,soundAllowed: null == soundAllowed ? _self.soundAllowed : soundAllowed // ignore: cast_nullable_to_non_nullable
as bool,dailySetLimit: null == dailySetLimit ? _self.dailySetLimit : dailySetLimit // ignore: cast_nullable_to_non_nullable
as int,
  ));
}

}


/// Adds pattern-matching-related methods to [ParentSettings].
extension ParentSettingsPatterns on ParentSettings {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _ParentSettings value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _ParentSettings() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _ParentSettings value)  $default,){
final _that = this;
switch (_that) {
case _ParentSettings():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _ParentSettings value)?  $default,){
final _that = this;
switch (_that) {
case _ParentSettings() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( int dailyLimitMinutes,  int breakIntervalMinutes,  HintStrictness hintStrictness,  bool soundAllowed,  int dailySetLimit)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _ParentSettings() when $default != null:
return $default(_that.dailyLimitMinutes,_that.breakIntervalMinutes,_that.hintStrictness,_that.soundAllowed,_that.dailySetLimit);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( int dailyLimitMinutes,  int breakIntervalMinutes,  HintStrictness hintStrictness,  bool soundAllowed,  int dailySetLimit)  $default,) {final _that = this;
switch (_that) {
case _ParentSettings():
return $default(_that.dailyLimitMinutes,_that.breakIntervalMinutes,_that.hintStrictness,_that.soundAllowed,_that.dailySetLimit);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( int dailyLimitMinutes,  int breakIntervalMinutes,  HintStrictness hintStrictness,  bool soundAllowed,  int dailySetLimit)?  $default,) {final _that = this;
switch (_that) {
case _ParentSettings() when $default != null:
return $default(_that.dailyLimitMinutes,_that.breakIntervalMinutes,_that.hintStrictness,_that.soundAllowed,_that.dailySetLimit);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _ParentSettings implements ParentSettings {
  const _ParentSettings({this.dailyLimitMinutes = 90, this.breakIntervalMinutes = 30, this.hintStrictness = HintStrictness.standard, this.soundAllowed = true, this.dailySetLimit = 0});
  factory _ParentSettings.fromJson(Map<String, dynamic> json) => _$ParentSettingsFromJson(json);

/// 每日使用上限（分钟），0 表示不限。
@override@JsonKey() final  int dailyLimitMinutes;
@override@JsonKey() final  int breakIntervalMinutes;
@override@JsonKey() final  HintStrictness hintStrictness;
/// 允许播放音效。家长关掉就是总开关：孩子自己的音效开关不再起作用（触感不受影响）。
@override@JsonKey() final  bool soundAllowed;
/// 每天最多练几组（只管练习，不管错题复习），0 表示不限。
@override@JsonKey() final  int dailySetLimit;

/// Create a copy of ParentSettings
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$ParentSettingsCopyWith<_ParentSettings> get copyWith => __$ParentSettingsCopyWithImpl<_ParentSettings>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$ParentSettingsToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _ParentSettings&&(identical(other.dailyLimitMinutes, dailyLimitMinutes) || other.dailyLimitMinutes == dailyLimitMinutes)&&(identical(other.breakIntervalMinutes, breakIntervalMinutes) || other.breakIntervalMinutes == breakIntervalMinutes)&&(identical(other.hintStrictness, hintStrictness) || other.hintStrictness == hintStrictness)&&(identical(other.soundAllowed, soundAllowed) || other.soundAllowed == soundAllowed)&&(identical(other.dailySetLimit, dailySetLimit) || other.dailySetLimit == dailySetLimit));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,dailyLimitMinutes,breakIntervalMinutes,hintStrictness,soundAllowed,dailySetLimit);
}

@override
String toString() {
    return 'ParentSettings(dailyLimitMinutes: $dailyLimitMinutes, breakIntervalMinutes: $breakIntervalMinutes, hintStrictness: $hintStrictness, soundAllowed: $soundAllowed, dailySetLimit: $dailySetLimit)';
}


}

/// @nodoc
abstract mixin class _$ParentSettingsCopyWith<$Res> implements $ParentSettingsCopyWith<$Res> {
  factory _$ParentSettingsCopyWith(_ParentSettings value, $Res Function(_ParentSettings) _then) = __$ParentSettingsCopyWithImpl;
@override @useResult
$Res call({
 int dailyLimitMinutes, int breakIntervalMinutes, HintStrictness hintStrictness, bool soundAllowed, int dailySetLimit
});




}
/// @nodoc
class __$ParentSettingsCopyWithImpl<$Res>
    implements _$ParentSettingsCopyWith<$Res> {
  __$ParentSettingsCopyWithImpl(this._self, this._then);

  final _ParentSettings _self;
  final $Res Function(_ParentSettings) _then;

/// Create a copy of ParentSettings
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? dailyLimitMinutes = null,Object? breakIntervalMinutes = null,Object? hintStrictness = null,Object? soundAllowed = null,Object? dailySetLimit = null,}) {
  return _then(_ParentSettings(
dailyLimitMinutes: null == dailyLimitMinutes ? _self.dailyLimitMinutes : dailyLimitMinutes // ignore: cast_nullable_to_non_nullable
as int,breakIntervalMinutes: null == breakIntervalMinutes ? _self.breakIntervalMinutes : breakIntervalMinutes // ignore: cast_nullable_to_non_nullable
as int,hintStrictness: null == hintStrictness ? _self.hintStrictness : hintStrictness // ignore: cast_nullable_to_non_nullable
as HintStrictness,soundAllowed: null == soundAllowed ? _self.soundAllowed : soundAllowed // ignore: cast_nullable_to_non_nullable
as bool,dailySetLimit: null == dailySetLimit ? _self.dailySetLimit : dailySetLimit // ignore: cast_nullable_to_non_nullable
as int,
  ));
}


}

// dart format on
