import 'package:flutter/services.dart';

import '../core/storage/app_database.dart';
import '../core/storage/settings_store.dart';
import '../core/utils/clock.dart';
import '../core/utils/ids.dart';
import '../features/mistakes/data/local_mistake_repository.dart';
import '../features/mistakes/mistakes.dart';
import '../features/review/review.dart';
import '../features/tutor/data/local_tutor_session_repository.dart';
import '../features/tutor/tutor.dart';
import '../shared/demo/demo_content.dart';
import '../shared/eye_care/usage_repository.dart';

/// 开发环境首次启动时填充示例数据，让错题本、复习、家长周报一打开就有内容可看。
///
/// 属于组合层（app），所以可以直接使用各功能的数据实现。
class DemoSeeder {
  DemoSeeder(this._database, {AssetBundle? bundle, this._clock = const Clock()})
    : _bundle = bundle ?? rootBundle;

  final AppDatabase _database;
  final AssetBundle _bundle;
  final Clock _clock;

  SettingsStore<Map<String, dynamic>> get _flag => SettingsStore(
    database: _database,
    key: 'demo_seeded',
    fromJson: (json) => json,
    toJson: (value) => value,
    defaults: const {},
  );

  Future<void> seed({bool force = false}) async {
    if (!force && (await _flag.load())['done'] == true) return;

    final demo = await DemoContent.load(_bundle);
    final mistakes = LocalMistakeRepository(_database);
    final sessions = LocalTutorSessionRepository(_database, _clock);
    final usage = UsageRepository(_database);
    final now = _clock.now();
    const scheduler = ReviewScheduler();

    // 三道错题：两道今天到期（一道刚加入、一道复习过一次），一道三天后到期
    final states = [
      ReviewState(dueAt: now.startOfDay),
      ReviewState(
        level: 1,
        dueAt: now.startOfDay,
        history: [
          ReviewRecord(
            at: now.addDays(-2),
            outcome: ReviewOutcome.independent,
            level: 0,
          ),
        ],
      ),
      scheduler
          .initial(now)
          .copyWith(level: 2, dueAt: now.startOfDay.addDays(3)),
    ];
    for (var i = 0; i < demo.problems.length && i < states.length; i++) {
      final item = demo.problems[i];
      await mistakes.save(
        MistakeEntry(
          id: newId(),
          problem: item.problem,
          source: MistakeSource.tutor,
          knowledgePointIds: item.problem.knowledgePointIds,
          errorCause: item.typicalErrorCause,
          finalAnswer: item.finalAnswer,
          methodPoints: item.methodPoints,
          createdAt: now.addDays(-(i + 1)),
          review: states[i],
        ),
      );
    }

    // 一次已完成的讲题，让周报和首页"本周进步"有数据。
    // 周一时"昨天 20:00"还落在上一周，首页就看不到这块示例：推到本周里。
    if (demo.problems.length > 1) {
      var startedAt = now.addDays(-1).add(const Duration(hours: 20));
      if (startedAt.isBefore(now.startOfWeek)) startedAt = now.startOfWeek;
      await sessions.save(
        TutorSession(
          id: newId(),
          problem: demo.problems[1].problem,
          startedAt: startedAt,
          completedAt: startedAt.add(const Duration(minutes: 9)),
          phase: TutorPhase.completed,
          outcome: SessionOutcome(
            solved: true,
            hintsUsed: 1,
            maxHintLevel: 1,
            wrongAttempts: 0,
            variantCorrect: true,
            knowledgePointIds: demo.problems[1].problem.knowledgePointIds,
          ),
        ),
      );
    }

    // 最近几天的学习时长
    for (var day = 1; day <= 3; day++) {
      await usage.addSeconds(now.addDays(-day), (25 + day * 5) * 60);
    }

    await _flag.save({'done': true});
  }
}
