// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'student_profile.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;

/// @nodoc
mixin _$StudentProfile {

 String get id; String get nickname; Grade get grade; TextbookEdition get textbook; DateTime get createdAt; String get className; String get schoolName; String get classroomSeat; bool get autoJoinClassroom;@JsonKey(unknownEnumValue: StudentAvatar.boyBlue) StudentAvatar get avatar;
/// Create a copy of StudentProfile
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$StudentProfileCopyWith<StudentProfile> get copyWith => _$StudentProfileCopyWithImpl<StudentProfile>(this as StudentProfile, _$identity);

  /// Serializes this StudentProfile to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as StudentProfile;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is StudentProfile&&(identical(other.id, _this.id) || other.id == _this.id)&&(identical(other.nickname, _this.nickname) || other.nickname == _this.nickname)&&(identical(other.grade, _this.grade) || other.grade == _this.grade)&&(identical(other.textbook, _this.textbook) || other.textbook == _this.textbook)&&(identical(other.createdAt, _this.createdAt) || other.createdAt == _this.createdAt)&&(identical(other.className, _this.className) || other.className == _this.className)&&(identical(other.schoolName, _this.schoolName) || other.schoolName == _this.schoolName)&&(identical(other.classroomSeat, _this.classroomSeat) || other.classroomSeat == _this.classroomSeat)&&(identical(other.autoJoinClassroom, _this.autoJoinClassroom) || other.autoJoinClassroom == _this.autoJoinClassroom)&&(identical(other.avatar, _this.avatar) || other.avatar == _this.avatar));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as StudentProfile;
  return Object.hash(runtimeType,_this.id,_this.nickname,_this.grade,_this.textbook,_this.createdAt,_this.className,_this.schoolName,_this.classroomSeat,_this.autoJoinClassroom,_this.avatar);
}

@override
String toString() {
  final _this = this as StudentProfile;
  return 'StudentProfile(id: ${_this.id}, nickname: ${_this.nickname}, grade: ${_this.grade}, textbook: ${_this.textbook}, createdAt: ${_this.createdAt}, className: ${_this.className}, schoolName: ${_this.schoolName}, classroomSeat: ${_this.classroomSeat}, autoJoinClassroom: ${_this.autoJoinClassroom}, avatar: ${_this.avatar})';
}


}

/// @nodoc
abstract mixin class $StudentProfileCopyWith<$Res>  {
  factory $StudentProfileCopyWith(StudentProfile value, $Res Function(StudentProfile) _then) = _$StudentProfileCopyWithImpl;
@useResult
$Res call({
 String id, String nickname, Grade grade, TextbookEdition textbook, DateTime createdAt, String className, String schoolName, String classroomSeat, bool autoJoinClassroom,@JsonKey(unknownEnumValue: StudentAvatar.boyBlue) StudentAvatar avatar
});




}
/// @nodoc
class _$StudentProfileCopyWithImpl<$Res>
    implements $StudentProfileCopyWith<$Res> {
  _$StudentProfileCopyWithImpl(this._self, this._then);

  final StudentProfile _self;
  final $Res Function(StudentProfile) _then;

/// Create a copy of StudentProfile
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? id = null,Object? nickname = null,Object? grade = null,Object? textbook = null,Object? createdAt = null,Object? className = null,Object? schoolName = null,Object? classroomSeat = null,Object? autoJoinClassroom = null,Object? avatar = null,}) {
  return _then(StudentProfile(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,nickname: null == nickname ? _self.nickname : nickname // ignore: cast_nullable_to_non_nullable
as String,grade: null == grade ? _self.grade : grade // ignore: cast_nullable_to_non_nullable
as Grade,textbook: null == textbook ? _self.textbook : textbook // ignore: cast_nullable_to_non_nullable
as TextbookEdition,createdAt: null == createdAt ? _self.createdAt : createdAt // ignore: cast_nullable_to_non_nullable
as DateTime,className: null == className ? _self.className : className // ignore: cast_nullable_to_non_nullable
as String,schoolName: null == schoolName ? _self.schoolName : schoolName // ignore: cast_nullable_to_non_nullable
as String,classroomSeat: null == classroomSeat ? _self.classroomSeat : classroomSeat // ignore: cast_nullable_to_non_nullable
as String,autoJoinClassroom: null == autoJoinClassroom ? _self.autoJoinClassroom : autoJoinClassroom // ignore: cast_nullable_to_non_nullable
as bool,avatar: null == avatar ? _self.avatar : avatar // ignore: cast_nullable_to_non_nullable
as StudentAvatar,
  ));
}

}


/// Adds pattern-matching-related methods to [StudentProfile].
extension StudentProfilePatterns on StudentProfile {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _StudentProfile value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _StudentProfile() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _StudentProfile value)  $default,){
final _that = this;
switch (_that) {
case _StudentProfile():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _StudentProfile value)?  $default,){
final _that = this;
switch (_that) {
case _StudentProfile() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String id,  String nickname,  Grade grade,  TextbookEdition textbook,  DateTime createdAt,  String className,  String schoolName,  String classroomSeat,  bool autoJoinClassroom, @JsonKey(unknownEnumValue: StudentAvatar.boyBlue)  StudentAvatar avatar)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _StudentProfile() when $default != null:
return $default(_that.id,_that.nickname,_that.grade,_that.textbook,_that.createdAt,_that.className,_that.schoolName,_that.classroomSeat,_that.autoJoinClassroom,_that.avatar);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String id,  String nickname,  Grade grade,  TextbookEdition textbook,  DateTime createdAt,  String className,  String schoolName,  String classroomSeat,  bool autoJoinClassroom, @JsonKey(unknownEnumValue: StudentAvatar.boyBlue)  StudentAvatar avatar)  $default,) {final _that = this;
switch (_that) {
case _StudentProfile():
return $default(_that.id,_that.nickname,_that.grade,_that.textbook,_that.createdAt,_that.className,_that.schoolName,_that.classroomSeat,_that.autoJoinClassroom,_that.avatar);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String id,  String nickname,  Grade grade,  TextbookEdition textbook,  DateTime createdAt,  String className,  String schoolName,  String classroomSeat,  bool autoJoinClassroom, @JsonKey(unknownEnumValue: StudentAvatar.boyBlue)  StudentAvatar avatar)?  $default,) {final _that = this;
switch (_that) {
case _StudentProfile() when $default != null:
return $default(_that.id,_that.nickname,_that.grade,_that.textbook,_that.createdAt,_that.className,_that.schoolName,_that.classroomSeat,_that.autoJoinClassroom,_that.avatar);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _StudentProfile extends StudentProfile {
  const _StudentProfile({required this.id, required this.nickname, required this.grade, required this.textbook, required this.createdAt, this.className = '', this.schoolName = '', this.classroomSeat = '', this.autoJoinClassroom = false, @JsonKey(unknownEnumValue: StudentAvatar.boyBlue) this.avatar = StudentAvatar.boyBlue}): super._();
  factory _StudentProfile.fromJson(Map<String, dynamic> json) => _$StudentProfileFromJson(json);

@override final  String id;
@override final  String nickname;
@override final  Grade grade;
@override final  TextbookEdition textbook;
@override final  DateTime createdAt;
@override@JsonKey() final  String className;
@override@JsonKey() final  String schoolName;
@override@JsonKey() final  String classroomSeat;
@override@JsonKey() final  bool autoJoinClassroom;
@override@JsonKey(unknownEnumValue: StudentAvatar.boyBlue) final  StudentAvatar avatar;

/// Create a copy of StudentProfile
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$StudentProfileCopyWith<_StudentProfile> get copyWith => __$StudentProfileCopyWithImpl<_StudentProfile>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$StudentProfileToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _StudentProfile&&(identical(other.id, id) || other.id == id)&&(identical(other.nickname, nickname) || other.nickname == nickname)&&(identical(other.grade, grade) || other.grade == grade)&&(identical(other.textbook, textbook) || other.textbook == textbook)&&(identical(other.createdAt, createdAt) || other.createdAt == createdAt)&&(identical(other.className, className) || other.className == className)&&(identical(other.schoolName, schoolName) || other.schoolName == schoolName)&&(identical(other.classroomSeat, classroomSeat) || other.classroomSeat == classroomSeat)&&(identical(other.autoJoinClassroom, autoJoinClassroom) || other.autoJoinClassroom == autoJoinClassroom)&&(identical(other.avatar, avatar) || other.avatar == avatar));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,id,nickname,grade,textbook,createdAt,className,schoolName,classroomSeat,autoJoinClassroom,avatar);
}

@override
String toString() {
    return 'StudentProfile(id: $id, nickname: $nickname, grade: $grade, textbook: $textbook, createdAt: $createdAt, className: $className, schoolName: $schoolName, classroomSeat: $classroomSeat, autoJoinClassroom: $autoJoinClassroom, avatar: $avatar)';
}


}

/// @nodoc
abstract mixin class _$StudentProfileCopyWith<$Res> implements $StudentProfileCopyWith<$Res> {
  factory _$StudentProfileCopyWith(_StudentProfile value, $Res Function(_StudentProfile) _then) = __$StudentProfileCopyWithImpl;
@override @useResult
$Res call({
 String id, String nickname, Grade grade, TextbookEdition textbook, DateTime createdAt, String className, String schoolName, String classroomSeat, bool autoJoinClassroom,@JsonKey(unknownEnumValue: StudentAvatar.boyBlue) StudentAvatar avatar
});




}
/// @nodoc
class __$StudentProfileCopyWithImpl<$Res>
    implements _$StudentProfileCopyWith<$Res> {
  __$StudentProfileCopyWithImpl(this._self, this._then);

  final _StudentProfile _self;
  final $Res Function(_StudentProfile) _then;

/// Create a copy of StudentProfile
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? id = null,Object? nickname = null,Object? grade = null,Object? textbook = null,Object? createdAt = null,Object? className = null,Object? schoolName = null,Object? classroomSeat = null,Object? autoJoinClassroom = null,Object? avatar = null,}) {
  return _then(_StudentProfile(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,nickname: null == nickname ? _self.nickname : nickname // ignore: cast_nullable_to_non_nullable
as String,grade: null == grade ? _self.grade : grade // ignore: cast_nullable_to_non_nullable
as Grade,textbook: null == textbook ? _self.textbook : textbook // ignore: cast_nullable_to_non_nullable
as TextbookEdition,createdAt: null == createdAt ? _self.createdAt : createdAt // ignore: cast_nullable_to_non_nullable
as DateTime,className: null == className ? _self.className : className // ignore: cast_nullable_to_non_nullable
as String,schoolName: null == schoolName ? _self.schoolName : schoolName // ignore: cast_nullable_to_non_nullable
as String,classroomSeat: null == classroomSeat ? _self.classroomSeat : classroomSeat // ignore: cast_nullable_to_non_nullable
as String,autoJoinClassroom: null == autoJoinClassroom ? _self.autoJoinClassroom : autoJoinClassroom // ignore: cast_nullable_to_non_nullable
as bool,avatar: null == avatar ? _self.avatar : avatar // ignore: cast_nullable_to_non_nullable
as StudentAvatar,
  ));
}


}

// dart format on
