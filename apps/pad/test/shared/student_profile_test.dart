import 'package:aiclass_pad/shared/domain/student_profile.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final legacy = <String, dynamic>{
    'id': 'existing-student',
    'nickname': '小明',
    'grade': 'grade8',
    'textbook': 'pep',
    'createdAt': '2026-10-28T10:00:00.000',
  };

  test('历史档案无需重建，保留姓名并补上空班级与默认头像', () {
    final profile = StudentProfile.fromJson(legacy);
    expect(profile.nickname, '小明');
    expect(profile.className, isEmpty);
    expect(profile.avatar, StudentAvatar.boyBlue);
  });

  test('班级和选择的头像可持久化，未知头像使用默认款', () {
    final profile = StudentProfile.fromJson(legacy)
        .copyWith(className: '3班', avatar: StudentAvatar.girlLilac);
    expect(StudentProfile.fromJson(profile.toJson()), profile);
    expect(
      StudentProfile.fromJson({...profile.toJson(), 'avatar': 'retired'})
          .avatar,
      StudentAvatar.boyBlue,
    );
  });
}
