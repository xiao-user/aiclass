import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sembast/sembast.dart';

import '../../core/storage/app_database.dart';
import '../domain/student_profile.dart';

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

final initialProfileProvider = Provider<StudentProfile?>((ref) => null);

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

  void reset() => state = null;
}
