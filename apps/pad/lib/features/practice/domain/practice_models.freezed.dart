// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'practice_models.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;

/// @nodoc
mixin _$PlanReason {

@JsonKey(unknownEnumValue: ReasonCode.weak) ReasonCode get code;/// 主要涉及的知识点。
 String? get kp;/// `skill` 时：练的是哪个细分知识点（细则）；它所在的章是 [kp]，[mastery] 是这一章的掌握度。
 String? get skill;/// 它当前的掌握度（百分比）。
 int? get mastery;/// `prerequisite` 时：被这个前置拖累的下游知识点和它的掌握度。
 String? get otherKp; int? get otherMastery;/// `diagnosis` 时：讲题确认的那句误解（客户端从错题本带来，网关不会下发）。
 String? get text;
/// Create a copy of PlanReason
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$PlanReasonCopyWith<PlanReason> get copyWith => _$PlanReasonCopyWithImpl<PlanReason>(this as PlanReason, _$identity);

  /// Serializes this PlanReason to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as PlanReason;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is PlanReason&&(identical(other.code, _this.code) || other.code == _this.code)&&(identical(other.kp, _this.kp) || other.kp == _this.kp)&&(identical(other.skill, _this.skill) || other.skill == _this.skill)&&(identical(other.mastery, _this.mastery) || other.mastery == _this.mastery)&&(identical(other.otherKp, _this.otherKp) || other.otherKp == _this.otherKp)&&(identical(other.otherMastery, _this.otherMastery) || other.otherMastery == _this.otherMastery)&&(identical(other.text, _this.text) || other.text == _this.text));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as PlanReason;
  return Object.hash(runtimeType,_this.code,_this.kp,_this.skill,_this.mastery,_this.otherKp,_this.otherMastery,_this.text);
}

@override
String toString() {
  final _this = this as PlanReason;
  return 'PlanReason(code: ${_this.code}, kp: ${_this.kp}, skill: ${_this.skill}, mastery: ${_this.mastery}, otherKp: ${_this.otherKp}, otherMastery: ${_this.otherMastery}, text: ${_this.text})';
}


}

/// @nodoc
abstract mixin class $PlanReasonCopyWith<$Res>  {
  factory $PlanReasonCopyWith(PlanReason value, $Res Function(PlanReason) _then) = _$PlanReasonCopyWithImpl;
@useResult
$Res call({
@JsonKey(unknownEnumValue: ReasonCode.weak) ReasonCode code, String? kp, String? skill, int? mastery, String? otherKp, int? otherMastery, String? text
});




}
/// @nodoc
class _$PlanReasonCopyWithImpl<$Res>
    implements $PlanReasonCopyWith<$Res> {
  _$PlanReasonCopyWithImpl(this._self, this._then);

  final PlanReason _self;
  final $Res Function(PlanReason) _then;

/// Create a copy of PlanReason
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? code = null,Object? kp = freezed,Object? skill = freezed,Object? mastery = freezed,Object? otherKp = freezed,Object? otherMastery = freezed,Object? text = freezed,}) {
  return _then(PlanReason(
code: null == code ? _self.code : code // ignore: cast_nullable_to_non_nullable
as ReasonCode,kp: freezed == kp ? _self.kp : kp // ignore: cast_nullable_to_non_nullable
as String?,skill: freezed == skill ? _self.skill : skill // ignore: cast_nullable_to_non_nullable
as String?,mastery: freezed == mastery ? _self.mastery : mastery // ignore: cast_nullable_to_non_nullable
as int?,otherKp: freezed == otherKp ? _self.otherKp : otherKp // ignore: cast_nullable_to_non_nullable
as String?,otherMastery: freezed == otherMastery ? _self.otherMastery : otherMastery // ignore: cast_nullable_to_non_nullable
as int?,text: freezed == text ? _self.text : text // ignore: cast_nullable_to_non_nullable
as String?,
  ));
}

}


/// Adds pattern-matching-related methods to [PlanReason].
extension PlanReasonPatterns on PlanReason {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _PlanReason value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _PlanReason() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _PlanReason value)  $default,){
final _that = this;
switch (_that) {
case _PlanReason():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _PlanReason value)?  $default,){
final _that = this;
switch (_that) {
case _PlanReason() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function(@JsonKey(unknownEnumValue: ReasonCode.weak)  ReasonCode code,  String? kp,  String? skill,  int? mastery,  String? otherKp,  int? otherMastery,  String? text)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _PlanReason() when $default != null:
return $default(_that.code,_that.kp,_that.skill,_that.mastery,_that.otherKp,_that.otherMastery,_that.text);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function(@JsonKey(unknownEnumValue: ReasonCode.weak)  ReasonCode code,  String? kp,  String? skill,  int? mastery,  String? otherKp,  int? otherMastery,  String? text)  $default,) {final _that = this;
switch (_that) {
case _PlanReason():
return $default(_that.code,_that.kp,_that.skill,_that.mastery,_that.otherKp,_that.otherMastery,_that.text);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function(@JsonKey(unknownEnumValue: ReasonCode.weak)  ReasonCode code,  String? kp,  String? skill,  int? mastery,  String? otherKp,  int? otherMastery,  String? text)?  $default,) {final _that = this;
switch (_that) {
case _PlanReason() when $default != null:
return $default(_that.code,_that.kp,_that.skill,_that.mastery,_that.otherKp,_that.otherMastery,_that.text);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _PlanReason implements PlanReason {
  const _PlanReason({@JsonKey(unknownEnumValue: ReasonCode.weak) required this.code, this.kp, this.skill, this.mastery, this.otherKp, this.otherMastery, this.text});
  factory _PlanReason.fromJson(Map<String, dynamic> json) => _$PlanReasonFromJson(json);

@override@JsonKey(unknownEnumValue: ReasonCode.weak) final  ReasonCode code;
/// 主要涉及的知识点。
@override final  String? kp;
/// `skill` 时：练的是哪个细分知识点（细则）；它所在的章是 [kp]，[mastery] 是这一章的掌握度。
@override final  String? skill;
/// 它当前的掌握度（百分比）。
@override final  int? mastery;
/// `prerequisite` 时：被这个前置拖累的下游知识点和它的掌握度。
@override final  String? otherKp;
@override final  int? otherMastery;
/// `diagnosis` 时：讲题确认的那句误解（客户端从错题本带来，网关不会下发）。
@override final  String? text;

/// Create a copy of PlanReason
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$PlanReasonCopyWith<_PlanReason> get copyWith => __$PlanReasonCopyWithImpl<_PlanReason>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$PlanReasonToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _PlanReason&&(identical(other.code, code) || other.code == code)&&(identical(other.kp, kp) || other.kp == kp)&&(identical(other.skill, skill) || other.skill == skill)&&(identical(other.mastery, mastery) || other.mastery == mastery)&&(identical(other.otherKp, otherKp) || other.otherKp == otherKp)&&(identical(other.otherMastery, otherMastery) || other.otherMastery == otherMastery)&&(identical(other.text, text) || other.text == text));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,code,kp,skill,mastery,otherKp,otherMastery,text);
}

@override
String toString() {
    return 'PlanReason(code: $code, kp: $kp, skill: $skill, mastery: $mastery, otherKp: $otherKp, otherMastery: $otherMastery, text: $text)';
}


}

/// @nodoc
abstract mixin class _$PlanReasonCopyWith<$Res> implements $PlanReasonCopyWith<$Res> {
  factory _$PlanReasonCopyWith(_PlanReason value, $Res Function(_PlanReason) _then) = __$PlanReasonCopyWithImpl;
@override @useResult
$Res call({
@JsonKey(unknownEnumValue: ReasonCode.weak) ReasonCode code, String? kp, String? skill, int? mastery, String? otherKp, int? otherMastery, String? text
});




}
/// @nodoc
class __$PlanReasonCopyWithImpl<$Res>
    implements _$PlanReasonCopyWith<$Res> {
  __$PlanReasonCopyWithImpl(this._self, this._then);

  final _PlanReason _self;
  final $Res Function(_PlanReason) _then;

/// Create a copy of PlanReason
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? code = null,Object? kp = freezed,Object? skill = freezed,Object? mastery = freezed,Object? otherKp = freezed,Object? otherMastery = freezed,Object? text = freezed,}) {
  return _then(_PlanReason(
code: null == code ? _self.code : code // ignore: cast_nullable_to_non_nullable
as ReasonCode,kp: freezed == kp ? _self.kp : kp // ignore: cast_nullable_to_non_nullable
as String?,skill: freezed == skill ? _self.skill : skill // ignore: cast_nullable_to_non_nullable
as String?,mastery: freezed == mastery ? _self.mastery : mastery // ignore: cast_nullable_to_non_nullable
as int?,otherKp: freezed == otherKp ? _self.otherKp : otherKp // ignore: cast_nullable_to_non_nullable
as String?,otherMastery: freezed == otherMastery ? _self.otherMastery : otherMastery // ignore: cast_nullable_to_non_nullable
as int?,text: freezed == text ? _self.text : text // ignore: cast_nullable_to_non_nullable
as String?,
  ));
}


}


/// @nodoc
mixin _$PlannedProblem {

 String get id;@JsonKey(name: 'kp') List<String> get kpIds;/// 这道题为哪个知识点而选（掌握度主要记在它头上）。
 String get focusKp; int get difficulty; ProblemType get type; bool get figures;@JsonKey(unknownEnumValue: PlanRole.focus) PlanRole get role;/// 预计答对率（含选择题的猜测成分）。
 double get predicted;/// 题池里 AI 出的题是 ai（题库题优先，AI 题只补缺口）。
@JsonKey(unknownEnumValue: ProblemOrigin.bank) ProblemOrigin get origin;/// 逐题模式（`POST /v1/practice/next`）才有：网关估的题目难度（Elo 的 b）、这道题标签的细则、
/// 这次选题的编号（判分时带回去）。
 double? get b; List<String> get skills; String? get selection;
/// Create a copy of PlannedProblem
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$PlannedProblemCopyWith<PlannedProblem> get copyWith => _$PlannedProblemCopyWithImpl<PlannedProblem>(this as PlannedProblem, _$identity);

  /// Serializes this PlannedProblem to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as PlannedProblem;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is PlannedProblem&&(identical(other.id, _this.id) || other.id == _this.id)&&const DeepCollectionEquality().equals(other.kpIds, _this.kpIds)&&(identical(other.focusKp, _this.focusKp) || other.focusKp == _this.focusKp)&&(identical(other.difficulty, _this.difficulty) || other.difficulty == _this.difficulty)&&(identical(other.type, _this.type) || other.type == _this.type)&&(identical(other.figures, _this.figures) || other.figures == _this.figures)&&(identical(other.role, _this.role) || other.role == _this.role)&&(identical(other.predicted, _this.predicted) || other.predicted == _this.predicted)&&(identical(other.origin, _this.origin) || other.origin == _this.origin)&&(identical(other.b, _this.b) || other.b == _this.b)&&const DeepCollectionEquality().equals(other.skills, _this.skills)&&(identical(other.selection, _this.selection) || other.selection == _this.selection));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as PlannedProblem;
  return Object.hash(runtimeType,_this.id,const DeepCollectionEquality().hash(_this.kpIds),_this.focusKp,_this.difficulty,_this.type,_this.figures,_this.role,_this.predicted,_this.origin,_this.b,const DeepCollectionEquality().hash(_this.skills),_this.selection);
}

@override
String toString() {
  final _this = this as PlannedProblem;
  return 'PlannedProblem(id: ${_this.id}, kpIds: ${_this.kpIds}, focusKp: ${_this.focusKp}, difficulty: ${_this.difficulty}, type: ${_this.type}, figures: ${_this.figures}, role: ${_this.role}, predicted: ${_this.predicted}, origin: ${_this.origin}, b: ${_this.b}, skills: ${_this.skills}, selection: ${_this.selection})';
}


}

/// @nodoc
abstract mixin class $PlannedProblemCopyWith<$Res>  {
  factory $PlannedProblemCopyWith(PlannedProblem value, $Res Function(PlannedProblem) _then) = _$PlannedProblemCopyWithImpl;
@useResult
$Res call({
 String id,@JsonKey(name: 'kp') List<String> kpIds, String focusKp, int difficulty, ProblemType type, bool figures,@JsonKey(unknownEnumValue: PlanRole.focus) PlanRole role, double predicted,@JsonKey(unknownEnumValue: ProblemOrigin.bank) ProblemOrigin origin, double? b, List<String> skills, String? selection
});




}
/// @nodoc
class _$PlannedProblemCopyWithImpl<$Res>
    implements $PlannedProblemCopyWith<$Res> {
  _$PlannedProblemCopyWithImpl(this._self, this._then);

  final PlannedProblem _self;
  final $Res Function(PlannedProblem) _then;

/// Create a copy of PlannedProblem
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? id = null,Object? kpIds = null,Object? focusKp = null,Object? difficulty = null,Object? type = null,Object? figures = null,Object? role = null,Object? predicted = null,Object? origin = null,Object? b = freezed,Object? skills = null,Object? selection = freezed,}) {
  return _then(PlannedProblem(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,kpIds: null == kpIds ? _self.kpIds : kpIds // ignore: cast_nullable_to_non_nullable
as List<String>,focusKp: null == focusKp ? _self.focusKp : focusKp // ignore: cast_nullable_to_non_nullable
as String,difficulty: null == difficulty ? _self.difficulty : difficulty // ignore: cast_nullable_to_non_nullable
as int,type: null == type ? _self.type : type // ignore: cast_nullable_to_non_nullable
as ProblemType,figures: null == figures ? _self.figures : figures // ignore: cast_nullable_to_non_nullable
as bool,role: null == role ? _self.role : role // ignore: cast_nullable_to_non_nullable
as PlanRole,predicted: null == predicted ? _self.predicted : predicted // ignore: cast_nullable_to_non_nullable
as double,origin: null == origin ? _self.origin : origin // ignore: cast_nullable_to_non_nullable
as ProblemOrigin,b: freezed == b ? _self.b : b // ignore: cast_nullable_to_non_nullable
as double?,skills: null == skills ? _self.skills : skills // ignore: cast_nullable_to_non_nullable
as List<String>,selection: freezed == selection ? _self.selection : selection // ignore: cast_nullable_to_non_nullable
as String?,
  ));
}

}


/// Adds pattern-matching-related methods to [PlannedProblem].
extension PlannedProblemPatterns on PlannedProblem {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _PlannedProblem value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _PlannedProblem() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _PlannedProblem value)  $default,){
final _that = this;
switch (_that) {
case _PlannedProblem():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _PlannedProblem value)?  $default,){
final _that = this;
switch (_that) {
case _PlannedProblem() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String id, @JsonKey(name: 'kp')  List<String> kpIds,  String focusKp,  int difficulty,  ProblemType type,  bool figures, @JsonKey(unknownEnumValue: PlanRole.focus)  PlanRole role,  double predicted, @JsonKey(unknownEnumValue: ProblemOrigin.bank)  ProblemOrigin origin,  double? b,  List<String> skills,  String? selection)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _PlannedProblem() when $default != null:
return $default(_that.id,_that.kpIds,_that.focusKp,_that.difficulty,_that.type,_that.figures,_that.role,_that.predicted,_that.origin,_that.b,_that.skills,_that.selection);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String id, @JsonKey(name: 'kp')  List<String> kpIds,  String focusKp,  int difficulty,  ProblemType type,  bool figures, @JsonKey(unknownEnumValue: PlanRole.focus)  PlanRole role,  double predicted, @JsonKey(unknownEnumValue: ProblemOrigin.bank)  ProblemOrigin origin,  double? b,  List<String> skills,  String? selection)  $default,) {final _that = this;
switch (_that) {
case _PlannedProblem():
return $default(_that.id,_that.kpIds,_that.focusKp,_that.difficulty,_that.type,_that.figures,_that.role,_that.predicted,_that.origin,_that.b,_that.skills,_that.selection);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String id, @JsonKey(name: 'kp')  List<String> kpIds,  String focusKp,  int difficulty,  ProblemType type,  bool figures, @JsonKey(unknownEnumValue: PlanRole.focus)  PlanRole role,  double predicted, @JsonKey(unknownEnumValue: ProblemOrigin.bank)  ProblemOrigin origin,  double? b,  List<String> skills,  String? selection)?  $default,) {final _that = this;
switch (_that) {
case _PlannedProblem() when $default != null:
return $default(_that.id,_that.kpIds,_that.focusKp,_that.difficulty,_that.type,_that.figures,_that.role,_that.predicted,_that.origin,_that.b,_that.skills,_that.selection);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _PlannedProblem implements PlannedProblem {
  const _PlannedProblem({required this.id, @JsonKey(name: 'kp') required  List<String> kpIds, required this.focusKp, required this.difficulty, required this.type, this.figures = false, @JsonKey(unknownEnumValue: PlanRole.focus) required this.role, required this.predicted, @JsonKey(unknownEnumValue: ProblemOrigin.bank) this.origin = ProblemOrigin.bank, this.b,  List<String> skills = const <String>[], this.selection}): _kpIds = kpIds,_skills = skills;
  factory _PlannedProblem.fromJson(Map<String, dynamic> json) => _$PlannedProblemFromJson(json);

@override final  String id;
 final  List<String> _kpIds;
@override@JsonKey(name: 'kp') List<String> get kpIds {
  if (_kpIds is EqualUnmodifiableListView) return _kpIds;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_kpIds);
}

/// 这道题为哪个知识点而选（掌握度主要记在它头上）。
@override final  String focusKp;
@override final  int difficulty;
@override final  ProblemType type;
@override@JsonKey() final  bool figures;
@override@JsonKey(unknownEnumValue: PlanRole.focus) final  PlanRole role;
/// 预计答对率（含选择题的猜测成分）。
@override final  double predicted;
/// 题池里 AI 出的题是 ai（题库题优先，AI 题只补缺口）。
@override@JsonKey(unknownEnumValue: ProblemOrigin.bank) final  ProblemOrigin origin;
/// 逐题模式（`POST /v1/practice/next`）才有：网关估的题目难度（Elo 的 b）、这道题标签的细则、
/// 这次选题的编号（判分时带回去）。
@override final  double? b;
 final  List<String> _skills;
@override@JsonKey() List<String> get skills {
  if (_skills is EqualUnmodifiableListView) return _skills;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_skills);
}

@override final  String? selection;

/// Create a copy of PlannedProblem
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$PlannedProblemCopyWith<_PlannedProblem> get copyWith => __$PlannedProblemCopyWithImpl<_PlannedProblem>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$PlannedProblemToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _PlannedProblem&&(identical(other.id, id) || other.id == id)&&const DeepCollectionEquality().equals(other.kpIds, _kpIds)&&(identical(other.focusKp, focusKp) || other.focusKp == focusKp)&&(identical(other.difficulty, difficulty) || other.difficulty == difficulty)&&(identical(other.type, type) || other.type == type)&&(identical(other.figures, figures) || other.figures == figures)&&(identical(other.role, role) || other.role == role)&&(identical(other.predicted, predicted) || other.predicted == predicted)&&(identical(other.origin, origin) || other.origin == origin)&&(identical(other.b, b) || other.b == b)&&const DeepCollectionEquality().equals(other.skills, _skills)&&(identical(other.selection, selection) || other.selection == selection));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,id,const DeepCollectionEquality().hash(_kpIds),focusKp,difficulty,type,figures,role,predicted,origin,b,const DeepCollectionEquality().hash(_skills),selection);
}

@override
String toString() {
    return 'PlannedProblem(id: $id, kpIds: $kpIds, focusKp: $focusKp, difficulty: $difficulty, type: $type, figures: $figures, role: $role, predicted: $predicted, origin: $origin, b: $b, skills: $skills, selection: $selection)';
}


}

/// @nodoc
abstract mixin class _$PlannedProblemCopyWith<$Res> implements $PlannedProblemCopyWith<$Res> {
  factory _$PlannedProblemCopyWith(_PlannedProblem value, $Res Function(_PlannedProblem) _then) = __$PlannedProblemCopyWithImpl;
@override @useResult
$Res call({
 String id,@JsonKey(name: 'kp') List<String> kpIds, String focusKp, int difficulty, ProblemType type, bool figures,@JsonKey(unknownEnumValue: PlanRole.focus) PlanRole role, double predicted,@JsonKey(unknownEnumValue: ProblemOrigin.bank) ProblemOrigin origin, double? b, List<String> skills, String? selection
});




}
/// @nodoc
class __$PlannedProblemCopyWithImpl<$Res>
    implements _$PlannedProblemCopyWith<$Res> {
  __$PlannedProblemCopyWithImpl(this._self, this._then);

  final _PlannedProblem _self;
  final $Res Function(_PlannedProblem) _then;

/// Create a copy of PlannedProblem
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? id = null,Object? kpIds = null,Object? focusKp = null,Object? difficulty = null,Object? type = null,Object? figures = null,Object? role = null,Object? predicted = null,Object? origin = null,Object? b = freezed,Object? skills = null,Object? selection = freezed,}) {
  return _then(_PlannedProblem(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,kpIds: null == kpIds ? _self._kpIds : kpIds // ignore: cast_nullable_to_non_nullable
as List<String>,focusKp: null == focusKp ? _self.focusKp : focusKp // ignore: cast_nullable_to_non_nullable
as String,difficulty: null == difficulty ? _self.difficulty : difficulty // ignore: cast_nullable_to_non_nullable
as int,type: null == type ? _self.type : type // ignore: cast_nullable_to_non_nullable
as ProblemType,figures: null == figures ? _self.figures : figures // ignore: cast_nullable_to_non_nullable
as bool,role: null == role ? _self.role : role // ignore: cast_nullable_to_non_nullable
as PlanRole,predicted: null == predicted ? _self.predicted : predicted // ignore: cast_nullable_to_non_nullable
as double,origin: null == origin ? _self.origin : origin // ignore: cast_nullable_to_non_nullable
as ProblemOrigin,b: freezed == b ? _self.b : b // ignore: cast_nullable_to_non_nullable
as double?,skills: null == skills ? _self._skills : skills // ignore: cast_nullable_to_non_nullable
as List<String>,selection: freezed == selection ? _self.selection : selection // ignore: cast_nullable_to_non_nullable
as String?,
  ));
}


}


/// @nodoc
mixin _$PracticeSetPlan {

 String get id;@JsonKey(unknownEnumValue: PracticeSetKind.mixed) PracticeSetKind get kind; String get focusKp; double get predictedSuccess; List<PlanReason> get reasons; List<PlannedProblem> get problems;/// 「练这个细则」的组：细则的 id，和这一组前面有几题标着它；别的组（和找不到标着它的题时）是 null 和 0。
 String? get skill; int get skillMatched;/// 逐题模式（AI 精准学第一版）：题是一道一道加进来的，[limit] 是这一组最多几题。
 bool get adaptive; int? get limit;
/// Create a copy of PracticeSetPlan
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$PracticeSetPlanCopyWith<PracticeSetPlan> get copyWith => _$PracticeSetPlanCopyWithImpl<PracticeSetPlan>(this as PracticeSetPlan, _$identity);

  /// Serializes this PracticeSetPlan to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as PracticeSetPlan;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is PracticeSetPlan&&(identical(other.id, _this.id) || other.id == _this.id)&&(identical(other.kind, _this.kind) || other.kind == _this.kind)&&(identical(other.focusKp, _this.focusKp) || other.focusKp == _this.focusKp)&&(identical(other.predictedSuccess, _this.predictedSuccess) || other.predictedSuccess == _this.predictedSuccess)&&const DeepCollectionEquality().equals(other.reasons, _this.reasons)&&const DeepCollectionEquality().equals(other.problems, _this.problems)&&(identical(other.skill, _this.skill) || other.skill == _this.skill)&&(identical(other.skillMatched, _this.skillMatched) || other.skillMatched == _this.skillMatched)&&(identical(other.adaptive, _this.adaptive) || other.adaptive == _this.adaptive)&&(identical(other.limit, _this.limit) || other.limit == _this.limit));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as PracticeSetPlan;
  return Object.hash(runtimeType,_this.id,_this.kind,_this.focusKp,_this.predictedSuccess,const DeepCollectionEquality().hash(_this.reasons),const DeepCollectionEquality().hash(_this.problems),_this.skill,_this.skillMatched,_this.adaptive,_this.limit);
}

@override
String toString() {
  final _this = this as PracticeSetPlan;
  return 'PracticeSetPlan(id: ${_this.id}, kind: ${_this.kind}, focusKp: ${_this.focusKp}, predictedSuccess: ${_this.predictedSuccess}, reasons: ${_this.reasons}, problems: ${_this.problems}, skill: ${_this.skill}, skillMatched: ${_this.skillMatched}, adaptive: ${_this.adaptive}, limit: ${_this.limit})';
}


}

/// @nodoc
abstract mixin class $PracticeSetPlanCopyWith<$Res>  {
  factory $PracticeSetPlanCopyWith(PracticeSetPlan value, $Res Function(PracticeSetPlan) _then) = _$PracticeSetPlanCopyWithImpl;
@useResult
$Res call({
 String id,@JsonKey(unknownEnumValue: PracticeSetKind.mixed) PracticeSetKind kind, String focusKp, double predictedSuccess, List<PlanReason> reasons, List<PlannedProblem> problems, String? skill, int skillMatched, bool adaptive, int? limit
});




}
/// @nodoc
class _$PracticeSetPlanCopyWithImpl<$Res>
    implements $PracticeSetPlanCopyWith<$Res> {
  _$PracticeSetPlanCopyWithImpl(this._self, this._then);

  final PracticeSetPlan _self;
  final $Res Function(PracticeSetPlan) _then;

/// Create a copy of PracticeSetPlan
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? id = null,Object? kind = null,Object? focusKp = null,Object? predictedSuccess = null,Object? reasons = null,Object? problems = null,Object? skill = freezed,Object? skillMatched = null,Object? adaptive = null,Object? limit = freezed,}) {
  return _then(PracticeSetPlan(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,kind: null == kind ? _self.kind : kind // ignore: cast_nullable_to_non_nullable
as PracticeSetKind,focusKp: null == focusKp ? _self.focusKp : focusKp // ignore: cast_nullable_to_non_nullable
as String,predictedSuccess: null == predictedSuccess ? _self.predictedSuccess : predictedSuccess // ignore: cast_nullable_to_non_nullable
as double,reasons: null == reasons ? _self.reasons : reasons // ignore: cast_nullable_to_non_nullable
as List<PlanReason>,problems: null == problems ? _self.problems : problems // ignore: cast_nullable_to_non_nullable
as List<PlannedProblem>,skill: freezed == skill ? _self.skill : skill // ignore: cast_nullable_to_non_nullable
as String?,skillMatched: null == skillMatched ? _self.skillMatched : skillMatched // ignore: cast_nullable_to_non_nullable
as int,adaptive: null == adaptive ? _self.adaptive : adaptive // ignore: cast_nullable_to_non_nullable
as bool,limit: freezed == limit ? _self.limit : limit // ignore: cast_nullable_to_non_nullable
as int?,
  ));
}

}


/// Adds pattern-matching-related methods to [PracticeSetPlan].
extension PracticeSetPlanPatterns on PracticeSetPlan {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _PracticeSetPlan value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _PracticeSetPlan() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _PracticeSetPlan value)  $default,){
final _that = this;
switch (_that) {
case _PracticeSetPlan():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _PracticeSetPlan value)?  $default,){
final _that = this;
switch (_that) {
case _PracticeSetPlan() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String id, @JsonKey(unknownEnumValue: PracticeSetKind.mixed)  PracticeSetKind kind,  String focusKp,  double predictedSuccess,  List<PlanReason> reasons,  List<PlannedProblem> problems,  String? skill,  int skillMatched,  bool adaptive,  int? limit)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _PracticeSetPlan() when $default != null:
return $default(_that.id,_that.kind,_that.focusKp,_that.predictedSuccess,_that.reasons,_that.problems,_that.skill,_that.skillMatched,_that.adaptive,_that.limit);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String id, @JsonKey(unknownEnumValue: PracticeSetKind.mixed)  PracticeSetKind kind,  String focusKp,  double predictedSuccess,  List<PlanReason> reasons,  List<PlannedProblem> problems,  String? skill,  int skillMatched,  bool adaptive,  int? limit)  $default,) {final _that = this;
switch (_that) {
case _PracticeSetPlan():
return $default(_that.id,_that.kind,_that.focusKp,_that.predictedSuccess,_that.reasons,_that.problems,_that.skill,_that.skillMatched,_that.adaptive,_that.limit);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String id, @JsonKey(unknownEnumValue: PracticeSetKind.mixed)  PracticeSetKind kind,  String focusKp,  double predictedSuccess,  List<PlanReason> reasons,  List<PlannedProblem> problems,  String? skill,  int skillMatched,  bool adaptive,  int? limit)?  $default,) {final _that = this;
switch (_that) {
case _PracticeSetPlan() when $default != null:
return $default(_that.id,_that.kind,_that.focusKp,_that.predictedSuccess,_that.reasons,_that.problems,_that.skill,_that.skillMatched,_that.adaptive,_that.limit);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _PracticeSetPlan extends PracticeSetPlan {
  const _PracticeSetPlan({required this.id, @JsonKey(unknownEnumValue: PracticeSetKind.mixed) required this.kind, required this.focusKp, required this.predictedSuccess,  List<PlanReason> reasons = const <PlanReason>[], required  List<PlannedProblem> problems, this.skill, this.skillMatched = 0, this.adaptive = false, this.limit}): _reasons = reasons,_problems = problems,super._();
  factory _PracticeSetPlan.fromJson(Map<String, dynamic> json) => _$PracticeSetPlanFromJson(json);

@override final  String id;
@override@JsonKey(unknownEnumValue: PracticeSetKind.mixed) final  PracticeSetKind kind;
@override final  String focusKp;
@override final  double predictedSuccess;
 final  List<PlanReason> _reasons;
@override@JsonKey() List<PlanReason> get reasons {
  if (_reasons is EqualUnmodifiableListView) return _reasons;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_reasons);
}

 final  List<PlannedProblem> _problems;
@override List<PlannedProblem> get problems {
  if (_problems is EqualUnmodifiableListView) return _problems;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_problems);
}

/// 「练这个细则」的组：细则的 id，和这一组前面有几题标着它；别的组（和找不到标着它的题时）是 null 和 0。
@override final  String? skill;
@override@JsonKey() final  int skillMatched;
/// 逐题模式（AI 精准学第一版）：题是一道一道加进来的，[limit] 是这一组最多几题。
@override@JsonKey() final  bool adaptive;
@override final  int? limit;

/// Create a copy of PracticeSetPlan
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$PracticeSetPlanCopyWith<_PracticeSetPlan> get copyWith => __$PracticeSetPlanCopyWithImpl<_PracticeSetPlan>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$PracticeSetPlanToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _PracticeSetPlan&&(identical(other.id, id) || other.id == id)&&(identical(other.kind, kind) || other.kind == kind)&&(identical(other.focusKp, focusKp) || other.focusKp == focusKp)&&(identical(other.predictedSuccess, predictedSuccess) || other.predictedSuccess == predictedSuccess)&&const DeepCollectionEquality().equals(other.reasons, _reasons)&&const DeepCollectionEquality().equals(other.problems, _problems)&&(identical(other.skill, skill) || other.skill == skill)&&(identical(other.skillMatched, skillMatched) || other.skillMatched == skillMatched)&&(identical(other.adaptive, adaptive) || other.adaptive == adaptive)&&(identical(other.limit, limit) || other.limit == limit));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,id,kind,focusKp,predictedSuccess,const DeepCollectionEquality().hash(_reasons),const DeepCollectionEquality().hash(_problems),skill,skillMatched,adaptive,limit);
}

@override
String toString() {
    return 'PracticeSetPlan(id: $id, kind: $kind, focusKp: $focusKp, predictedSuccess: $predictedSuccess, reasons: $reasons, problems: $problems, skill: $skill, skillMatched: $skillMatched, adaptive: $adaptive, limit: $limit)';
}


}

/// @nodoc
abstract mixin class _$PracticeSetPlanCopyWith<$Res> implements $PracticeSetPlanCopyWith<$Res> {
  factory _$PracticeSetPlanCopyWith(_PracticeSetPlan value, $Res Function(_PracticeSetPlan) _then) = __$PracticeSetPlanCopyWithImpl;
@override @useResult
$Res call({
 String id,@JsonKey(unknownEnumValue: PracticeSetKind.mixed) PracticeSetKind kind, String focusKp, double predictedSuccess, List<PlanReason> reasons, List<PlannedProblem> problems, String? skill, int skillMatched, bool adaptive, int? limit
});




}
/// @nodoc
class __$PracticeSetPlanCopyWithImpl<$Res>
    implements _$PracticeSetPlanCopyWith<$Res> {
  __$PracticeSetPlanCopyWithImpl(this._self, this._then);

  final _PracticeSetPlan _self;
  final $Res Function(_PracticeSetPlan) _then;

/// Create a copy of PracticeSetPlan
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? id = null,Object? kind = null,Object? focusKp = null,Object? predictedSuccess = null,Object? reasons = null,Object? problems = null,Object? skill = freezed,Object? skillMatched = null,Object? adaptive = null,Object? limit = freezed,}) {
  return _then(_PracticeSetPlan(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,kind: null == kind ? _self.kind : kind // ignore: cast_nullable_to_non_nullable
as PracticeSetKind,focusKp: null == focusKp ? _self.focusKp : focusKp // ignore: cast_nullable_to_non_nullable
as String,predictedSuccess: null == predictedSuccess ? _self.predictedSuccess : predictedSuccess // ignore: cast_nullable_to_non_nullable
as double,reasons: null == reasons ? _self._reasons : reasons // ignore: cast_nullable_to_non_nullable
as List<PlanReason>,problems: null == problems ? _self._problems : problems // ignore: cast_nullable_to_non_nullable
as List<PlannedProblem>,skill: freezed == skill ? _self.skill : skill // ignore: cast_nullable_to_non_nullable
as String?,skillMatched: null == skillMatched ? _self.skillMatched : skillMatched // ignore: cast_nullable_to_non_nullable
as int,adaptive: null == adaptive ? _self.adaptive : adaptive // ignore: cast_nullable_to_non_nullable
as bool,limit: freezed == limit ? _self.limit : limit // ignore: cast_nullable_to_non_nullable
as int?,
  ));
}


}


/// @nodoc
mixin _$PlayerAnswer {

 AnswerKind get kind; String get value;
/// Create a copy of PlayerAnswer
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$PlayerAnswerCopyWith<PlayerAnswer> get copyWith => _$PlayerAnswerCopyWithImpl<PlayerAnswer>(this as PlayerAnswer, _$identity);

  /// Serializes this PlayerAnswer to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as PlayerAnswer;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is PlayerAnswer&&(identical(other.kind, _this.kind) || other.kind == _this.kind)&&(identical(other.value, _this.value) || other.value == _this.value));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as PlayerAnswer;
  return Object.hash(runtimeType,_this.kind,_this.value);
}

@override
String toString() {
  final _this = this as PlayerAnswer;
  return 'PlayerAnswer(kind: ${_this.kind}, value: ${_this.value})';
}


}

/// @nodoc
abstract mixin class $PlayerAnswerCopyWith<$Res>  {
  factory $PlayerAnswerCopyWith(PlayerAnswer value, $Res Function(PlayerAnswer) _then) = _$PlayerAnswerCopyWithImpl;
@useResult
$Res call({
 AnswerKind kind, String value
});




}
/// @nodoc
class _$PlayerAnswerCopyWithImpl<$Res>
    implements $PlayerAnswerCopyWith<$Res> {
  _$PlayerAnswerCopyWithImpl(this._self, this._then);

  final PlayerAnswer _self;
  final $Res Function(PlayerAnswer) _then;

/// Create a copy of PlayerAnswer
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? kind = null,Object? value = null,}) {
  return _then(PlayerAnswer(
kind: null == kind ? _self.kind : kind // ignore: cast_nullable_to_non_nullable
as AnswerKind,value: null == value ? _self.value : value // ignore: cast_nullable_to_non_nullable
as String,
  ));
}

}


/// Adds pattern-matching-related methods to [PlayerAnswer].
extension PlayerAnswerPatterns on PlayerAnswer {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _PlayerAnswer value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _PlayerAnswer() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _PlayerAnswer value)  $default,){
final _that = this;
switch (_that) {
case _PlayerAnswer():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _PlayerAnswer value)?  $default,){
final _that = this;
switch (_that) {
case _PlayerAnswer() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( AnswerKind kind,  String value)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _PlayerAnswer() when $default != null:
return $default(_that.kind,_that.value);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( AnswerKind kind,  String value)  $default,) {final _that = this;
switch (_that) {
case _PlayerAnswer():
return $default(_that.kind,_that.value);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( AnswerKind kind,  String value)?  $default,) {final _that = this;
switch (_that) {
case _PlayerAnswer() when $default != null:
return $default(_that.kind,_that.value);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _PlayerAnswer implements PlayerAnswer {
  const _PlayerAnswer({required this.kind, required this.value});
  factory _PlayerAnswer.fromJson(Map<String, dynamic> json) => _$PlayerAnswerFromJson(json);

@override final  AnswerKind kind;
@override final  String value;

/// Create a copy of PlayerAnswer
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$PlayerAnswerCopyWith<_PlayerAnswer> get copyWith => __$PlayerAnswerCopyWithImpl<_PlayerAnswer>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$PlayerAnswerToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _PlayerAnswer&&(identical(other.kind, kind) || other.kind == kind)&&(identical(other.value, value) || other.value == value));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,kind,value);
}

@override
String toString() {
    return 'PlayerAnswer(kind: $kind, value: $value)';
}


}

/// @nodoc
abstract mixin class _$PlayerAnswerCopyWith<$Res> implements $PlayerAnswerCopyWith<$Res> {
  factory _$PlayerAnswerCopyWith(_PlayerAnswer value, $Res Function(_PlayerAnswer) _then) = __$PlayerAnswerCopyWithImpl;
@override @useResult
$Res call({
 AnswerKind kind, String value
});




}
/// @nodoc
class __$PlayerAnswerCopyWithImpl<$Res>
    implements _$PlayerAnswerCopyWith<$Res> {
  __$PlayerAnswerCopyWithImpl(this._self, this._then);

  final _PlayerAnswer _self;
  final $Res Function(_PlayerAnswer) _then;

/// Create a copy of PlayerAnswer
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? kind = null,Object? value = null,}) {
  return _then(_PlayerAnswer(
kind: null == kind ? _self.kind : kind // ignore: cast_nullable_to_non_nullable
as AnswerKind,value: null == value ? _self.value : value // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}


/// @nodoc
mixin _$CheckResult {

 bool get correct;/// 可以直接显示的标准答案（选择题是"选项字母. 内容"，其他是带 `$…$` 的式子）。
 String get answerLabel; String? get solution;@JsonKey(name: 'kp') List<String> get kpIds; int get difficulty;/// false：这道题已下架（举报、作答数据异常），这次作答不计学情，只记活动。
 bool get evidence;@JsonKey(unknownEnumValue: ProblemOrigin.bank) ProblemOrigin get origin;
/// Create a copy of CheckResult
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$CheckResultCopyWith<CheckResult> get copyWith => _$CheckResultCopyWithImpl<CheckResult>(this as CheckResult, _$identity);

  /// Serializes this CheckResult to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as CheckResult;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is CheckResult&&(identical(other.correct, _this.correct) || other.correct == _this.correct)&&(identical(other.answerLabel, _this.answerLabel) || other.answerLabel == _this.answerLabel)&&(identical(other.solution, _this.solution) || other.solution == _this.solution)&&const DeepCollectionEquality().equals(other.kpIds, _this.kpIds)&&(identical(other.difficulty, _this.difficulty) || other.difficulty == _this.difficulty)&&(identical(other.evidence, _this.evidence) || other.evidence == _this.evidence)&&(identical(other.origin, _this.origin) || other.origin == _this.origin));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as CheckResult;
  return Object.hash(runtimeType,_this.correct,_this.answerLabel,_this.solution,const DeepCollectionEquality().hash(_this.kpIds),_this.difficulty,_this.evidence,_this.origin);
}

@override
String toString() {
  final _this = this as CheckResult;
  return 'CheckResult(correct: ${_this.correct}, answerLabel: ${_this.answerLabel}, solution: ${_this.solution}, kpIds: ${_this.kpIds}, difficulty: ${_this.difficulty}, evidence: ${_this.evidence}, origin: ${_this.origin})';
}


}

/// @nodoc
abstract mixin class $CheckResultCopyWith<$Res>  {
  factory $CheckResultCopyWith(CheckResult value, $Res Function(CheckResult) _then) = _$CheckResultCopyWithImpl;
@useResult
$Res call({
 bool correct, String answerLabel, String? solution,@JsonKey(name: 'kp') List<String> kpIds, int difficulty, bool evidence,@JsonKey(unknownEnumValue: ProblemOrigin.bank) ProblemOrigin origin
});




}
/// @nodoc
class _$CheckResultCopyWithImpl<$Res>
    implements $CheckResultCopyWith<$Res> {
  _$CheckResultCopyWithImpl(this._self, this._then);

  final CheckResult _self;
  final $Res Function(CheckResult) _then;

/// Create a copy of CheckResult
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? correct = null,Object? answerLabel = null,Object? solution = freezed,Object? kpIds = null,Object? difficulty = null,Object? evidence = null,Object? origin = null,}) {
  return _then(CheckResult(
correct: null == correct ? _self.correct : correct // ignore: cast_nullable_to_non_nullable
as bool,answerLabel: null == answerLabel ? _self.answerLabel : answerLabel // ignore: cast_nullable_to_non_nullable
as String,solution: freezed == solution ? _self.solution : solution // ignore: cast_nullable_to_non_nullable
as String?,kpIds: null == kpIds ? _self.kpIds : kpIds // ignore: cast_nullable_to_non_nullable
as List<String>,difficulty: null == difficulty ? _self.difficulty : difficulty // ignore: cast_nullable_to_non_nullable
as int,evidence: null == evidence ? _self.evidence : evidence // ignore: cast_nullable_to_non_nullable
as bool,origin: null == origin ? _self.origin : origin // ignore: cast_nullable_to_non_nullable
as ProblemOrigin,
  ));
}

}


/// Adds pattern-matching-related methods to [CheckResult].
extension CheckResultPatterns on CheckResult {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _CheckResult value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _CheckResult() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _CheckResult value)  $default,){
final _that = this;
switch (_that) {
case _CheckResult():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _CheckResult value)?  $default,){
final _that = this;
switch (_that) {
case _CheckResult() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( bool correct,  String answerLabel,  String? solution, @JsonKey(name: 'kp')  List<String> kpIds,  int difficulty,  bool evidence, @JsonKey(unknownEnumValue: ProblemOrigin.bank)  ProblemOrigin origin)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _CheckResult() when $default != null:
return $default(_that.correct,_that.answerLabel,_that.solution,_that.kpIds,_that.difficulty,_that.evidence,_that.origin);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( bool correct,  String answerLabel,  String? solution, @JsonKey(name: 'kp')  List<String> kpIds,  int difficulty,  bool evidence, @JsonKey(unknownEnumValue: ProblemOrigin.bank)  ProblemOrigin origin)  $default,) {final _that = this;
switch (_that) {
case _CheckResult():
return $default(_that.correct,_that.answerLabel,_that.solution,_that.kpIds,_that.difficulty,_that.evidence,_that.origin);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( bool correct,  String answerLabel,  String? solution, @JsonKey(name: 'kp')  List<String> kpIds,  int difficulty,  bool evidence, @JsonKey(unknownEnumValue: ProblemOrigin.bank)  ProblemOrigin origin)?  $default,) {final _that = this;
switch (_that) {
case _CheckResult() when $default != null:
return $default(_that.correct,_that.answerLabel,_that.solution,_that.kpIds,_that.difficulty,_that.evidence,_that.origin);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _CheckResult implements CheckResult {
  const _CheckResult({required this.correct, required this.answerLabel, this.solution, @JsonKey(name: 'kp')  List<String> kpIds = const <String>[], this.difficulty = 2, this.evidence = true, @JsonKey(unknownEnumValue: ProblemOrigin.bank) this.origin = ProblemOrigin.bank}): _kpIds = kpIds;
  factory _CheckResult.fromJson(Map<String, dynamic> json) => _$CheckResultFromJson(json);

@override final  bool correct;
/// 可以直接显示的标准答案（选择题是"选项字母. 内容"，其他是带 `$…$` 的式子）。
@override final  String answerLabel;
@override final  String? solution;
 final  List<String> _kpIds;
@override@JsonKey(name: 'kp') List<String> get kpIds {
  if (_kpIds is EqualUnmodifiableListView) return _kpIds;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_kpIds);
}

@override@JsonKey() final  int difficulty;
/// false：这道题已下架（举报、作答数据异常），这次作答不计学情，只记活动。
@override@JsonKey() final  bool evidence;
@override@JsonKey(unknownEnumValue: ProblemOrigin.bank) final  ProblemOrigin origin;

/// Create a copy of CheckResult
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$CheckResultCopyWith<_CheckResult> get copyWith => __$CheckResultCopyWithImpl<_CheckResult>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$CheckResultToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _CheckResult&&(identical(other.correct, correct) || other.correct == correct)&&(identical(other.answerLabel, answerLabel) || other.answerLabel == answerLabel)&&(identical(other.solution, solution) || other.solution == solution)&&const DeepCollectionEquality().equals(other.kpIds, _kpIds)&&(identical(other.difficulty, difficulty) || other.difficulty == difficulty)&&(identical(other.evidence, evidence) || other.evidence == evidence)&&(identical(other.origin, origin) || other.origin == origin));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,correct,answerLabel,solution,const DeepCollectionEquality().hash(_kpIds),difficulty,evidence,origin);
}

@override
String toString() {
    return 'CheckResult(correct: $correct, answerLabel: $answerLabel, solution: $solution, kpIds: $kpIds, difficulty: $difficulty, evidence: $evidence, origin: $origin)';
}


}

/// @nodoc
abstract mixin class _$CheckResultCopyWith<$Res> implements $CheckResultCopyWith<$Res> {
  factory _$CheckResultCopyWith(_CheckResult value, $Res Function(_CheckResult) _then) = __$CheckResultCopyWithImpl;
@override @useResult
$Res call({
 bool correct, String answerLabel, String? solution,@JsonKey(name: 'kp') List<String> kpIds, int difficulty, bool evidence,@JsonKey(unknownEnumValue: ProblemOrigin.bank) ProblemOrigin origin
});




}
/// @nodoc
class __$CheckResultCopyWithImpl<$Res>
    implements _$CheckResultCopyWith<$Res> {
  __$CheckResultCopyWithImpl(this._self, this._then);

  final _CheckResult _self;
  final $Res Function(_CheckResult) _then;

/// Create a copy of CheckResult
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? correct = null,Object? answerLabel = null,Object? solution = freezed,Object? kpIds = null,Object? difficulty = null,Object? evidence = null,Object? origin = null,}) {
  return _then(_CheckResult(
correct: null == correct ? _self.correct : correct // ignore: cast_nullable_to_non_nullable
as bool,answerLabel: null == answerLabel ? _self.answerLabel : answerLabel // ignore: cast_nullable_to_non_nullable
as String,solution: freezed == solution ? _self.solution : solution // ignore: cast_nullable_to_non_nullable
as String?,kpIds: null == kpIds ? _self._kpIds : kpIds // ignore: cast_nullable_to_non_nullable
as List<String>,difficulty: null == difficulty ? _self.difficulty : difficulty // ignore: cast_nullable_to_non_nullable
as int,evidence: null == evidence ? _self.evidence : evidence // ignore: cast_nullable_to_non_nullable
as bool,origin: null == origin ? _self.origin : origin // ignore: cast_nullable_to_non_nullable
as ProblemOrigin,
  ));
}


}


/// @nodoc
mixin _$PracticeHint {

/// 1 方向（往哪里想）；2 关键一步（先求什么、设什么）。
 int get level; String get hint;/// 模型根据这道题生成的（显示"AI 生成"）；false 是通用提示（没连上模型、出错、没过检查时）。
 bool get ai;
/// Create a copy of PracticeHint
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$PracticeHintCopyWith<PracticeHint> get copyWith => _$PracticeHintCopyWithImpl<PracticeHint>(this as PracticeHint, _$identity);

  /// Serializes this PracticeHint to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as PracticeHint;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is PracticeHint&&(identical(other.level, _this.level) || other.level == _this.level)&&(identical(other.hint, _this.hint) || other.hint == _this.hint)&&(identical(other.ai, _this.ai) || other.ai == _this.ai));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as PracticeHint;
  return Object.hash(runtimeType,_this.level,_this.hint,_this.ai);
}

@override
String toString() {
  final _this = this as PracticeHint;
  return 'PracticeHint(level: ${_this.level}, hint: ${_this.hint}, ai: ${_this.ai})';
}


}

/// @nodoc
abstract mixin class $PracticeHintCopyWith<$Res>  {
  factory $PracticeHintCopyWith(PracticeHint value, $Res Function(PracticeHint) _then) = _$PracticeHintCopyWithImpl;
@useResult
$Res call({
 int level, String hint, bool ai
});




}
/// @nodoc
class _$PracticeHintCopyWithImpl<$Res>
    implements $PracticeHintCopyWith<$Res> {
  _$PracticeHintCopyWithImpl(this._self, this._then);

  final PracticeHint _self;
  final $Res Function(PracticeHint) _then;

/// Create a copy of PracticeHint
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? level = null,Object? hint = null,Object? ai = null,}) {
  return _then(PracticeHint(
level: null == level ? _self.level : level // ignore: cast_nullable_to_non_nullable
as int,hint: null == hint ? _self.hint : hint // ignore: cast_nullable_to_non_nullable
as String,ai: null == ai ? _self.ai : ai // ignore: cast_nullable_to_non_nullable
as bool,
  ));
}

}


/// Adds pattern-matching-related methods to [PracticeHint].
extension PracticeHintPatterns on PracticeHint {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _PracticeHint value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _PracticeHint() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _PracticeHint value)  $default,){
final _that = this;
switch (_that) {
case _PracticeHint():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _PracticeHint value)?  $default,){
final _that = this;
switch (_that) {
case _PracticeHint() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( int level,  String hint,  bool ai)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _PracticeHint() when $default != null:
return $default(_that.level,_that.hint,_that.ai);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( int level,  String hint,  bool ai)  $default,) {final _that = this;
switch (_that) {
case _PracticeHint():
return $default(_that.level,_that.hint,_that.ai);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( int level,  String hint,  bool ai)?  $default,) {final _that = this;
switch (_that) {
case _PracticeHint() when $default != null:
return $default(_that.level,_that.hint,_that.ai);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _PracticeHint implements PracticeHint {
  const _PracticeHint({required this.level, required this.hint, this.ai = true});
  factory _PracticeHint.fromJson(Map<String, dynamic> json) => _$PracticeHintFromJson(json);

/// 1 方向（往哪里想）；2 关键一步（先求什么、设什么）。
@override final  int level;
@override final  String hint;
/// 模型根据这道题生成的（显示"AI 生成"）；false 是通用提示（没连上模型、出错、没过检查时）。
@override@JsonKey() final  bool ai;

/// Create a copy of PracticeHint
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$PracticeHintCopyWith<_PracticeHint> get copyWith => __$PracticeHintCopyWithImpl<_PracticeHint>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$PracticeHintToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _PracticeHint&&(identical(other.level, level) || other.level == level)&&(identical(other.hint, hint) || other.hint == hint)&&(identical(other.ai, ai) || other.ai == ai));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,level,hint,ai);
}

@override
String toString() {
    return 'PracticeHint(level: $level, hint: $hint, ai: $ai)';
}


}

/// @nodoc
abstract mixin class _$PracticeHintCopyWith<$Res> implements $PracticeHintCopyWith<$Res> {
  factory _$PracticeHintCopyWith(_PracticeHint value, $Res Function(_PracticeHint) _then) = __$PracticeHintCopyWithImpl;
@override @useResult
$Res call({
 int level, String hint, bool ai
});




}
/// @nodoc
class __$PracticeHintCopyWithImpl<$Res>
    implements _$PracticeHintCopyWith<$Res> {
  __$PracticeHintCopyWithImpl(this._self, this._then);

  final _PracticeHint _self;
  final $Res Function(_PracticeHint) _then;

/// Create a copy of PracticeHint
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? level = null,Object? hint = null,Object? ai = null,}) {
  return _then(_PracticeHint(
level: null == level ? _self.level : level // ignore: cast_nullable_to_non_nullable
as int,hint: null == hint ? _self.hint : hint // ignore: cast_nullable_to_non_nullable
as String,ai: null == ai ? _self.ai : ai // ignore: cast_nullable_to_non_nullable
as bool,
  ));
}


}


/// @nodoc
mixin _$KpBankStat {

 String get kp; int get total; int get choice; int get fill; int get solve; int get d1; int get d2; int get d3; int get figures;
/// Create a copy of KpBankStat
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$KpBankStatCopyWith<KpBankStat> get copyWith => _$KpBankStatCopyWithImpl<KpBankStat>(this as KpBankStat, _$identity);

  /// Serializes this KpBankStat to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as KpBankStat;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is KpBankStat&&(identical(other.kp, _this.kp) || other.kp == _this.kp)&&(identical(other.total, _this.total) || other.total == _this.total)&&(identical(other.choice, _this.choice) || other.choice == _this.choice)&&(identical(other.fill, _this.fill) || other.fill == _this.fill)&&(identical(other.solve, _this.solve) || other.solve == _this.solve)&&(identical(other.d1, _this.d1) || other.d1 == _this.d1)&&(identical(other.d2, _this.d2) || other.d2 == _this.d2)&&(identical(other.d3, _this.d3) || other.d3 == _this.d3)&&(identical(other.figures, _this.figures) || other.figures == _this.figures));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as KpBankStat;
  return Object.hash(runtimeType,_this.kp,_this.total,_this.choice,_this.fill,_this.solve,_this.d1,_this.d2,_this.d3,_this.figures);
}

@override
String toString() {
  final _this = this as KpBankStat;
  return 'KpBankStat(kp: ${_this.kp}, total: ${_this.total}, choice: ${_this.choice}, fill: ${_this.fill}, solve: ${_this.solve}, d1: ${_this.d1}, d2: ${_this.d2}, d3: ${_this.d3}, figures: ${_this.figures})';
}


}

/// @nodoc
abstract mixin class $KpBankStatCopyWith<$Res>  {
  factory $KpBankStatCopyWith(KpBankStat value, $Res Function(KpBankStat) _then) = _$KpBankStatCopyWithImpl;
@useResult
$Res call({
 String kp, int total, int choice, int fill, int solve, int d1, int d2, int d3, int figures
});




}
/// @nodoc
class _$KpBankStatCopyWithImpl<$Res>
    implements $KpBankStatCopyWith<$Res> {
  _$KpBankStatCopyWithImpl(this._self, this._then);

  final KpBankStat _self;
  final $Res Function(KpBankStat) _then;

/// Create a copy of KpBankStat
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? kp = null,Object? total = null,Object? choice = null,Object? fill = null,Object? solve = null,Object? d1 = null,Object? d2 = null,Object? d3 = null,Object? figures = null,}) {
  return _then(KpBankStat(
kp: null == kp ? _self.kp : kp // ignore: cast_nullable_to_non_nullable
as String,total: null == total ? _self.total : total // ignore: cast_nullable_to_non_nullable
as int,choice: null == choice ? _self.choice : choice // ignore: cast_nullable_to_non_nullable
as int,fill: null == fill ? _self.fill : fill // ignore: cast_nullable_to_non_nullable
as int,solve: null == solve ? _self.solve : solve // ignore: cast_nullable_to_non_nullable
as int,d1: null == d1 ? _self.d1 : d1 // ignore: cast_nullable_to_non_nullable
as int,d2: null == d2 ? _self.d2 : d2 // ignore: cast_nullable_to_non_nullable
as int,d3: null == d3 ? _self.d3 : d3 // ignore: cast_nullable_to_non_nullable
as int,figures: null == figures ? _self.figures : figures // ignore: cast_nullable_to_non_nullable
as int,
  ));
}

}


/// Adds pattern-matching-related methods to [KpBankStat].
extension KpBankStatPatterns on KpBankStat {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _KpBankStat value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _KpBankStat() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _KpBankStat value)  $default,){
final _that = this;
switch (_that) {
case _KpBankStat():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _KpBankStat value)?  $default,){
final _that = this;
switch (_that) {
case _KpBankStat() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String kp,  int total,  int choice,  int fill,  int solve,  int d1,  int d2,  int d3,  int figures)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _KpBankStat() when $default != null:
return $default(_that.kp,_that.total,_that.choice,_that.fill,_that.solve,_that.d1,_that.d2,_that.d3,_that.figures);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String kp,  int total,  int choice,  int fill,  int solve,  int d1,  int d2,  int d3,  int figures)  $default,) {final _that = this;
switch (_that) {
case _KpBankStat():
return $default(_that.kp,_that.total,_that.choice,_that.fill,_that.solve,_that.d1,_that.d2,_that.d3,_that.figures);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String kp,  int total,  int choice,  int fill,  int solve,  int d1,  int d2,  int d3,  int figures)?  $default,) {final _that = this;
switch (_that) {
case _KpBankStat() when $default != null:
return $default(_that.kp,_that.total,_that.choice,_that.fill,_that.solve,_that.d1,_that.d2,_that.d3,_that.figures);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _KpBankStat implements KpBankStat {
  const _KpBankStat({required this.kp, this.total = 0, this.choice = 0, this.fill = 0, this.solve = 0, this.d1 = 0, this.d2 = 0, this.d3 = 0, this.figures = 0});
  factory _KpBankStat.fromJson(Map<String, dynamic> json) => _$KpBankStatFromJson(json);

@override final  String kp;
@override@JsonKey() final  int total;
@override@JsonKey() final  int choice;
@override@JsonKey() final  int fill;
@override@JsonKey() final  int solve;
@override@JsonKey() final  int d1;
@override@JsonKey() final  int d2;
@override@JsonKey() final  int d3;
@override@JsonKey() final  int figures;

/// Create a copy of KpBankStat
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$KpBankStatCopyWith<_KpBankStat> get copyWith => __$KpBankStatCopyWithImpl<_KpBankStat>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$KpBankStatToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _KpBankStat&&(identical(other.kp, kp) || other.kp == kp)&&(identical(other.total, total) || other.total == total)&&(identical(other.choice, choice) || other.choice == choice)&&(identical(other.fill, fill) || other.fill == fill)&&(identical(other.solve, solve) || other.solve == solve)&&(identical(other.d1, d1) || other.d1 == d1)&&(identical(other.d2, d2) || other.d2 == d2)&&(identical(other.d3, d3) || other.d3 == d3)&&(identical(other.figures, figures) || other.figures == figures));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,kp,total,choice,fill,solve,d1,d2,d3,figures);
}

@override
String toString() {
    return 'KpBankStat(kp: $kp, total: $total, choice: $choice, fill: $fill, solve: $solve, d1: $d1, d2: $d2, d3: $d3, figures: $figures)';
}


}

/// @nodoc
abstract mixin class _$KpBankStatCopyWith<$Res> implements $KpBankStatCopyWith<$Res> {
  factory _$KpBankStatCopyWith(_KpBankStat value, $Res Function(_KpBankStat) _then) = __$KpBankStatCopyWithImpl;
@override @useResult
$Res call({
 String kp, int total, int choice, int fill, int solve, int d1, int d2, int d3, int figures
});




}
/// @nodoc
class __$KpBankStatCopyWithImpl<$Res>
    implements _$KpBankStatCopyWith<$Res> {
  __$KpBankStatCopyWithImpl(this._self, this._then);

  final _KpBankStat _self;
  final $Res Function(_KpBankStat) _then;

/// Create a copy of KpBankStat
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? kp = null,Object? total = null,Object? choice = null,Object? fill = null,Object? solve = null,Object? d1 = null,Object? d2 = null,Object? d3 = null,Object? figures = null,}) {
  return _then(_KpBankStat(
kp: null == kp ? _self.kp : kp // ignore: cast_nullable_to_non_nullable
as String,total: null == total ? _self.total : total // ignore: cast_nullable_to_non_nullable
as int,choice: null == choice ? _self.choice : choice // ignore: cast_nullable_to_non_nullable
as int,fill: null == fill ? _self.fill : fill // ignore: cast_nullable_to_non_nullable
as int,solve: null == solve ? _self.solve : solve // ignore: cast_nullable_to_non_nullable
as int,d1: null == d1 ? _self.d1 : d1 // ignore: cast_nullable_to_non_nullable
as int,d2: null == d2 ? _self.d2 : d2 // ignore: cast_nullable_to_non_nullable
as int,d3: null == d3 ? _self.d3 : d3 // ignore: cast_nullable_to_non_nullable
as int,figures: null == figures ? _self.figures : figures // ignore: cast_nullable_to_non_nullable
as int,
  ));
}


}

// dart format on
