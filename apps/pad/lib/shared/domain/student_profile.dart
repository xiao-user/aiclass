import 'package:freezed_annotation/freezed_annotation.dart';

import 'enums.dart';

part 'student_profile.freezed.dart';
part 'student_profile.g.dart';

enum StudentAvatar {
  boyBlue,
  girlSage,
  boySand,
  girlLilac;

  StudentAvatar get canonical => switch (this) {
    boyBlue || boySand => boyBlue,
    girlSage || girlLilac => girlSage,
  };

  static const choices = [boyBlue, girlSage];
}

@freezed
abstract class StudentProfile with _$StudentProfile {
  const factory StudentProfile({
    required String id,
    required String nickname,
    required Grade grade,
    required TextbookEdition textbook,
    required DateTime createdAt,
    @Default('') String className,
    @Default('') String schoolName,
    @Default('') String classroomSeat,
    @Default(false) bool autoJoinClassroom,
    @JsonKey(unknownEnumValue: StudentAvatar.boyBlue)
    @Default(StudentAvatar.boyBlue)
    StudentAvatar avatar,
  }) = _StudentProfile;

  const StudentProfile._();

  factory StudentProfile.fromJson(Map<String, dynamic> json) =>
      _$StudentProfileFromJson(json);

  AgeGroup get ageGroup => AgeGroup.junior;
}
