import 'kp_mastery.dart';
import 'practice_record.dart';

abstract interface class LearningRepository {
  Stream<Map<String, KpMastery>> watchMastery();

  Future<Map<String, KpMastery>> loadMastery();

  Future<void> saveMastery(Iterable<KpMastery> items);

  Future<void> addRecord(PracticeRecord record);

  Future<PracticeRecord?> recordById(String id);

  Future<void> saveActivity(PracticeRecord record, Iterable<KpMastery> changes);

  Future<List<PracticeRecord>> recentRecords({int limit = 100});

  Future<Set<String>> recentProblemIds({int limit = 500});

  Future<List<PracticeRecord>> skillRecords();

  Future<bool> hasEvidenceFor(
    String problemId, {
    required DateTime since,
    EvidenceKind kind = EvidenceKind.objective,
  });
}
