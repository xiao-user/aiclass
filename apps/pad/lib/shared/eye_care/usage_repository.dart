import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sembast/sembast.dart';

import '../../core/storage/app_database.dart';
import '../../core/utils/clock.dart';

/// 每日学习时长（App 在前台的时间），用于护眼提醒、每日上限和家长周报。
class UsageRepository {
  UsageRepository(this._database);

  final AppDatabase _database;

  Future<int> secondsOn(DateTime day) async {
    final json = await AppDatabase.usage.record(day.dateKey).get(_database.db);
    return (json?['seconds'] as int?) ?? 0;
  }

  Future<void> addSeconds(DateTime day, int seconds) async {
    if (seconds <= 0) return;
    await _database.db.transaction((txn) async {
      final record = AppDatabase.usage.record(day.dateKey);
      final current = (await record.get(txn))?['seconds'] as int? ?? 0;
      await record.put(txn, {'seconds': current + seconds});
    });
  }

  /// [from] 当天起（含）每天的秒数，key 为 yyyy-MM-dd。
  Future<Map<String, int>> since(DateTime from) async {
    final records = await AppDatabase.usage.find(_database.db);
    final fromKey = from.dateKey;
    return {
      for (final r in records)
        if (r.key.compareTo(fromKey) >= 0)
          r.key: (r.value['seconds'] as int?) ?? 0,
    };
  }
}

final usageRepositoryProvider = Provider<UsageRepository>(
  (ref) => UsageRepository(ref.watch(appDatabaseProvider)),
);
