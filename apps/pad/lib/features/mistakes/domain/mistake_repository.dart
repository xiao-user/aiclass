import 'mistake_entry.dart';

abstract interface class MistakeRepository {
  Stream<List<MistakeEntry>> watchAll();

  Future<List<MistakeEntry>> getAll();

  Stream<MistakeEntry?> watchById(String id);

  Future<MistakeEntry?> getById(String id);

  Future<void> save(MistakeEntry entry);

  Future<void> delete(String id);
}
