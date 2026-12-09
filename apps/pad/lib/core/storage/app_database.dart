import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sembast/sembast_io.dart';
import 'package:sembast/sembast_memory.dart';

class AppDatabase {
  AppDatabase(this.db);

  final Database db;

  static const int schemaVersion = 4;
  int learningEpoch = 0;
  static const String fileName = 'aiclass.db';

  static final profiles = stringMapStoreFactory.store('profiles');

  static final settings = stringMapStoreFactory.store('settings');
  static final mistakes = stringMapStoreFactory.store('mistakes');
  static final tutorSessions = stringMapStoreFactory.store('tutor_sessions');
  static final conversations = stringMapStoreFactory.store('conversations');
  static final scratchpads = stringMapStoreFactory.store('scratchpads');

  static final usage = stringMapStoreFactory.store('usage');

  static final kpMastery = stringMapStoreFactory.store('kp_mastery');

  static final practiceRecords = stringMapStoreFactory.store(
    'practice_records',
  );

  static final practiceSessions = stringMapStoreFactory.store(
    'practice_sessions',
  );

  static final learningOutbox = stringMapStoreFactory.store('learning_outbox');

  static final learningSyncState = stringMapStoreFactory.store(
    'learning_sync_state',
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
    learningOutbox,
    learningSyncState,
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

  static var _inMemoryCount = 0;

  static Future<AppDatabase> inMemory() async {
    final name = 'memory_${_inMemoryCount++}.db';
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

  Future<void> clearLearningData({
    Future<void> Function(Transaction)? updateSync,
  }) => _clear([
    mistakes,
    tutorSessions,
    conversations,
    scratchpads,
    usage,
    kpMastery,
    practiceRecords,
    practiceSessions,
  ], afterDelete: updateSync);

  Future<void> clearAll() => _clear(allStores);

  Future<void> _clear(
    List<StoreRef<String, Map<String, Object?>>> stores, {
    Future<void> Function(Transaction)? afterDelete,
  }) async {
    learningEpoch++;
    await db.transaction((txn) async {
      for (final store in stores) {
        await store.delete(txn);
      }
      await afterDelete?.call(txn);
    });
  }
}

final appDatabaseProvider = Provider<AppDatabase>(
  (ref) =>
      throw UnimplementedError('AppDatabase 需要在 bootstrap 中通过 override 注入'),
);
