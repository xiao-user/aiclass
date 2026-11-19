// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'student_profile.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

_StudentProfile _$StudentProfileFromJson(Map<String, dynamic> json) =>
    _StudentProfile(
      id: json['id'] as String,
      nickname: json['nickname'] as String,
      grade: $enumDecode(_$GradeEnumMap, json['grade']),
      textbook: $enumDecode(_$TextbookEditionEnumMap, json['textbook']),
      createdAt: DateTime.parse(json['createdAt'] as String),
      className: json['className'] as String? ?? '',
      schoolName: json['schoolName'] as String? ?? '',
      classroomSeat: json['classroomSeat'] as String? ?? '',
      autoJoinClassroom: json['autoJoinClassroom'] as bool? ?? false,
      avatar:
          $enumDecodeNullable(
            _$StudentAvatarEnumMap,
            json['avatar'],
            unknownValue: StudentAvatar.boyBlue,
          ) ??
          StudentAvatar.boyBlue,
    );

Map<String, dynamic> _$StudentProfileToJson(_StudentProfile instance) =>
    <String, dynamic>{
      'id': instance.id,
      'nickname': instance.nickname,
      'grade': _$GradeEnumMap[instance.grade]!,
      'textbook': _$TextbookEditionEnumMap[instance.textbook]!,
      'createdAt': instance.createdAt.toIso8601String(),
      'className': instance.className,
      'schoolName': instance.schoolName,
      'classroomSeat': instance.classroomSeat,
      'autoJoinClassroom': instance.autoJoinClassroom,
      'avatar': _$StudentAvatarEnumMap[instance.avatar]!,
    };

const _$GradeEnumMap = {
  Grade.grade7: 'grade7',
  Grade.grade8: 'grade8',
  Grade.grade9: 'grade9',
};

const _$TextbookEditionEnumMap = {
  TextbookEdition.pep: 'pep',
  TextbookEdition.bnu: 'bnu',
  TextbookEdition.ecnu: 'ecnu',
  TextbookEdition.jsp: 'jsp',
  TextbookEdition.zjep: 'zjep',
  TextbookEdition.hkp: 'hkp',
  TextbookEdition.other: 'other',
};

const _$StudentAvatarEnumMap = {
  StudentAvatar.boyBlue: 'boyBlue',
  StudentAvatar.girlSage: 'girlSage',
  StudentAvatar.boySand: 'boySand',
  StudentAvatar.girlLilac: 'girlLilac',
};
