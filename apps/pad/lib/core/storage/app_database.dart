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

  static const int schemaVersion = 3;
  int learningEpoch = 0;
  static const String fileName = 'aiclass.db';

  static final profiles = stringMapStoreFactory.store('profiles');

  /// 简单键值设置：偏好设置、家长设置等，每个 key 一条记录。
  static final settings = stringMapStoreFactory.store('settings');
  static final mistakes = stringMapStoreFactory.store('mistakes');
  static final tutorSessions = stringMapStoreFactory.store('tutor_sessions');
  static final conversations = stringMapStoreFactory.store('conversations');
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
    conversations,
    scratchpads,
    usage,
    kpMastery,
    practiceRecords,
    practiceSessions,
  ];

  static Future<AppDatabase> open({String? databasePath}) async {
    final path =
        databasePath ??
        p.join((await getApplicationDocumentsDirectory()).path, fileName);
    final db = await databaseFactoryIo.openDatabase(
      path,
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
    if (oldVersion < 2) {
      await db.transaction((txn) async {
        for (final record in await practiceRecords.find(txn)) {
          final json = {...record.value};
          json.putIfAbsent(
            'evidenceKind',
            () => json['source'] == 'review' ? 'selfAssessment' : 'objective',
          );
          json.putIfAbsent(
            'evidenceApplied',
            () => json['outcome'] != 'skipped',
          );
          json.putIfAbsent('viaTutor', () => false);
          await practiceRecords.record(record.key).put(txn, json);
        }
        // 只补齐本地已经有结果的会话；不生成缺失答案、不改历史掌握度。
        for (final record in await mistakes.find(txn)) {
          final json = {...record.value};
          final sessionId = json['sessionId'];
          if (sessionId is! String) continue;
          final session = await tutorSessions.record(sessionId).get(txn);
          final outcome = session?['outcome'];
          if (outcome is! Map) continue;
          final answer = json['finalAnswer'];
          final finalAnswer = outcome['finalAnswer'];
          if ((answer is! String || answer.trim().isEmpty) &&
              finalAnswer is String &&
              finalAnswer.trim().isNotEmpty) {
            json['finalAnswer'] = finalAnswer;
          }
          final methods = json['methodPoints'];
          if ((methods is! List || methods.isEmpty) &&
              outcome['methodPoints'] is List) {
            json['methodPoints'] = outcome['methodPoints'];
          }
          json['knowledgePointIds'] = {
            ...((json['knowledgePointIds'] as List?) ?? const [])
                .whereType<String>(),
            ...((outcome['knowledgePointIds'] as List?) ?? const [])
                .whereType<String>(),
          }.toList();
          if (json['errorCause'] == null &&
              outcome['suggestedErrorCause'] != null) {
            json['errorCause'] = outcome['suggestedErrorCause'];
          }
          await mistakes.record(record.key).put(txn, json);
        }
      });
    }
  }

  /// 清除学习数据（错题、讲题记录、草稿、时长、学情、练习记录），保留档案与设置。家长模式中使用。
  Future<void> clearLearningData() => _clear([
    mistakes,
    tutorSessions,
    conversations,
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
    learningEpoch++;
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
