import 'package:freezed_annotation/freezed_annotation.dart';

import 'enums.dart';

part 'student_profile.freezed.dart';
part 'student_profile.g.dart';

enum StudentAvatar {
  boyBlue,
  girlSage,
  boySand,
  girlLilac;

  /// 保留旧存储值；旧款按对应人物归到当前两张用户提供的头像。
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
    @JsonKey(unknownEnumValue: StudentAvatar.boyBlue)
    @Default(StudentAvatar.boyBlue)
    StudentAvatar avatar,
  }) = _StudentProfile;

  const StudentProfile._();

  factory StudentProfile.fromJson(Map<String, dynamic> json) =>
      _$StudentProfileFromJson(json);

  /// 学段决定界面风格和 AI 能力边界（小学不开放自由生成，见教育部 2025 指南）。
  AgeGroup get ageGroup => AgeGroup.junior;
}
