import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sembast/sembast.dart';

import '../../core/storage/app_database.dart';
import '../domain/student_profile.dart';

/// 学生档案。M1 只有一个档案（key = current），数据结构按多档案设计。
class ProfileRepository {
  ProfileRepository(this._database);

  final AppDatabase _database;
  static const _currentKey = 'current';

  Future<StudentProfile?> loadCurrent() async {
    final json = await AppDatabase.profiles
        .record(_currentKey)
        .get(_database.db);
    return json == null ? null : StudentProfile.fromJson(json);
  }

  Future<void> saveCurrent(StudentProfile profile) => AppDatabase.profiles
      .record(_currentKey)
      .put(_database.db, profile.toJson());
}

final profileRepositoryProvider = Provider<ProfileRepository>(
  (ref) => ProfileRepository(ref.watch(appDatabaseProvider)),
);

/// 启动时从本地读出的档案，由 bootstrap 注入，让路由守卫可以同步判断。
final initialProfileProvider = Provider<StudentProfile?>((ref) => null);

/// 当前学生档案；为 null 表示还没有完成首次引导。
final currentProfileProvider =
    NotifierProvider<CurrentProfileController, StudentProfile?>(
      CurrentProfileController.new,
    );

class CurrentProfileController extends Notifier<StudentProfile?> {
  @override
  StudentProfile? build() => ref.watch(initialProfileProvider);

  Future<void> save(StudentProfile profile) async {
    await ref.read(profileRepositoryProvider).saveCurrent(profile);
    state = profile;
  }

  /// 数据被清空后回到首次引导（路由守卫会自动跳转）。
  void reset() => state = null;
}
