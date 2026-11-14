// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'practice_record.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;

/// @nodoc
mixin _$PracticeRecord {

 String get id; String get problemId; List<String> get kpIds; PracticeOutcome get outcome; int get difficulty; ProblemType get type; PracticeSource get source; DateTime get at; String? get setId; EvidenceKind get evidenceKind; bool get evidenceApplied; bool get viaTutor; int get durationMs; int get hintLevel;/// 逐题模式（AI 精准学第一版）的题：这道题标签的细则（core、uses）。细则学情由带它的记录重放出来
/// （`EloModel.replay`），别的题是空的。
 List<String> get skills;/// 选这道题时网关估的题目难度（Elo 的 b）；没有就按难度档。
 double? get itemB;/// 网关的选题编号（判分时带回去）。
 String? get selectionId;/// 3 秒内交的（做对只算半份证据）。
 bool get fast;
/// Create a copy of PracticeRecord
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$PracticeRecordCopyWith<PracticeRecord> get copyWith => _$PracticeRecordCopyWithImpl<PracticeRecord>(this as PracticeRecord, _$identity);

  /// Serializes this PracticeRecord to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as PracticeRecord;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is PracticeRecord&&(identical(other.id, _this.id) || other.id == _this.id)&&(identical(other.problemId, _this.problemId) || other.problemId == _this.problemId)&&const DeepCollectionEquality().equals(other.kpIds, _this.kpIds)&&(identical(other.outcome, _this.outcome) || other.outcome == _this.outcome)&&(identical(other.difficulty, _this.difficulty) || other.difficulty == _this.difficulty)&&(identical(other.type, _this.type) || other.type == _this.type)&&(identical(other.source, _this.source) || other.source == _this.source)&&(identical(other.at, _this.at) || other.at == _this.at)&&(identical(other.setId, _this.setId) || other.setId == _this.setId)&&(identical(other.evidenceKind, _this.evidenceKind) || other.evidenceKind == _this.evidenceKind)&&(identical(other.evidenceApplied, _this.evidenceApplied) || other.evidenceApplied == _this.evidenceApplied)&&(identical(other.viaTutor, _this.viaTutor) || other.viaTutor == _this.viaTutor)&&(identical(other.durationMs, _this.durationMs) || other.durationMs == _this.durationMs)&&(identical(other.hintLevel, _this.hintLevel) || other.hintLevel == _this.hintLevel)&&const DeepCollectionEquality().equals(other.skills, _this.skills)&&(identical(other.itemB, _this.itemB) || other.itemB == _this.itemB)&&(identical(other.selectionId, _this.selectionId) || other.selectionId == _this.selectionId)&&(identical(other.fast, _this.fast) || other.fast == _this.fast));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as PracticeRecord;
  return Object.hash(runtimeType,_this.id,_this.problemId,const DeepCollectionEquality().hash(_this.kpIds),_this.outcome,_this.difficulty,_this.type,_this.source,_this.at,_this.setId,_this.evidenceKind,_this.evidenceApplied,_this.viaTutor,_this.durationMs,_this.hintLevel,const DeepCollectionEquality().hash(_this.skills),_this.itemB,_this.selectionId,_this.fast);
}

@override
String toString() {
  final _this = this as PracticeRecord;
  return 'PracticeRecord(id: ${_this.id}, problemId: ${_this.problemId}, kpIds: ${_this.kpIds}, outcome: ${_this.outcome}, difficulty: ${_this.difficulty}, type: ${_this.type}, source: ${_this.source}, at: ${_this.at}, setId: ${_this.setId}, evidenceKind: ${_this.evidenceKind}, evidenceApplied: ${_this.evidenceApplied}, viaTutor: ${_this.viaTutor}, durationMs: ${_this.durationMs}, hintLevel: ${_this.hintLevel}, skills: ${_this.skills}, itemB: ${_this.itemB}, selectionId: ${_this.selectionId}, fast: ${_this.fast})';
}


}

/// @nodoc
abstract mixin class $PracticeRecordCopyWith<$Res>  {
  factory $PracticeRecordCopyWith(PracticeRecord value, $Res Function(PracticeRecord) _then) = _$PracticeRecordCopyWithImpl;
@useResult
$Res call({
 String id, String problemId, List<String> kpIds, PracticeOutcome outcome, int difficulty, ProblemType type, PracticeSource source, DateTime at, String? setId, EvidenceKind evidenceKind, bool evidenceApplied, bool viaTutor, int durationMs, int hintLevel, List<String> skills, double? itemB, String? selectionId, bool fast
});




}
/// @nodoc
class _$PracticeRecordCopyWithImpl<$Res>
    implements $PracticeRecordCopyWith<$Res> {
  _$PracticeRecordCopyWithImpl(this._self, this._then);

  final PracticeRecord _self;
  final $Res Function(PracticeRecord) _then;

/// Create a copy of PracticeRecord
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? id = null,Object? problemId = null,Object? kpIds = null,Object? outcome = null,Object? difficulty = null,Object? type = null,Object? source = null,Object? at = null,Object? setId = freezed,Object? evidenceKind = null,Object? evidenceApplied = null,Object? viaTutor = null,Object? durationMs = null,Object? hintLevel = null,Object? skills = null,Object? itemB = freezed,Object? selectionId = freezed,Object? fast = null,}) {
  return _then(PracticeRecord(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,problemId: null == problemId ? _self.problemId : problemId // ignore: cast_nullable_to_non_nullable
as String,kpIds: null == kpIds ? _self.kpIds : kpIds // ignore: cast_nullable_to_non_nullable
as List<String>,outcome: null == outcome ? _self.outcome : outcome // ignore: cast_nullable_to_non_nullable
as PracticeOutcome,difficulty: null == difficulty ? _self.difficulty : difficulty // ignore: cast_nullable_to_non_nullable
as int,type: null == type ? _self.type : type // ignore: cast_nullable_to_non_nullable
as ProblemType,source: null == source ? _self.source : source // ignore: cast_nullable_to_non_nullable
as PracticeSource,at: null == at ? _self.at : at // ignore: cast_nullable_to_non_nullable
as DateTime,setId: freezed == setId ? _self.setId : setId // ignore: cast_nullable_to_non_nullable
as String?,evidenceKind: null == evidenceKind ? _self.evidenceKind : evidenceKind // ignore: cast_nullable_to_non_nullable
as EvidenceKind,evidenceApplied: null == evidenceApplied ? _self.evidenceApplied : evidenceApplied // ignore: cast_nullable_to_non_nullable
as bool,viaTutor: null == viaTutor ? _self.viaTutor : viaTutor // ignore: cast_nullable_to_non_nullable
as bool,durationMs: null == durationMs ? _self.durationMs : durationMs // ignore: cast_nullable_to_non_nullable
as int,hintLevel: null == hintLevel ? _self.hintLevel : hintLevel // ignore: cast_nullable_to_non_nullable
as int,skills: null == skills ? _self.skills : skills // ignore: cast_nullable_to_non_nullable
as List<String>,itemB: freezed == itemB ? _self.itemB : itemB // ignore: cast_nullable_to_non_nullable
as double?,selectionId: freezed == selectionId ? _self.selectionId : selectionId // ignore: cast_nullable_to_non_nullable
as String?,fast: null == fast ? _self.fast : fast // ignore: cast_nullable_to_non_nullable
as bool,
  ));
}

}


/// Adds pattern-matching-related methods to [PracticeRecord].
extension PracticeRecordPatterns on PracticeRecord {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _PracticeRecord value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _PracticeRecord() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _PracticeRecord value)  $default,){
final _that = this;
switch (_that) {
case _PracticeRecord():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _PracticeRecord value)?  $default,){
final _that = this;
switch (_that) {
case _PracticeRecord() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String id,  String problemId,  List<String> kpIds,  PracticeOutcome outcome,  int difficulty,  ProblemType type,  PracticeSource source,  DateTime at,  String? setId,  EvidenceKind evidenceKind,  bool evidenceApplied,  bool viaTutor,  int durationMs,  int hintLevel,  List<String> skills,  double? itemB,  String? selectionId,  bool fast)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _PracticeRecord() when $default != null:
return $default(_that.id,_that.problemId,_that.kpIds,_that.outcome,_that.difficulty,_that.type,_that.source,_that.at,_that.setId,_that.evidenceKind,_that.evidenceApplied,_that.viaTutor,_that.durationMs,_that.hintLevel,_that.skills,_that.itemB,_that.selectionId,_that.fast);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String id,  String problemId,  List<String> kpIds,  PracticeOutcome outcome,  int difficulty,  ProblemType type,  PracticeSource source,  DateTime at,  String? setId,  EvidenceKind evidenceKind,  bool evidenceApplied,  bool viaTutor,  int durationMs,  int hintLevel,  List<String> skills,  double? itemB,  String? selectionId,  bool fast)  $default,) {final _that = this;
switch (_that) {
case _PracticeRecord():
return $default(_that.id,_that.problemId,_that.kpIds,_that.outcome,_that.difficulty,_that.type,_that.source,_that.at,_that.setId,_that.evidenceKind,_that.evidenceApplied,_that.viaTutor,_that.durationMs,_that.hintLevel,_that.skills,_that.itemB,_that.selectionId,_that.fast);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String id,  String problemId,  List<String> kpIds,  PracticeOutcome outcome,  int difficulty,  ProblemType type,  PracticeSource source,  DateTime at,  String? setId,  EvidenceKind evidenceKind,  bool evidenceApplied,  bool viaTutor,  int durationMs,  int hintLevel,  List<String> skills,  double? itemB,  String? selectionId,  bool fast)?  $default,) {final _that = this;
switch (_that) {
case _PracticeRecord() when $default != null:
return $default(_that.id,_that.problemId,_that.kpIds,_that.outcome,_that.difficulty,_that.type,_that.source,_that.at,_that.setId,_that.evidenceKind,_that.evidenceApplied,_that.viaTutor,_that.durationMs,_that.hintLevel,_that.skills,_that.itemB,_that.selectionId,_that.fast);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _PracticeRecord implements PracticeRecord {
  const _PracticeRecord({required this.id, required this.problemId, required  List<String> kpIds, required this.outcome, required this.difficulty, required this.type, required this.source, required this.at, this.setId, this.evidenceKind = EvidenceKind.objective, this.evidenceApplied = true, this.viaTutor = false, this.durationMs = 0, this.hintLevel = 0,  List<String> skills = const <String>[], this.itemB, this.selectionId, this.fast = false}): _kpIds = kpIds,_skills = skills;
  factory _PracticeRecord.fromJson(Map<String, dynamic> json) => _$PracticeRecordFromJson(json);

@override final  String id;
@override final  String problemId;
 final  List<String> _kpIds;
@override List<String> get kpIds {
  if (_kpIds is EqualUnmodifiableListView) return _kpIds;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_kpIds);
}

@override final  PracticeOutcome outcome;
@override final  int difficulty;
@override final  ProblemType type;
@override final  PracticeSource source;
@override final  DateTime at;
@override final  String? setId;
@override@JsonKey() final  EvidenceKind evidenceKind;
@override@JsonKey() final  bool evidenceApplied;
@override@JsonKey() final  bool viaTutor;
@override@JsonKey() final  int durationMs;
@override@JsonKey() final  int hintLevel;
/// 逐题模式（AI 精准学第一版）的题：这道题标签的细则（core、uses）。细则学情由带它的记录重放出来
/// （`EloModel.replay`），别的题是空的。
 final  List<String> _skills;
/// 逐题模式（AI 精准学第一版）的题：这道题标签的细则（core、uses）。细则学情由带它的记录重放出来
/// （`EloModel.replay`），别的题是空的。
@override@JsonKey() List<String> get skills {
  if (_skills is EqualUnmodifiableListView) return _skills;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_skills);
}

/// 选这道题时网关估的题目难度（Elo 的 b）；没有就按难度档。
@override final  double? itemB;
/// 网关的选题编号（判分时带回去）。
@override final  String? selectionId;
/// 3 秒内交的（做对只算半份证据）。
@override@JsonKey() final  bool fast;

/// Create a copy of PracticeRecord
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$PracticeRecordCopyWith<_PracticeRecord> get copyWith => __$PracticeRecordCopyWithImpl<_PracticeRecord>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$PracticeRecordToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _PracticeRecord&&(identical(other.id, id) || other.id == id)&&(identical(other.problemId, problemId) || other.problemId == problemId)&&const DeepCollectionEquality().equals(other.kpIds, _kpIds)&&(identical(other.outcome, outcome) || other.outcome == outcome)&&(identical(other.difficulty, difficulty) || other.difficulty == difficulty)&&(identical(other.type, type) || other.type == type)&&(identical(other.source, source) || other.source == source)&&(identical(other.at, at) || other.at == at)&&(identical(other.setId, setId) || other.setId == setId)&&(identical(other.evidenceKind, evidenceKind) || other.evidenceKind == evidenceKind)&&(identical(other.evidenceApplied, evidenceApplied) || other.evidenceApplied == evidenceApplied)&&(identical(other.viaTutor, viaTutor) || other.viaTutor == viaTutor)&&(identical(other.durationMs, durationMs) || other.durationMs == durationMs)&&(identical(other.hintLevel, hintLevel) || other.hintLevel == hintLevel)&&const DeepCollectionEquality().equals(other.skills, _skills)&&(identical(other.itemB, itemB) || other.itemB == itemB)&&(identical(other.selectionId, selectionId) || other.selectionId == selectionId)&&(identical(other.fast, fast) || other.fast == fast));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,id,problemId,const DeepCollectionEquality().hash(_kpIds),outcome,difficulty,type,source,at,setId,evidenceKind,evidenceApplied,viaTutor,durationMs,hintLevel,const DeepCollectionEquality().hash(_skills),itemB,selectionId,fast);
}

@override
String toString() {
    return 'PracticeRecord(id: $id, problemId: $problemId, kpIds: $kpIds, outcome: $outcome, difficulty: $difficulty, type: $type, source: $source, at: $at, setId: $setId, evidenceKind: $evidenceKind, evidenceApplied: $evidenceApplied, viaTutor: $viaTutor, durationMs: $durationMs, hintLevel: $hintLevel, skills: $skills, itemB: $itemB, selectionId: $selectionId, fast: $fast)';
}


}

/// @nodoc
abstract mixin class _$PracticeRecordCopyWith<$Res> implements $PracticeRecordCopyWith<$Res> {
  factory _$PracticeRecordCopyWith(_PracticeRecord value, $Res Function(_PracticeRecord) _then) = __$PracticeRecordCopyWithImpl;
@override @useResult
$Res call({
 String id, String problemId, List<String> kpIds, PracticeOutcome outcome, int difficulty, ProblemType type, PracticeSource source, DateTime at, String? setId, EvidenceKind evidenceKind, bool evidenceApplied, bool viaTutor, int durationMs, int hintLevel, List<String> skills, double? itemB, String? selectionId, bool fast
});




}
/// @nodoc
class __$PracticeRecordCopyWithImpl<$Res>
    implements _$PracticeRecordCopyWith<$Res> {
  __$PracticeRecordCopyWithImpl(this._self, this._then);

  final _PracticeRecord _self;
  final $Res Function(_PracticeRecord) _then;

/// Create a copy of PracticeRecord
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? id = null,Object? problemId = null,Object? kpIds = null,Object? outcome = null,Object? difficulty = null,Object? type = null,Object? source = null,Object? at = null,Object? setId = freezed,Object? evidenceKind = null,Object? evidenceApplied = null,Object? viaTutor = null,Object? durationMs = null,Object? hintLevel = null,Object? skills = null,Object? itemB = freezed,Object? selectionId = freezed,Object? fast = null,}) {
  return _then(_PracticeRecord(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,problemId: null == problemId ? _self.problemId : problemId // ignore: cast_nullable_to_non_nullable
as String,kpIds: null == kpIds ? _self._kpIds : kpIds // ignore: cast_nullable_to_non_nullable
as List<String>,outcome: null == outcome ? _self.outcome : outcome // ignore: cast_nullable_to_non_nullable
as PracticeOutcome,difficulty: null == difficulty ? _self.difficulty : difficulty // ignore: cast_nullable_to_non_nullable
as int,type: null == type ? _self.type : type // ignore: cast_nullable_to_non_nullable
as ProblemType,source: null == source ? _self.source : source // ignore: cast_nullable_to_non_nullable
as PracticeSource,at: null == at ? _self.at : at // ignore: cast_nullable_to_non_nullable
as DateTime,setId: freezed == setId ? _self.setId : setId // ignore: cast_nullable_to_non_nullable
as String?,evidenceKind: null == evidenceKind ? _self.evidenceKind : evidenceKind // ignore: cast_nullable_to_non_nullable
as EvidenceKind,evidenceApplied: null == evidenceApplied ? _self.evidenceApplied : evidenceApplied // ignore: cast_nullable_to_non_nullable
as bool,viaTutor: null == viaTutor ? _self.viaTutor : viaTutor // ignore: cast_nullable_to_non_nullable
as bool,durationMs: null == durationMs ? _self.durationMs : durationMs // ignore: cast_nullable_to_non_nullable
as int,hintLevel: null == hintLevel ? _self.hintLevel : hintLevel // ignore: cast_nullable_to_non_nullable
as int,skills: null == skills ? _self._skills : skills // ignore: cast_nullable_to_non_nullable
as List<String>,itemB: freezed == itemB ? _self.itemB : itemB // ignore: cast_nullable_to_non_nullable
as double?,selectionId: freezed == selectionId ? _self.selectionId : selectionId // ignore: cast_nullable_to_non_nullable
as String?,fast: null == fast ? _self.fast : fast // ignore: cast_nullable_to_non_nullable
as bool,
  ));
}


}

// dart format on
