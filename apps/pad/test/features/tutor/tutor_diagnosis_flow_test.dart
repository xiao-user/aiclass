import 'package:aiclass_pad/core/storage/app_database.dart';
import 'package:aiclass_pad/core/utils/clock.dart';
import 'package:aiclass_pad/features/learning/learning.dart';
import 'package:aiclass_pad/features/mistakes/mistakes.dart';
import 'package:aiclass_pad/features/tutor/data/local_tutor_session_repository.dart';
import 'package:aiclass_pad/features/tutor/data/mock/mock_tutor_engine.dart';
import 'package:aiclass_pad/features/tutor/data/mock/mock_tutor_repository.dart';
import 'package:aiclass_pad/features/tutor/data/tutor_providers.dart';
import 'package:aiclass_pad/features/tutor/domain/tutor_protocol.dart';
import 'package:aiclass_pad/features/tutor/presentation/tutor_controller.dart';
import 'package:aiclass_pad/shared/data/profile_repository.dart';
import 'package:aiclass_pad/shared/domain/enums.dart';
import 'package:aiclass_pad/shared/domain/student_profile.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers.dart';
import '../learning/kp_graph_test.dart' show smallGraph;

/// 整条路（模拟服务，界面只有这一条代码路径）：讲题里答错、命中常见错误 → 讲题结果带诊断
/// → 错题本里存下这句话（docs/product/features/mistakes.md「讲题时发现的误解」）。
void main() {
  test('模拟讲题答错过：讲完以后，错题本里这道题带着这次的误解', () async {
    final database = await AppDatabase.inMemory();
    final demo = loadDemoContent();
    final container = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(database),
        tutorRepositoryProvider.overrideWithValue(
          MockTutorRepository(
            loadDemo: () async => demo,
            clock: const Clock(),
            timing: MockTiming.instant,
          ),
        ),
        kpGraphProvider.overrideWith((ref) async => smallGraph()),
        initialProfileProvider.overrideWithValue(
          StudentProfile(
            id: 'student',
            nickname: '同学',
            grade: Grade.grade7,
            textbook: TextbookEdition.pep,
            createdAt: DateTime(2026, 10, 17),
          ),
        ),
      ],
      retry: (_, _) => null,
    );
    addTearDown(() async {
      container.dispose();
      await database.db.close();
    });
    final sessions = LocalTutorSessionRepository(database, const Clock());
    final session = await sessions.create(demo.byId('demo-discount')!.problem);
    final provider = tutorControllerProvider(session.id);
    final subscription = container.listen(provider, (_, _) {});
    addTearDown(subscription.close);

    Future<void> settle() async {
      for (var i = 0; i < 20; i++) {
        await pumpEventQueue();
        final state = container.read(provider);
        if (state.session != null && !state.responding) return;
      }
      fail('讲题一直没有回复完');
    }

    await settle();
    // 自适应带练从"售价"这一步开始：先答成 64（把八折用在了进价上），再一路做对，变式也做对
    for (final (input, text) in const [
      (StudentInput.number(value: '64'), '64'),
      (StudentInput.number(value: '96'), '96'),
      (StudentInput.choice(key: 'a'), 'A'),
      (StudentInput.number(value: '120'), '120'),
      (StudentInput.number(value: '200'), '200'),
    ]) {
      container.read(provider.notifier).send(input, displayText: text);
      await settle();
    }

    final finished = container.read(provider).session!;
    expect(finished.isCompleted, isTrue);
    expect(finished.outcome!.diagnosis, '把八折用在了进价上');
    expect(finished.outcome!.focusSkill, 'm7a-linear-eq-app.sales-profit');
    await pumpEventQueue(times: 40);
    final entry =
        (await container.read(mistakeRepositoryProvider).getAll()).single;
    expect(entry.sessionId, session.id);
    expect(entry.diagnosis, '把八折用在了进价上');
    expect(entry.errorCause, ErrorCause.concept);
    expect(entry.focusSkill, 'm7a-linear-eq-app.sales-profit');
  });
}
