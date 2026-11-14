import 'kp_mastery.dart';
import 'practice_record.dart';

/// 学情的本地存储：每个知识点的掌握度，以及作答记录。默认只存在设备上（未成年人数据）。
abstract interface class LearningRepository {
  Stream<Map<String, KpMastery>> watchMastery();

  Future<Map<String, KpMastery>> loadMastery();

  Future<void> saveMastery(Iterable<KpMastery> items);

  Future<void> addRecord(PracticeRecord record);

  Future<PracticeRecord?> recordById(String id);

  /// 活动与它应用的掌握变化在同一事务中保存。
  Future<void> saveActivity(PracticeRecord record, Iterable<KpMastery> changes);

  /// 最近的作答记录，新的在前。
  Future<List<PracticeRecord>> recentRecords({int limit = 100});

  /// 最近做过的题号（不重复推）。
  Future<Set<String>> recentProblemIds({int limit = 500});

  /// 带细则标签的作答记录（逐题模式的题），旧的在前：细则学情由它们重放出来。
  Future<List<PracticeRecord>> skillRecords();

  /// [since] 之后，这道题是不是已经有过一次计入学情的作答。
  Future<bool> hasEvidenceFor(
    String problemId, {
    required DateTime since,
    EvidenceKind kind = EvidenceKind.objective,
  });
}
