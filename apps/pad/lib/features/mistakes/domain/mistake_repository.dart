import 'mistake_entry.dart';

abstract interface class MistakeRepository {
  /// 全部错题，按加入时间倒序。
  Stream<List<MistakeEntry>> watchAll();

  Future<List<MistakeEntry>> getAll();

  Stream<MistakeEntry?> watchById(String id);

  Future<MistakeEntry?> getById(String id);

  /// 新增或更新。
  Future<void> save(MistakeEntry entry);

  Future<void> delete(String id);
}
