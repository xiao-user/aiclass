import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sembast/sembast_io.dart';
import 'package:sembast/sembast_memory.dart';

/// 本地文档数据库。
///
/// 选用 sembast：纯 Dart 实现，iOS、安卓、鸿蒙（Flutter-OH）通用，不依赖原生 SQLite 插件。
/// 所有 store 的名字集中定义在这里；数据结构变化时提升 [schemaVersion] 并在 [_migrate] 中迁移。
class AppDatabase {
  AppDatabase(this.db);

  final Database db;

  static const int schemaVersion = 1;
  static const String fileName = 'aiclass.db';

  static final profiles = stringMapStoreFactory.store('profiles');

  /// 简单键值设置：偏好设置、家长设置等，每个 key 一条记录。
  static final settings = stringMapStoreFactory.store('settings');
  static final mistakes = stringMapStoreFactory.store('mistakes');
  static final tutorSessions = stringMapStoreFactory.store('tutor_sessions');
  static final scratchpads = stringMapStoreFactory.store('scratchpads');

  /// 每日学习时长，key 为 yyyy-MM-dd。
  static final usage = stringMapStoreFactory.store('usage');

  /// 每个知识点上的学情（掌握度），key 为知识点 id。
  static final kpMastery = stringMapStoreFactory.store('kp_mastery');

  /// 练习的作答记录。
  static final practiceRecords = stringMapStoreFactory.store(
    'practice_records',
  );

  /// 进行中的一组练习（最多一条，key = current）。
  static final practiceSessions = stringMapStoreFactory.store(
    'practice_sessions',
  );

  static List<StoreRef<String, Map<String, Object?>>> get allStores => [
    profiles,
    settings,
    mistakes,
    tutorSessions,
    scratchpads,
    usage,
    kpMastery,
    practiceRecords,
    practiceSessions,
  ];

  static Future<AppDatabase> open() async {
    final dir = await getApplicationDocumentsDirectory();
    final db = await databaseFactoryIo.openDatabase(
      p.join(dir.path, fileName),
      version: schemaVersion,
      onVersionChanged: _migrate,
    );
    return AppDatabase(db);
  }

  /// 测试用的内存数据库，每次调用都是一个全新的库。
  static Future<AppDatabase> inMemory() async {
    final name = 'memory_${DateTime.now().microsecondsSinceEpoch}.db';
    return AppDatabase(await databaseFactoryMemory.openDatabase(name));
  }

  static Future<void> _migrate(
    Database db,
    int oldVersion,
    int newVersion,
  ) async {
    // v1 是初始版本。以后在这里按版本逐级迁移，例如：
    // if (oldVersion < 2) { ... }
  }

  /// 清除学习数据（错题、讲题记录、草稿、时长、学情、练习记录），保留档案与设置。家长模式中使用。
  Future<void> clearLearningData() => _clear([
    mistakes,
    tutorSessions,
    scratchpads,
    usage,
    kpMastery,
    practiceRecords,
    practiceSessions,
  ]);

  /// 清空全部数据，回到首次使用状态。仅开发者选项使用。
  Future<void> clearAll() => _clear(allStores);

  Future<void> _clear(
    List<StoreRef<String, Map<String, Object?>>> stores,
  ) async {
    await db.transaction((txn) async {
      for (final store in stores) {
        await store.delete(txn);
      }
    });
  }
}

final appDatabaseProvider = Provider<AppDatabase>(
  (ref) =>
      throw UnimplementedError('AppDatabase 需要在 bootstrap 中通过 override 注入'),
);
