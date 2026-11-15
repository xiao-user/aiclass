// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'knowledge_point.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;

/// @nodoc
mixin _$KnowledgePoint {

 String get id; String get name; Grade get grade; String get chapter; List<String> get prerequisiteIds;/// 哪一科。数学的目录文件里不写（默认数学）；别的科目来自 assets/data/subjects/<科目>.json。
@JsonKey(unknownEnumValue: Subject.math) Subject get subject;
/// Create a copy of KnowledgePoint
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$KnowledgePointCopyWith<KnowledgePoint> get copyWith => _$KnowledgePointCopyWithImpl<KnowledgePoint>(this as KnowledgePoint, _$identity);

  /// Serializes this KnowledgePoint to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as KnowledgePoint;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is KnowledgePoint&&(identical(other.id, _this.id) || other.id == _this.id)&&(identical(other.name, _this.name) || other.name == _this.name)&&(identical(other.grade, _this.grade) || other.grade == _this.grade)&&(identical(other.chapter, _this.chapter) || other.chapter == _this.chapter)&&const DeepCollectionEquality().equals(other.prerequisiteIds, _this.prerequisiteIds)&&(identical(other.subject, _this.subject) || other.subject == _this.subject));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as KnowledgePoint;
  return Object.hash(runtimeType,_this.id,_this.name,_this.grade,_this.chapter,const DeepCollectionEquality().hash(_this.prerequisiteIds),_this.subject);
}

@override
String toString() {
  final _this = this as KnowledgePoint;
  return 'KnowledgePoint(id: ${_this.id}, name: ${_this.name}, grade: ${_this.grade}, chapter: ${_this.chapter}, prerequisiteIds: ${_this.prerequisiteIds}, subject: ${_this.subject})';
}


}

/// @nodoc
abstract mixin class $KnowledgePointCopyWith<$Res>  {
  factory $KnowledgePointCopyWith(KnowledgePoint value, $Res Function(KnowledgePoint) _then) = _$KnowledgePointCopyWithImpl;
@useResult
$Res call({
 String id, String name, Grade grade, String chapter, List<String> prerequisiteIds,@JsonKey(unknownEnumValue: Subject.math) Subject subject
});




}
/// @nodoc
class _$KnowledgePointCopyWithImpl<$Res>
    implements $KnowledgePointCopyWith<$Res> {
  _$KnowledgePointCopyWithImpl(this._self, this._then);

  final KnowledgePoint _self;
  final $Res Function(KnowledgePoint) _then;

/// Create a copy of KnowledgePoint
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? id = null,Object? name = null,Object? grade = null,Object? chapter = null,Object? prerequisiteIds = null,Object? subject = null,}) {
  return _then(KnowledgePoint(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,name: null == name ? _self.name : name // ignore: cast_nullable_to_non_nullable
as String,grade: null == grade ? _self.grade : grade // ignore: cast_nullable_to_non_nullable
as Grade,chapter: null == chapter ? _self.chapter : chapter // ignore: cast_nullable_to_non_nullable
as String,prerequisiteIds: null == prerequisiteIds ? _self.prerequisiteIds : prerequisiteIds // ignore: cast_nullable_to_non_nullable
as List<String>,subject: null == subject ? _self.subject : subject // ignore: cast_nullable_to_non_nullable
as Subject,
  ));
}

}


/// Adds pattern-matching-related methods to [KnowledgePoint].
extension KnowledgePointPatterns on KnowledgePoint {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _KnowledgePoint value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _KnowledgePoint() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _KnowledgePoint value)  $default,){
final _that = this;
switch (_that) {
case _KnowledgePoint():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _KnowledgePoint value)?  $default,){
final _that = this;
switch (_that) {
case _KnowledgePoint() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String id,  String name,  Grade grade,  String chapter,  List<String> prerequisiteIds, @JsonKey(unknownEnumValue: Subject.math)  Subject subject)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _KnowledgePoint() when $default != null:
return $default(_that.id,_that.name,_that.grade,_that.chapter,_that.prerequisiteIds,_that.subject);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String id,  String name,  Grade grade,  String chapter,  List<String> prerequisiteIds, @JsonKey(unknownEnumValue: Subject.math)  Subject subject)  $default,) {final _that = this;
switch (_that) {
case _KnowledgePoint():
return $default(_that.id,_that.name,_that.grade,_that.chapter,_that.prerequisiteIds,_that.subject);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String id,  String name,  Grade grade,  String chapter,  List<String> prerequisiteIds, @JsonKey(unknownEnumValue: Subject.math)  Subject subject)?  $default,) {final _that = this;
switch (_that) {
case _KnowledgePoint() when $default != null:
return $default(_that.id,_that.name,_that.grade,_that.chapter,_that.prerequisiteIds,_that.subject);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _KnowledgePoint implements KnowledgePoint {
  const _KnowledgePoint({required this.id, required this.name, required this.grade, required this.chapter,  List<String> prerequisiteIds = const <String>[], @JsonKey(unknownEnumValue: Subject.math) this.subject = Subject.math}): _prerequisiteIds = prerequisiteIds;
  factory _KnowledgePoint.fromJson(Map<String, dynamic> json) => _$KnowledgePointFromJson(json);

@override final  String id;
@override final  String name;
@override final  Grade grade;
@override final  String chapter;
 final  List<String> _prerequisiteIds;
@override@JsonKey() List<String> get prerequisiteIds {
  if (_prerequisiteIds is EqualUnmodifiableListView) return _prerequisiteIds;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_prerequisiteIds);
}

/// 哪一科。数学的目录文件里不写（默认数学）；别的科目来自 assets/data/subjects/<科目>.json。
@override@JsonKey(unknownEnumValue: Subject.math) final  Subject subject;

/// Create a copy of KnowledgePoint
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$KnowledgePointCopyWith<_KnowledgePoint> get copyWith => __$KnowledgePointCopyWithImpl<_KnowledgePoint>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$KnowledgePointToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _KnowledgePoint&&(identical(other.id, id) || other.id == id)&&(identical(other.name, name) || other.name == name)&&(identical(other.grade, grade) || other.grade == grade)&&(identical(other.chapter, chapter) || other.chapter == chapter)&&const DeepCollectionEquality().equals(other.prerequisiteIds, _prerequisiteIds)&&(identical(other.subject, subject) || other.subject == subject));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,id,name,grade,chapter,const DeepCollectionEquality().hash(_prerequisiteIds),subject);
}

@override
String toString() {
    return 'KnowledgePoint(id: $id, name: $name, grade: $grade, chapter: $chapter, prerequisiteIds: $prerequisiteIds, subject: $subject)';
}


}

/// @nodoc
abstract mixin class _$KnowledgePointCopyWith<$Res> implements $KnowledgePointCopyWith<$Res> {
  factory _$KnowledgePointCopyWith(_KnowledgePoint value, $Res Function(_KnowledgePoint) _then) = __$KnowledgePointCopyWithImpl;
@override @useResult
$Res call({
 String id, String name, Grade grade, String chapter, List<String> prerequisiteIds,@JsonKey(unknownEnumValue: Subject.math) Subject subject
});




}
/// @nodoc
class __$KnowledgePointCopyWithImpl<$Res>
    implements _$KnowledgePointCopyWith<$Res> {
  __$KnowledgePointCopyWithImpl(this._self, this._then);

  final _KnowledgePoint _self;
  final $Res Function(_KnowledgePoint) _then;

/// Create a copy of KnowledgePoint
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? id = null,Object? name = null,Object? grade = null,Object? chapter = null,Object? prerequisiteIds = null,Object? subject = null,}) {
  return _then(_KnowledgePoint(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,name: null == name ? _self.name : name // ignore: cast_nullable_to_non_nullable
as String,grade: null == grade ? _self.grade : grade // ignore: cast_nullable_to_non_nullable
as Grade,chapter: null == chapter ? _self.chapter : chapter // ignore: cast_nullable_to_non_nullable
as String,prerequisiteIds: null == prerequisiteIds ? _self._prerequisiteIds : prerequisiteIds // ignore: cast_nullable_to_non_nullable
as List<String>,subject: null == subject ? _self.subject : subject // ignore: cast_nullable_to_non_nullable
as Subject,
  ));
}


}

// dart format on
