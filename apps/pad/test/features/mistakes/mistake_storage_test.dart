import 'package:aiclass_pad/core/storage/app_database.dart';
import 'package:aiclass_pad/features/mistakes/data/local_mistake_repository.dart';
import 'package:aiclass_pad/features/mistakes/mistakes.dart';
import 'package:aiclass_pad/features/review/review.dart';
import 'package:aiclass_pad/shared/domain/problem.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sembast/sembast.dart';

/// 错题加了"讲题时发现的误解"（2026-10-17）：可空的新字段，旧数据不用迁移。
void main() {
  test('旧版本存的错题没有这个字段：照常读出、为空；新存的原样读回', () async {
    final database = await AppDatabase.inMemory();
    addTearDown(database.db.close);
    final repository = LocalMistakeRepository(database);
    final now = DateTime(2026, 10, 17);
    final entry = MistakeEntry(
      id: 'm',
      problem: const Problem(id: 'p', stem: '题目'),
      source: MistakeSource.tutor,
      finalAnswer: '120 元',
      createdAt: now,
      review: ReviewState(dueAt: now),
    );
    // 旧版本写下的样子：JSON 里没有 diagnosis 这个键
    final legacy = entry.toJson()
      ..remove('diagnosis')
      ..remove('tutorRecap')
      ..remove('explanationNote')
      ..remove('explanationImagePaths');
    await AppDatabase.mistakes.record(entry.id).put(database.db, legacy);
    final old = await repository.getById(entry.id);
    expect(old, entry);
    expect(old!.diagnosis, isNull);
    expect(old.tutorRecap, isNull);
    expect(old.explanationNote, isNull);
    expect(old.explanationImagePaths, isEmpty);

    // 讲完时的点评（2026-11-05）：同样是可空的新字段
    await repository.save(entry.copyWith(tutorRecap: '最后选对了 C。'));
    expect((await repository.getById(entry.id))!.tutorRecap, '最后选对了 C。');

    await repository.save(entry.copyWith(diagnosis: '把八折用在了进价上'));
    expect((await repository.getById(entry.id))!.diagnosis, '把八折用在了进价上');
    expect((await repository.getAll()).single.diagnosis, '把八折用在了进价上');
    await repository.save(
      entry.copyWith(
        explanationNote: '先求半径',
        explanationImagePaths: const ['problems/note.jpg'],
      ),
    );
    final withNote = (await repository.getById(entry.id))!;
    expect(withNote.explanationNote, '先求半径');
    expect(withNote.explanationImagePaths, ['problems/note.jpg']);
    expect(withNote.finalAnswer, entry.finalAnswer);
  });
}
