import 'package:aiclass_pad/app/demo_seeder.dart';
import 'package:aiclass_pad/core/storage/app_database.dart';
import 'package:aiclass_pad/features/mistakes/data/local_mistake_repository.dart';
import 'package:aiclass_pad/features/tutor/data/local_tutor_session_repository.dart';
import 'package:aiclass_pad/shared/eye_care/usage_repository.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('示例数据写入后可以被各仓库正确读回', () async {
    final database = await AppDatabase.inMemory();
    final clock = FakeClock(DateTime(2026, 9, 29, 20));
    await DemoSeeder(database, clock: clock).seed();

    final mistakes = await LocalMistakeRepository(database).getAll();
    expect(mistakes, hasLength(3));
    // 界面使用的是查询流
    expect(
      await LocalMistakeRepository(database).watchAll().first,
      hasLength(3),
    );
    expect(mistakes.where((m) => m.isDue(clock.now())), hasLength(2));
    expect(mistakes.first.finalAnswer, isNotNull);

    final sessions = await LocalTutorSessionRepository(
      database,
      clock,
    ).startedSince(DateTime(2026, 9, 28));
    expect(sessions.single.isCompleted, isTrue);

    final usage = await UsageRepository(database).since(DateTime(2026, 9, 26));
    expect(usage, hasLength(3));

    // 再次调用不会重复写入
    await DemoSeeder(database, clock: clock).seed();
    expect(await LocalMistakeRepository(database).getAll(), hasLength(3));
  });
}
