import 'package:freezed_annotation/freezed_annotation.dart';

import 'enums.dart';

part 'student_profile.freezed.dart';
part 'student_profile.g.dart';

@freezed
abstract class StudentProfile with _$StudentProfile {
  const factory StudentProfile({
    required String id,
    required String nickname,
    required Grade grade,
    required TextbookEdition textbook,
    required DateTime createdAt,
  }) = _StudentProfile;

  const StudentProfile._();

  factory StudentProfile.fromJson(Map<String, dynamic> json) =>
      _$StudentProfileFromJson(json);

  /// 学段决定界面风格和 AI 能力边界（小学不开放自由生成，见教育部 2025 指南）。
  AgeGroup get ageGroup => AgeGroup.junior;
}
