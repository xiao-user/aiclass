// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'app_preferences.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;

/// @nodoc
mixin _$AppPreferences {

 bool get warmFilter; TextScaleOption get textScale; bool get soundEnabled;/// 音效的音量档：标准 / 轻。
 SoundVolume get soundVolume;/// 触感反馈（振动）。声音静音时段触感照常。
 bool get hapticsEnabled; bool get saveProblemImages;/// 首页「试一试」卡片：完成一次讲题后不再显示。
 bool get demoTried;/// 拍题时拿稳了自动拍并播放扫描动画（capture.md「自动扫描」）；相机页顶部右侧可以关。
 bool get autoScan;/// 板书讲解边讲边念（explain.md「语音讲解」）：学生在字幕区点喇叭时记下的选择。
/// 不受音效开关管；家长关声音、安静时段、读屏开着时另有规则（`explainVoiceOnEntry`）。
 bool get explainVoice;/// 练习和图谱当前看的科目（两个页面共用，docs/product/features/subjects.md）。
@JsonKey(unknownEnumValue: Subject.math) Subject get practiceSubject;
/// Create a copy of AppPreferences
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$AppPreferencesCopyWith<AppPreferences> get copyWith => _$AppPreferencesCopyWithImpl<AppPreferences>(this as AppPreferences, _$identity);

  /// Serializes this AppPreferences to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as AppPreferences;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is AppPreferences&&(identical(other.warmFilter, _this.warmFilter) || other.warmFilter == _this.warmFilter)&&(identical(other.textScale, _this.textScale) || other.textScale == _this.textScale)&&(identical(other.soundEnabled, _this.soundEnabled) || other.soundEnabled == _this.soundEnabled)&&(identical(other.soundVolume, _this.soundVolume) || other.soundVolume == _this.soundVolume)&&(identical(other.hapticsEnabled, _this.hapticsEnabled) || other.hapticsEnabled == _this.hapticsEnabled)&&(identical(other.saveProblemImages, _this.saveProblemImages) || other.saveProblemImages == _this.saveProblemImages)&&(identical(other.demoTried, _this.demoTried) || other.demoTried == _this.demoTried)&&(identical(other.autoScan, _this.autoScan) || other.autoScan == _this.autoScan)&&(identical(other.explainVoice, _this.explainVoice) || other.explainVoice == _this.explainVoice)&&(identical(other.practiceSubject, _this.practiceSubject) || other.practiceSubject == _this.practiceSubject));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as AppPreferences;
  return Object.hash(runtimeType,_this.warmFilter,_this.textScale,_this.soundEnabled,_this.soundVolume,_this.hapticsEnabled,_this.saveProblemImages,_this.demoTried,_this.autoScan,_this.explainVoice,_this.practiceSubject);
}

@override
String toString() {
  final _this = this as AppPreferences;
  return 'AppPreferences(warmFilter: ${_this.warmFilter}, textScale: ${_this.textScale}, soundEnabled: ${_this.soundEnabled}, soundVolume: ${_this.soundVolume}, hapticsEnabled: ${_this.hapticsEnabled}, saveProblemImages: ${_this.saveProblemImages}, demoTried: ${_this.demoTried}, autoScan: ${_this.autoScan}, explainVoice: ${_this.explainVoice}, practiceSubject: ${_this.practiceSubject})';
}


}

/// @nodoc
abstract mixin class $AppPreferencesCopyWith<$Res>  {
  factory $AppPreferencesCopyWith(AppPreferences value, $Res Function(AppPreferences) _then) = _$AppPreferencesCopyWithImpl;
@useResult
$Res call({
 bool warmFilter, TextScaleOption textScale, bool soundEnabled, SoundVolume soundVolume, bool hapticsEnabled, bool saveProblemImages, bool demoTried, bool autoScan, bool explainVoice,@JsonKey(unknownEnumValue: Subject.math) Subject practiceSubject
});




}
/// @nodoc
class _$AppPreferencesCopyWithImpl<$Res>
    implements $AppPreferencesCopyWith<$Res> {
  _$AppPreferencesCopyWithImpl(this._self, this._then);

  final AppPreferences _self;
  final $Res Function(AppPreferences) _then;

/// Create a copy of AppPreferences
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? warmFilter = null,Object? textScale = null,Object? soundEnabled = null,Object? soundVolume = null,Object? hapticsEnabled = null,Object? saveProblemImages = null,Object? demoTried = null,Object? autoScan = null,Object? explainVoice = null,Object? practiceSubject = null,}) {
  return _then(AppPreferences(
warmFilter: null == warmFilter ? _self.warmFilter : warmFilter // ignore: cast_nullable_to_non_nullable
as bool,textScale: null == textScale ? _self.textScale : textScale // ignore: cast_nullable_to_non_nullable
as TextScaleOption,soundEnabled: null == soundEnabled ? _self.soundEnabled : soundEnabled // ignore: cast_nullable_to_non_nullable
as bool,soundVolume: null == soundVolume ? _self.soundVolume : soundVolume // ignore: cast_nullable_to_non_nullable
as SoundVolume,hapticsEnabled: null == hapticsEnabled ? _self.hapticsEnabled : hapticsEnabled // ignore: cast_nullable_to_non_nullable
as bool,saveProblemImages: null == saveProblemImages ? _self.saveProblemImages : saveProblemImages // ignore: cast_nullable_to_non_nullable
as bool,demoTried: null == demoTried ? _self.demoTried : demoTried // ignore: cast_nullable_to_non_nullable
as bool,autoScan: null == autoScan ? _self.autoScan : autoScan // ignore: cast_nullable_to_non_nullable
as bool,explainVoice: null == explainVoice ? _self.explainVoice : explainVoice // ignore: cast_nullable_to_non_nullable
as bool,practiceSubject: null == practiceSubject ? _self.practiceSubject : practiceSubject // ignore: cast_nullable_to_non_nullable
as Subject,
  ));
}

}


/// Adds pattern-matching-related methods to [AppPreferences].
extension AppPreferencesPatterns on AppPreferences {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _AppPreferences value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _AppPreferences() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _AppPreferences value)  $default,){
final _that = this;
switch (_that) {
case _AppPreferences():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _AppPreferences value)?  $default,){
final _that = this;
switch (_that) {
case _AppPreferences() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( bool warmFilter,  TextScaleOption textScale,  bool soundEnabled,  SoundVolume soundVolume,  bool hapticsEnabled,  bool saveProblemImages,  bool demoTried,  bool autoScan,  bool explainVoice, @JsonKey(unknownEnumValue: Subject.math)  Subject practiceSubject)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _AppPreferences() when $default != null:
return $default(_that.warmFilter,_that.textScale,_that.soundEnabled,_that.soundVolume,_that.hapticsEnabled,_that.saveProblemImages,_that.demoTried,_that.autoScan,_that.explainVoice,_that.practiceSubject);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( bool warmFilter,  TextScaleOption textScale,  bool soundEnabled,  SoundVolume soundVolume,  bool hapticsEnabled,  bool saveProblemImages,  bool demoTried,  bool autoScan,  bool explainVoice, @JsonKey(unknownEnumValue: Subject.math)  Subject practiceSubject)  $default,) {final _that = this;
switch (_that) {
case _AppPreferences():
return $default(_that.warmFilter,_that.textScale,_that.soundEnabled,_that.soundVolume,_that.hapticsEnabled,_that.saveProblemImages,_that.demoTried,_that.autoScan,_that.explainVoice,_that.practiceSubject);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( bool warmFilter,  TextScaleOption textScale,  bool soundEnabled,  SoundVolume soundVolume,  bool hapticsEnabled,  bool saveProblemImages,  bool demoTried,  bool autoScan,  bool explainVoice, @JsonKey(unknownEnumValue: Subject.math)  Subject practiceSubject)?  $default,) {final _that = this;
switch (_that) {
case _AppPreferences() when $default != null:
return $default(_that.warmFilter,_that.textScale,_that.soundEnabled,_that.soundVolume,_that.hapticsEnabled,_that.saveProblemImages,_that.demoTried,_that.autoScan,_that.explainVoice,_that.practiceSubject);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _AppPreferences implements AppPreferences {
  const _AppPreferences({this.warmFilter = false, this.textScale = TextScaleOption.standard, this.soundEnabled = true, this.soundVolume = SoundVolume.standard, this.hapticsEnabled = true, this.saveProblemImages = true, this.demoTried = false, this.autoScan = true, this.explainVoice = true, @JsonKey(unknownEnumValue: Subject.math) this.practiceSubject = Subject.math});
  factory _AppPreferences.fromJson(Map<String, dynamic> json) => _$AppPreferencesFromJson(json);

@override@JsonKey() final  bool warmFilter;
@override@JsonKey() final  TextScaleOption textScale;
@override@JsonKey() final  bool soundEnabled;
/// 音效的音量档：标准 / 轻。
@override@JsonKey() final  SoundVolume soundVolume;
/// 触感反馈（振动）。声音静音时段触感照常。
@override@JsonKey() final  bool hapticsEnabled;
@override@JsonKey() final  bool saveProblemImages;
/// 首页「试一试」卡片：完成一次讲题后不再显示。
@override@JsonKey() final  bool demoTried;
/// 拍题时拿稳了自动拍并播放扫描动画（capture.md「自动扫描」）；相机页顶部右侧可以关。
@override@JsonKey() final  bool autoScan;
/// 板书讲解边讲边念（explain.md「语音讲解」）：学生在字幕区点喇叭时记下的选择。
/// 不受音效开关管；家长关声音、安静时段、读屏开着时另有规则（`explainVoiceOnEntry`）。
@override@JsonKey() final  bool explainVoice;
/// 练习和图谱当前看的科目（两个页面共用，docs/product/features/subjects.md）。
@override@JsonKey(unknownEnumValue: Subject.math) final  Subject practiceSubject;

/// Create a copy of AppPreferences
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$AppPreferencesCopyWith<_AppPreferences> get copyWith => __$AppPreferencesCopyWithImpl<_AppPreferences>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$AppPreferencesToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _AppPreferences&&(identical(other.warmFilter, warmFilter) || other.warmFilter == warmFilter)&&(identical(other.textScale, textScale) || other.textScale == textScale)&&(identical(other.soundEnabled, soundEnabled) || other.soundEnabled == soundEnabled)&&(identical(other.soundVolume, soundVolume) || other.soundVolume == soundVolume)&&(identical(other.hapticsEnabled, hapticsEnabled) || other.hapticsEnabled == hapticsEnabled)&&(identical(other.saveProblemImages, saveProblemImages) || other.saveProblemImages == saveProblemImages)&&(identical(other.demoTried, demoTried) || other.demoTried == demoTried)&&(identical(other.autoScan, autoScan) || other.autoScan == autoScan)&&(identical(other.explainVoice, explainVoice) || other.explainVoice == explainVoice)&&(identical(other.practiceSubject, practiceSubject) || other.practiceSubject == practiceSubject));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,warmFilter,textScale,soundEnabled,soundVolume,hapticsEnabled,saveProblemImages,demoTried,autoScan,explainVoice,practiceSubject);
}

@override
String toString() {
    return 'AppPreferences(warmFilter: $warmFilter, textScale: $textScale, soundEnabled: $soundEnabled, soundVolume: $soundVolume, hapticsEnabled: $hapticsEnabled, saveProblemImages: $saveProblemImages, demoTried: $demoTried, autoScan: $autoScan, explainVoice: $explainVoice, practiceSubject: $practiceSubject)';
}


}

/// @nodoc
abstract mixin class _$AppPreferencesCopyWith<$Res> implements $AppPreferencesCopyWith<$Res> {
  factory _$AppPreferencesCopyWith(_AppPreferences value, $Res Function(_AppPreferences) _then) = __$AppPreferencesCopyWithImpl;
@override @useResult
$Res call({
 bool warmFilter, TextScaleOption textScale, bool soundEnabled, SoundVolume soundVolume, bool hapticsEnabled, bool saveProblemImages, bool demoTried, bool autoScan, bool explainVoice,@JsonKey(unknownEnumValue: Subject.math) Subject practiceSubject
});




}
/// @nodoc
class __$AppPreferencesCopyWithImpl<$Res>
    implements _$AppPreferencesCopyWith<$Res> {
  __$AppPreferencesCopyWithImpl(this._self, this._then);

  final _AppPreferences _self;
  final $Res Function(_AppPreferences) _then;

/// Create a copy of AppPreferences
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? warmFilter = null,Object? textScale = null,Object? soundEnabled = null,Object? soundVolume = null,Object? hapticsEnabled = null,Object? saveProblemImages = null,Object? demoTried = null,Object? autoScan = null,Object? explainVoice = null,Object? practiceSubject = null,}) {
  return _then(_AppPreferences(
warmFilter: null == warmFilter ? _self.warmFilter : warmFilter // ignore: cast_nullable_to_non_nullable
as bool,textScale: null == textScale ? _self.textScale : textScale // ignore: cast_nullable_to_non_nullable
as TextScaleOption,soundEnabled: null == soundEnabled ? _self.soundEnabled : soundEnabled // ignore: cast_nullable_to_non_nullable
as bool,soundVolume: null == soundVolume ? _self.soundVolume : soundVolume // ignore: cast_nullable_to_non_nullable
as SoundVolume,hapticsEnabled: null == hapticsEnabled ? _self.hapticsEnabled : hapticsEnabled // ignore: cast_nullable_to_non_nullable
as bool,saveProblemImages: null == saveProblemImages ? _self.saveProblemImages : saveProblemImages // ignore: cast_nullable_to_non_nullable
as bool,demoTried: null == demoTried ? _self.demoTried : demoTried // ignore: cast_nullable_to_non_nullable
as bool,autoScan: null == autoScan ? _self.autoScan : autoScan // ignore: cast_nullable_to_non_nullable
as bool,explainVoice: null == explainVoice ? _self.explainVoice : explainVoice // ignore: cast_nullable_to_non_nullable
as bool,practiceSubject: null == practiceSubject ? _self.practiceSubject : practiceSubject // ignore: cast_nullable_to_non_nullable
as Subject,
  ));
}


}

// dart format on
