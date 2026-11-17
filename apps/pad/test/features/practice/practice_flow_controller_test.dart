import 'dart:async';
import 'dart:io';

import 'package:aiclass_pad/core/error/app_exception.dart';
import 'package:aiclass_pad/core/storage/app_database.dart';
import 'package:aiclass_pad/core/utils/clock.dart';
import 'package:aiclass_pad/features/learning/learning.dart';
import 'package:aiclass_pad/features/mistakes/mistakes.dart';
import 'package:aiclass_pad/features/practice/data/mock/mock_practice_bank.dart';
import 'package:aiclass_pad/features/practice/data/mock/mock_practice_repository.dart';
import 'package:aiclass_pad/features/practice/data/mock/mock_subject_items.dart';
import 'package:aiclass_pad/features/practice/data/practice_providers.dart';
import 'package:aiclass_pad/features/practice/domain/practice_models.dart';
import 'package:aiclass_pad/features/practice/domain/practice_repository.dart';
import 'package:aiclass_pad/features/practice/presentation/practice_flow_controller.dart';
import 'package:aiclass_pad/shared/data/knowledge_catalog.dart';
import 'package:aiclass_pad/shared/data/profile_repository.dart';
import 'package:aiclass_pad/shared/data/settings_providers.dart';
import 'package:aiclass_pad/shared/domain/enums.dart';
import 'package:aiclass_pad/shared/domain/problem.dart';
import 'package:aiclass_pad/shared/domain/student_profile.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sembast/sembast.dart';

import '../../helpers.dart';

/// 可以让判分失败、让某些题取不到的模拟网关。
class _FlakyRepository implements PracticeRepository {
  _FlakyRepository(this.inner);

  final MockPracticeRepository inner;
  Object? checkError;
  Set<String> hidden = {};

  @override
  Future<List<PracticeSetPlan>> recommend(RecommendQuery query) =>
      inner.recommend(query);

  @override
  Future<List<KpBankStat>> kpStats() => inner.kpStats();

  @override
  Future<ProblemPage> listProblems({
    required String kp,
    ProblemType? type,
    int? difficulty,
    int offset = 0,
    int limit = 30,
  }) => inner.listProblems(
    kp: kp,
    type: type,
    difficulty: difficulty,
    offset: offset,
    limit: limit,
  );

  @override
  Future<List<Problem>> problems(List<String> ids) => inner.problems([
    for (final id in ids)
      if (!hidden.contains(id)) id,
  ]);

  /// 每次判分带来的预计答对率。
  final checkPredicted = <double?>[];

  /// false：模拟这道题已经下架（网关回 evidence: false）。
  bool evidence = true;

  /// 每次判分带来的逐题模式上下文（别的组是 null）。
  final checkContexts = <CheckContext?>[];

  @override
  Future<CheckResult> check(
    String problemId,
    PlayerAnswer answer, {
    double? predicted,
    CheckContext? context,
  }) async {
    final error = checkError;
    if (error != null) {
      checkError = null;
      throw error;
    }
    checkPredicted.add(predicted);
    checkContexts.add(context);
    final result = await inner.check(problemId, answer, predicted: predicted);
    return evidence ? result : result.copyWith(evidence: false);
  }

  /// 逐题推题收到的请求；[nextErrors] 不为 0 时这么多次取不到（断网）。
  final nextQueries = <AdaptiveQuery>[];
  int nextErrors = 0;

  /// 不为 null：逐题推题照这个回（模拟网关说该停了之类）。
  AdaptiveStep? nextOverride;

  @override
  Future<AdaptiveStep> nextProblem(AdaptiveQuery query) async {
    nextQueries.add(query);
    if (nextErrors > 0) {
      nextErrors--;
      throw const NetworkException('offline');
    }
    return nextOverride ?? await inner.nextProblem(query);
  }

  /// 按需出题收到的请求。
  final generateQueries = <GenerateQuery>[];

  @override
  Future<GenerateStatus> generate(GenerateQuery query) {
    generateQueries.add(query);
    return inner.generate(query);
  }

  final reports = <(String, ProblemReportReason)>[];

  @override
  Future<void> report(String problemId, ProblemReportReason reason) async =>
      reports.add((problemId, reason));

  /// 让提示取不到（断网）。
  Object? hintError;
  final hintCalls = <(String, int)>[];

  /// 让提示迟迟不回来（模拟网络慢）：放行之前一直等着。
  Completer<void>? hintGate;

  @override
  Future<PracticeHint> hint(String problemId, int level) async {
    hintCalls.add((problemId, level));
    final gate = hintGate;
    if (gate != null) await gate.future;
    final error = hintError;
    if (error != null) {
      hintError = null;
      throw error;
    }
    return inner.hint(problemId, level);
  }
}

void main() {
  late AppDatabase database;
  late FakeClock clock;
  late _FlakyRepository repository;
  late ProviderContainer container;

  /// 同一个数据库、时钟和模拟网关上的一个 App（再建一个就是杀进程以后重新打开）。
  /// [allSubjects]：目录里带上数学之外的科目（和正式环境一样），默认只有数学。
  ProviderContainer makeContainer({bool allSubjects = false}) =>
      ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(database),
          knowledgeCatalogProvider.overrideWith(
            (ref) async => allSubjects
                ? KnowledgeCatalog([
                    ...loadKnowledgeCatalog().all,
                    for (final subject in KnowledgeCatalog.importedSubjects)
                      ...KnowledgeCatalog.parsePoints(
                        File(KnowledgeCatalog.subjectAssetPath(subject))
                            .readAsStringSync(),
                        subject: subject,
                      ),
                  ])
                : loadKnowledgeCatalog(),
          ),
          initialProfileProvider.overrideWithValue(
            StudentProfile(
              id: 's1',
              nickname: '小明',
              grade: Grade.grade8,
              textbook: TextbookEdition.pep,
              createdAt: DateTime(2026, 9),
            ),
          ),
          clockProvider.overrideWithValue(clock),
          practiceRepositoryProvider.overrideWithValue(repository),
        ],
      );

  setUp(() async {
    database = await AppDatabase.inMemory();
    clock = FakeClock(DateTime(2026, 10, 3, 16));
    repository = _FlakyRepository(
      MockPracticeRepository(latency: Duration.zero),
    );
    container = makeContainer();
    // 保持流程控制器活着（正式环境里页面一直在监听它）
    container.listen(practiceFlowProvider, (_, _) {});
  });

  tearDown(() async {
    container.dispose();
    await database.db.close();
  });

  PracticeFlowController flow() =>
      container.read(practiceFlowProvider.notifier);
  PracticeFlow state() => container.read(practiceFlowProvider);
  FlowActive active() => state() as FlowActive;

  Future<PracticeSetPlan> plan({
    PracticeSetKind kind = PracticeSetKind.mixed,
    String? kp,
    List<KpMastery> mastery = const [],
  }) async => (await repository.recommend(
    RecommendQuery(
      grade: Grade.grade8,
      kinds: [kind],
      kp: kp,
      mastery: mastery,
    ),
  )).single;

  /// 用模拟题库里的标准答案作答当前这道题。
  Future<void> answer({required bool correct}) async {
    final s = active();
    final entry = [
      ...mockBank,
      ...mockGeneratedItems,
    ].firstWhere((e) => e.id == s.planned.id);
    final isChoice = entry.type == ProblemType.choice;
    final right = entry.answer;
    final wrong = isChoice ? (right == 'a' ? 'b' : 'a') : '9999';
    flow().select(
      PlayerAnswer(
        kind: isChoice ? AnswerKind.choice : AnswerKind.number,
        value: correct ? right : wrong,
      ),
    );
    await flow().submit();
  }

  Future<LearningSnapshot> snapshot() async =>
      (await container.read(learningServiceProvider.future)).snapshot();

  group('圈选帮助归属', () {
    test('实际看到板书后算完整帮助，观看不写学情，下一题重置', () async {
      await flow().start(await plan());
      final s = active();
      final before = await AppDatabase.practiceRecords.find(database.db);
      flow().recordExplanationHelp(sessionId: 'other', index: s.index);
      flow().recordExplanationHelp(sessionId: s.session.id, index: s.index + 1);
      expect(active().hintLevel, 0);
      flow().recordExplanationHelp(sessionId: s.session.id, index: s.index);
      expect(active().hintLevel, 4);
      expect(await AppDatabase.practiceRecords.find(database.db), before);
      await answer(correct: true);
      expect(active().session.answers.last.outcome, PracticeOutcome.tutored);
      await flow().next();
      expect(active().hintLevel, 0);
      flow().recordExplanationHelp(sessionId: s.session.id, index: s.index);
      expect(active().hintLevel, 0);
    });

    test('错组与错题回调不影响当前题，帮助不直接写学情', () async {
      await flow().start(await plan());
      final s = active();
      final before = await AppDatabase.practiceRecords.find(database.db);
      flow().recordCircleHelp(sessionId: 'other-session', index: s.index);
      flow().recordCircleHelp(sessionId: s.session.id, index: s.index + 1);
      expect(active().hintLevel, 0);
      flow().recordCircleHelp(sessionId: s.session.id, index: s.index);
      flow().recordCircleHelp(sessionId: s.session.id, index: s.index);
      expect(active().hintLevel, 1);
      expect(await AppDatabase.practiceRecords.find(database.db), before);
      await answer(correct: true);
      expect(active().session.answers.last.outcome, PracticeOutcome.helped);
      await flow().next();
      expect(active().hintLevel, 0);
      flow().recordCircleHelp(sessionId: s.session.id, index: s.index);
      expect(active().hintLevel, 0);
    });
  });

  group('开始', () {
    test('取到题就进入第一题的作答阶段', () async {
      final p = await plan();
      final started = flow().start(p);
      expect(state(), isA<FlowLoading>());
      await started;

      final s = active();
      expect(s.index, 0);
      expect(s.phase, QuestionPhase.answering);
      expect(s.total, p.size);
      expect(s.problem.id, p.problems.first.id);
      expect(s.draft, isNull);
      expect(s.canSubmit, isFalse);
    });

    test('开始时把当前学情存下来，结果页据此算变化', () async {
      await (await container.read(learningServiceProvider.future)).record(
        PracticeRecord(
          id: 'r0',
          problemId: 'earlier',
          kpIds: const ['m8a-triangle'],
          outcome: PracticeOutcome.independent,
          difficulty: 2,
          type: ProblemType.fill,
          source: PracticeSource.recommend,
          at: clock.now(),
        ),
      );
      await flow().start(await plan());
      expect(active().session.before.map((m) => m.kpId), ['m8a-triangle']);
    });

    test('取不到的题被去掉，其余照常做', () async {
      final p = await plan();
      repository.hidden = {p.problems.first.id};
      await flow().start(p);
      expect(active().total, p.size - 1);
      expect(
        active().session.plan.problems.map((x) => x.id),
        isNot(contains(p.problems.first.id)),
      );
    });

    test('一道都取不到：提示内容暂时取不到，可以重试', () async {
      final p = await plan();
      repository.hidden = {for (final x in p.problems) x.id};
      await flow().start(p);
      final s = state() as FlowFailed;
      expect(s.error, isA<ContentUnavailableException>());

      repository.hidden = {};
      await flow().retry();
      expect(state(), isA<FlowActive>());
    });

    test('进行中的一组存在本地', () async {
      await flow().start(await plan());
      final saved = await container
          .read(practiceSessionRepositoryProvider)
          .loadCurrent();
      expect(saved, isNotNull);
      expect(saved!.id, active().session.id);
    });
  });

  group('作答', () {
    setUp(() async => flow().start(await plan()));

    test('没选之前不能提交', () async {
      await flow().submit();
      expect(active().phase, QuestionPhase.answering);
      expect(active().session.answers, isEmpty);
    });

    test('答对：进入反馈阶段，掌握度当场更新', () async {
      final kp = active().planned.kpIds.first;
      final before = (await snapshot()).estimateOf(kp);
      await answer(correct: true);

      final s = active();
      expect(s.phase, QuestionPhase.feedback);
      expect(s.check!.correct, isTrue);
      expect(s.session.answers.single.outcome, PracticeOutcome.independent);
      expect(s.session.correct, 1);
      final snap = await snapshot();
      expect(snap.hasEvidence(kp), isTrue);
      expect(snap.masteryOf(kp)!, greaterThan(before));
    });

    test('判分时带上这道题的预计答对率（网关用来校准难度）', () async {
      final predicted = active().planned.predicted;
      await answer(correct: true);
      expect(repository.checkPredicted, [predicted]);
    });

    test('已下架的题（evidence 为 false）：照常显示对错，只记活动，不进错题本，掌握度不变', () async {
      final kp = active().planned.kpIds.first;
      final before = (await snapshot()).estimateOf(kp);
      repository.evidence = false;
      await answer(correct: false);
      expect(active().check!.evidence, isFalse);
      expect(active().session.answers.single.addedToMistakes, isFalse);
      expect(await container.read(mistakeRepositoryProvider).getAll(), isEmpty);
      final records = await AppDatabase.practiceRecords.find(database.db);
      final record = PracticeRecord.fromJson(records.last.value);
      expect(record.evidenceKind, EvidenceKind.activityOnly);
      expect(record.evidenceApplied, isFalse);
      expect((await snapshot()).estimateOf(kp), before);
    });

    test('答对不进错题本', () async {
      await answer(correct: true);
      expect(await container.read(mistakeRepositoryProvider).getAll(), isEmpty);
    });

    test('答错：进错题本（来源：练习），带标准答案和解析，进入第一级复习', () async {
      final problemId = active().planned.id;
      await answer(correct: false);

      expect(active().check!.correct, isFalse);
      expect(active().session.answers.single.outcome, PracticeOutcome.wrong);
      expect(active().session.answers.single.addedToMistakes, isTrue);
      final mistakes = await container.read(mistakeRepositoryProvider).getAll();
      expect(mistakes, hasLength(1));
      final m = mistakes.single;
      expect(m.problem.id, problemId);
      expect(m.source, MistakeSource.practice);
      expect(m.finalAnswer, isNotEmpty);
      expect(m.methodPoints, isNotEmpty);
      expect(m.knowledgePointIds, isNotEmpty);
      expect(m.isActive, isTrue);
      expect(m.review.level, 0);
    });

    test('答错：掌握度比答之前的估计低', () async {
      final kp = active().planned.kpIds.first;
      final before = (await snapshot()).estimateOf(kp);
      await answer(correct: false);
      final snap = await snapshot();
      expect(snap.masteryOf(kp)!, lessThan(before));
    });

    test('同一道题已经在错题本里，再错不重复加', () async {
      final problemId = active().planned.id;
      await answer(correct: false);
      // 另一组里又遇到同一道题并再次答错
      await flow().exit();
      clock.advance(const Duration(days: 2));
      final p = await plan();
      repository.hidden = {
        for (final x in p.problems)
          if (x.id != problemId) x.id,
      };
      // 保证新的一组里有这道题：直接用只含这道题的计划
      final single = p.copyWith(
        problems: [
          p.problems.firstWhere(
            (x) => x.id == problemId,
            orElse: () => p.problems.first,
          ),
        ],
      );
      repository.hidden = {};
      await flow().start(single);
      await answer(correct: false);
      final mistakes = await container.read(mistakeRepositoryProvider).getAll();
      expect(
        mistakes.where((m) => m.problem.id == single.problems.first.id),
        hasLength(1),
      );
    });

    test('只能在作答阶段改答案', () async {
      await answer(correct: true);
      flow().select(const PlayerAnswer(kind: AnswerKind.choice, value: 'z'));
      expect(active().draft!.value, isNot('z'));
    });

    test('判分没成功：输入保留，可以再点「检查」', () async {
      final entry = mockBank.firstWhere((e) => e.id == active().planned.id);
      final draft = PlayerAnswer(
        kind: entry.type == ProblemType.choice
            ? AnswerKind.choice
            : AnswerKind.number,
        value: entry.answer,
      );
      flow().select(draft);
      repository.checkError = const NetworkException('断网');
      await flow().submit();

      expect(active().phase, QuestionPhase.answering);
      expect(active().draft, draft);
      expect(active().error, isA<NetworkException>());
      expect(active().session.answers, isEmpty);

      await flow().submit();
      expect(active().phase, QuestionPhase.feedback);
      expect(active().error, isNull);
      expect(active().check!.correct, isTrue);
    });

    test('每答完一题就存一次', () async {
      await answer(correct: true);
      final saved = await container
          .read(practiceSessionRepositoryProvider)
          .loadCurrent();
      expect(saved!.answers, hasLength(1));
    });

    test('记录每题用时', () async {
      clock.advance(const Duration(seconds: 42));
      await answer(correct: true);
      expect(active().session.answers.single.durationMs, 42000);
    });
  });

  group('往下做', () {
    setUp(() async => flow().start(await plan()));

    test('反馈条上的「继续」进入下一题，清空输入', () async {
      await answer(correct: true);
      await flow().next();
      final s = active();
      expect(s.index, 1);
      expect(s.phase, QuestionPhase.answering);
      expect(s.draft, isNull);
      expect(s.check, isNull);
    });

    test('没判分之前「继续」不起作用', () async {
      await flow().next();
      expect(active().index, 0);
    });

    test('跳过：不计入掌握度，直接下一题', () async {
      final kp = active().planned.kpIds.first;
      await flow().skip();
      expect(active().index, 1);
      expect(active().session.answers.single.outcome, PracticeOutcome.skipped);
      expect((await snapshot()).hasEvidence(kp), isFalse);
      // 但记下来了，不会再推给他
      final seen = await (await container.read(learningServiceProvider.future))
          .seenProblemIds();
      expect(seen, contains(active().session.answers.single.problemId));
    });

    test('最近连续答错 3 题算"吃力"', () async {
      for (var i = 0; i < 3; i++) {
        expect(active().struggling, isFalse);
        await answer(correct: false);
        await flow().next();
      }
      expect(active().struggling, isTrue);
    });

    test('答对一题，就不算吃力', () async {
      await answer(correct: false);
      await flow().next();
      await answer(correct: false);
      await flow().next();
      await answer(correct: true);
      await flow().next();
      expect(active().struggling, isFalse);
    });
  });

  group('做完', () {
    test('全做完进入小结：成绩、掌握度变化、清掉存档', () async {
      final p = await plan();
      await flow().start(p);
      for (var i = 0; i < p.size; i++) {
        await answer(correct: true);
        await flow().next();
      }
      final done = state() as FlowDone;
      final result = done.result;
      expect(result.session.correct, p.size);
      expect(result.session.independent, p.size);
      expect(result.perfect, isTrue);
      expect(result.weakKp, isNull);
      expect(result.mistakesAdded, 0);
      expect(result.changes, isNotEmpty);
      expect(result.changes.every((c) => c.isNew), isTrue);
      expect(result.changes.every((c) => c.after > 0.4), isTrue);
      expect(
        await container.read(practiceSessionRepositoryProvider).loadCurrent(),
        isNull,
      );
    });

    test('有答错的：小结里指出最薄弱的知识点，并告知加入了几道错题', () async {
      final p = await plan();
      await flow().start(p);
      for (var i = 0; i < p.size; i++) {
        await answer(correct: i != 1);
        await flow().next();
      }
      final result = (state() as FlowDone).result;
      expect(result.session.wrong, 1);
      expect(result.perfect, isFalse);
      expect(result.mistakesAdded, 1);
      final wrongKp = result.session.answers[1].kpIds.first;
      expect(result.weakKp, wrongKp);
    });

    test('别的科目有答错的：不等结果地请网关照着这一科的错题出这一章的题；数学不请', () async {
      container.dispose();
      container = makeContainer(allSubjects: true)
        ..listen(practiceFlowProvider, (_, _) {});
      // 模拟网关先把语文这一章的题出好：第一次问开始出，第二次出好
      const ask = GenerateQuery(
        subject: Subject.chinese,
        grade: Grade.grade8,
        kp: 'cn7a-1',
      );
      await repository.generate(ask);
      await repository.generate(ask);
      final chinese = (await repository.recommend(
        const RecommendQuery(
          grade: Grade.grade8,
          subject: Subject.chinese,
          kinds: [PracticeSetKind.chapter],
          kp: 'cn7a-1',
        ),
      )).single;
      await flow().start(chinese);
      final missed = active().planned.id;
      for (var i = 0; i < chinese.size; i++) {
        final problem = active().problem;
        final right = mockSubjectItems[Subject.chinese]!
            .firstWhere((item) => item.stem == problem.stem)
            .answer;
        flow().select(
          PlayerAnswer(
            kind: AnswerKind.choice,
            value: i == 0 ? (right == 'a' ? 'b' : 'a') : right,
          ),
        );
        await flow().submit();
        await flow().next();
      }
      expect(state(), isA<FlowDone>());
      await pumpEventQueue(times: 100);
      final query = repository.generateQueries.last;
      expect(repository.generateQueries, hasLength(3));
      expect(query.subject, Subject.chinese);
      expect(query.kp, 'cn7a-1');
      expect(query.wrong, [missed]);
      expect(query.seen, contains(missed));
      expect(query.mastery.single.kpId, 'cn7a-1');

      // 数学的错题不请出题：数学的题来自题库
      final math = await plan();
      await flow().start(math);
      for (var i = 0; i < math.size; i++) {
        await answer(correct: false);
        await flow().next();
      }
      expect(state(), isA<FlowDone>());
      await pumpEventQueue(times: 100);
      expect(repository.generateQueries, hasLength(3));
    });

    test('一组全跳过：没有掌握度变化', () async {
      final p = await plan();
      await flow().start(p);
      for (var i = 0; i < p.size; i++) {
        await flow().skip();
      }
      final result = (state() as FlowDone).result;
      expect(result.changes, isEmpty);
      expect(result.session.correct, 0);
    });

    test('小结可以关掉', () async {
      final p = await plan();
      await flow().start(p);
      for (var i = 0; i < p.size; i++) {
        await flow().skip();
      }
      flow().dismissResult();
      expect(state(), isA<FlowIdle>());
    });
  });

  group('中途退出和继续', () {
    test('退出后已做完的题保留，可以接着做', () async {
      final p = await plan();
      await flow().start(p);
      await answer(correct: true);
      await flow().next();
      await answer(correct: false);
      await flow().exit();
      expect(state(), isA<FlowIdle>());

      final saved = await container.read(resumableSessionProvider.future);
      expect(saved, isNotNull);
      expect(saved!.answers, hasLength(2));

      await flow().resume(saved);
      final s = active();
      expect(s.index, 2);
      expect(s.phase, QuestionPhase.answering);
      expect(s.session.answers, hasLength(2));
      expect(s.problem.id, p.problems[2].id);
    });

    test('还没做任何一题就退出：不留存档', () async {
      await flow().start(await plan());
      await flow().exit();
      expect(await container.read(resumableSessionProvider.future), isNull);
    });

    test('超过一天没做完的作废', () async {
      await flow().start(await plan());
      await answer(correct: true);
      await flow().exit();
      clock.advance(const Duration(days: 2));
      container.invalidate(resumableSessionProvider);
      expect(await container.read(resumableSessionProvider.future), isNull);
    });

    test('接着做时，已经做过的题不再取，开始时的学情保留', () async {
      final p = await plan();
      await flow().start(p);
      final before = active().session.before;
      await answer(correct: true);
      await flow().exit();
      final saved = (await container.read(resumableSessionProvider.future))!;
      await flow().resume(saved);
      expect(active().bodies.keys, isNot(contains(p.problems.first.id)));
      expect(active().session.before, before);
    });
  });

  group('给我一个提示', () {
    setUp(() async => flow().start(await plan()));

    test('一级一级要：先 L1 方向，再 L2 关键一步，到头了就不再要', () async {
      expect(active().hintLevel, 0);
      await flow().requestHint();
      expect(active().hints.map((h) => h.level), [1]);
      expect(active().hintLoading, isFalse);
      await flow().requestHint();
      expect(active().hints.map((h) => h.level), [1, 2]);
      expect(active().hints.first.hint, isNot(active().hints.last.hint));

      await flow().requestHint(); // 没有 L3
      expect(active().hints, hasLength(2));
      expect(repository.hintCalls.map((c) => c.$2), [1, 2]);
      expect(
        repository.hintCalls.every((c) => c.$1 == active().planned.id),
        isTrue,
      );
    });

    test('家长把提示严格度设成"严格"：只给 L1', () async {
      await container
          .read(parentSettingsProvider.notifier)
          .update((p) => p.copyWith(hintStrictness: HintStrictness.strict));
      await flow().requestHint();
      await flow().requestHint();
      expect(active().hints.map((h) => h.level), [1]);
      expect(repository.hintCalls, hasLength(1));
    });

    test('取不到（断网）：这一级不算用过，可以再要', () async {
      repository.hintError = const NetworkException('offline');
      await flow().requestHint();
      expect(active().hints, isEmpty);
      expect(active().hintError, isA<NetworkException>());
      expect(active().hintLoading, isFalse);

      await flow().requestHint();
      expect(active().hints.map((h) => h.level), [1]);
      expect(active().hintError, isNull);
      expect(repository.hintCalls.map((c) => c.$2), [
        1,
        1,
      ], reason: '第二次要的还是 L1');
    });

    test('用了提示再做对：是"带提示答对"（带帮助），记下用了几级', () async {
      final kp = active().planned.kpIds.first;
      await flow().requestHint();
      await answer(correct: true);
      final done = active().session.answers.single;
      expect(done.outcome, PracticeOutcome.helped);
      expect(done.hintLevel, 1);
      // 带帮助的证据 0.6，比独立答对少：掌握度记下了，但没有独立答对那么多
      expect((await snapshot()).hasEvidence(kp), isTrue);
      expect(active().hints, hasLength(1), reason: '答完之后提示还留在题目下面');
    });

    test('用了两级提示再做对：仍是带帮助（L3 以下）', () async {
      await flow().requestHint();
      await flow().requestHint();
      await answer(correct: true);
      expect(active().session.answers.single.outcome, PracticeOutcome.helped);
      expect(active().session.answers.single.hintLevel, 2);
    });

    test('用了提示还是答错：就是答错', () async {
      await flow().requestHint();
      await answer(correct: false);
      expect(active().session.answers.single.outcome, PracticeOutcome.wrong);
      expect(active().session.answers.single.hintLevel, 1);
    });

    test('没用提示做对：独立答对，hintLevel 是 0', () async {
      await answer(correct: true);
      expect(
        active().session.answers.single.outcome,
        PracticeOutcome.independent,
      );
      expect(active().session.answers.single.hintLevel, 0);
    });

    test('只能在作答阶段要：判分之后不能再要', () async {
      await answer(correct: true);
      await flow().requestHint();
      expect(active().hints, isEmpty);
      expect(repository.hintCalls, isEmpty);
    });

    test('换题之后提示清空，不带到下一题', () async {
      await flow().requestHint();
      await answer(correct: true);
      await flow().next();
      expect(active().index, 1);
      expect(active().hints, isEmpty);
      expect(active().hintLevel, 0);
    });

    test('跳过这题：提示也清空，不记证据', () async {
      await flow().requestHint();
      await flow().skip();
      expect(active().hints, isEmpty);
      expect(active().session.answers.single.outcome, PracticeOutcome.skipped);
    });

    test('正在取的时候不会重复要', () async {
      final gate = Completer<void>();
      repository.hintGate = gate;
      final first = flow().requestHint();
      await Future<void>.delayed(Duration.zero);
      expect(active().hintLoading, isTrue);
      await flow().requestHint();
      expect(repository.hintCalls, hasLength(1));
      gate.complete();
      await first;
      expect(active().hints, hasLength(1));
      expect(active().hintLoading, isFalse);
    });

    test('提示还没回来学生就交了答案：这条提示作废，也不算用过', () async {
      final gate = Completer<void>();
      repository.hintGate = gate;
      final pending = flow().requestHint();
      await Future<void>.delayed(Duration.zero);

      await answer(correct: true);
      expect(
        active().session.answers.single.outcome,
        PracticeOutcome.independent,
      );

      gate.complete();
      await pending;
      expect(active().hints, isEmpty);
      expect(active().hintLoading, isFalse);
    });
  });

  group('AI 带我做', () {
    test('答错后的补讲返回：不重复记题、不跳题，保留原判分反馈', () async {
      await answer(correct: false);
      final answerBefore = active().session.answers.single;
      await flow().tutorReturned(
        completed: true,
        solved: true,
        maxHintLevel: 3,
      );
      expect(active().index, 0);
      expect(active().phase, QuestionPhase.feedback);
      expect(active().check!.correct, isFalse);
      expect(active().session.answers, [
        answerBefore.copyWith(remedialCompleted: true),
      ]);
      await flow().next();
      expect(active().index, 1);
    });

    setUp(() async => flow().start(await plan()));

    test('讲完回来：这题标成已做，进度条按讲题的结果上色，证据由讲题那边记', () async {
      final kp = active().planned.kpIds.first;
      final setId = active().session.id;
      final problemId = active().planned.id;
      await flow().tutorReturned(
        completed: true,
        solved: true,
        maxHintLevel: 3,
        wrongAttempts: 1,
      );
      expect(active().index, 1);
      expect(active().session.answers.single.outcome, PracticeOutcome.tutored);
      // 这里不重复记（讲题完成时已经记过）
      expect((await snapshot()).hasEvidence(kp), isFalse);
      final records = await container
          .read(learningRepositoryProvider)
          .recentRecords();
      expect(records.single.setId, setId);
      expect(records.single.viaTutor, isTrue);
      expect(records.single.evidenceApplied, isFalse);
      await flow().tutorReturned(
        completed: true,
        solved: true,
        problemId: problemId,
      );
      expect(active().index, 1, reason: '迟到的同题回调不能完成下一题');
      expect(active().session.answers, hasLength(1));
    });

    test('一个提示都没用就做出来：独立完成', () async {
      await flow().tutorReturned(
        completed: true,
        solved: true,
        independenceEligible: true,
      );
      expect(
        active().session.answers.single.outcome,
        PracticeOutcome.independent,
      );
    });

    test('没讲完就回来了：算跳过', () async {
      await flow().tutorReturned(completed: false);
      expect(active().session.answers.single.outcome, PracticeOutcome.skipped);
    });
  });

  group('逐题模式（AI 精准学第一版）', () {
    const kp = 'm7a-linear-eq';
    const skill = 'm7a-linear-eq.solve-basic';

    /// 和「练这个细则」开始时一样：先问逐题推题，回了题就包成一组。
    Future<PracticeSetPlan> adaptivePlan({int limit = 3}) async {
      final item = await flow().nextAdaptive(
        kp: kp,
        skill: skill,
        size: limit,
      ) as AdaptiveItem;
      return PracticeSetPlan(
        id: 'adaptive-test',
        kind: PracticeSetKind.chapter,
        focusKp: kp,
        predictedSuccess: item.problem.predicted,
        reasons: [item.reason],
        problems: [item.problem],
        skill: skill,
        skillMatched: 1,
        adaptive: true,
        limit: limit,
      );
    }

    Future<Map<String, SkillState>> skillStates() async =>
        (await container.read(learningServiceProvider.future)).skillStates();

    Future<PracticeRecord> lastRecord() async => PracticeRecord.fromJson(
      (await AppDatabase.practiceRecords.find(database.db)).last.value,
    );

    /// 正常的作答速度（不是「3 秒内交的」）。
    Future<void> answerSlowly({required bool correct}) async {
      clock.advance(const Duration(seconds: 20));
      await answer(correct: correct);
    }

    test('题一道一道接上：判分带选题编号，记录带细则，进度条按最多几题画，做满了结束', () async {
      await flow().start(await adaptivePlan());
      expect(active().total, 3);
      expect(active().session.plan.problems, hasLength(1));
      final first = active().planned;
      expect(first.selection, isNotNull);

      await answerSlowly(correct: true);
      final context = repository.checkContexts.single!;
      expect(context.selection, first.selection);
      expect(context.first, isTrue);
      expect(context.hinted, isFalse);
      expect(context.fast, isFalse);
      expect(context.durationMs, 20000);
      final record = await lastRecord();
      expect(record.skills, first.skills);
      expect(record.itemB, first.b);
      expect(record.selectionId, first.selection);
      expect(record.fast, isFalse);
      expect((await skillStates())[skill]!.n, 1);
      expect(active().session.isComplete, isFalse);

      await flow().next();
      expect(active().index, 1);
      expect(active().phase, QuestionPhase.answering);
      expect(active().session.plan.problems, hasLength(2));
      expect(active().planned.id, isNot(first.id));
      expect(active().problem.id, active().planned.id);
      expect(repository.nextQueries.last.done, [first.id]);
      expect(repository.nextQueries.last.skills[skill]!.n, 1);
      final saved = await container
          .read(practiceSessionRepositoryProvider)
          .loadCurrent();
      expect(saved!.plan.problems, hasLength(2), reason: '接上的题先存盘');

      await answerSlowly(correct: true);
      expect(repository.checkContexts.last!.first, isFalse);
      await flow().next();
      await answerSlowly(correct: false);
      expect(active().session.isComplete, isTrue, reason: '做满 3 题');
      await flow().next();
      final done = (state() as FlowDone).result;
      expect(done.stop, AdaptiveStopReason.size);
      expect(done.session.size, 3);
      expect(done.plan.skillMatched, 3);
      expect(
        repository.nextQueries,
        hasLength(3),
        reason: '开始 1 次，前两题答完各 1 次；做满了不再问',
      );
    });

    test('3 秒内交的、用了提示的都告诉网关', () async {
      await flow().start(await adaptivePlan());
      await flow().requestHint();
      await answer(correct: true);
      final context = repository.checkContexts.single!;
      expect(context.fast, isTrue);
      expect(context.hinted, isTrue);
      expect((await lastRecord()).fast, isTrue);
      // 用了提示再做对按没做对算
      expect((await skillStates())[skill]!.recent.single.correct, isFalse);
    });

    test('网关说这一组该停了：反馈条先换成「看小结」，结果页带上原因', () async {
      await flow().start(await adaptivePlan(limit: 6));
      repository.nextOverride = const AdaptiveStopped(
        AdaptiveStopReason.mastered,
      );
      await answerSlowly(correct: true);
      await pumpEventQueue();
      expect(active().session.stop, AdaptiveStopReason.mastered);
      expect(active().session.isComplete, isTrue);

      await flow().next();
      final done = (state() as FlowDone).result;
      expect(done.stop, AdaptiveStopReason.mastered);
      expect(done.session.size, 1);
      expect(
        await container.read(practiceSessionRepositoryProvider).loadCurrent(),
        isNull,
      );
    });

    test('后台没取到下一题：点「继续」时再试一次，取到了就接着做', () async {
      await flow().start(await adaptivePlan(limit: 6));
      repository.nextErrors = 1;
      await answerSlowly(correct: true);
      await pumpEventQueue();
      expect(active().session.stop, isNull, reason: '断网不等于该停了');

      await flow().next();
      expect(active().index, 1);
      expect(repository.nextQueries, hasLength(3));
    });

    test('一直取不到：这一组先到这里，做过的题照常记', () async {
      await flow().start(await adaptivePlan(limit: 6));
      repository.nextErrors = 2;
      await answerSlowly(correct: false);
      await flow().next();
      final done = (state() as FlowDone).result;
      expect(done.stop, AdaptiveStopReason.offline);
      expect(done.session.answers.single.outcome, PracticeOutcome.wrong);
      expect((await skillStates())[skill]!.recent.single.correct, isFalse);
    });

    test('跳过也接下一题，跳过不算证据', () async {
      await flow().start(await adaptivePlan(limit: 6));
      final first = active().planned.id;
      await flow().skip();
      expect(active().index, 1);
      expect(active().planned.id, isNot(first));
      expect(repository.nextQueries.last.done, [first]);
      expect(await skillStates(), isEmpty);
    });

    test('杀进程以后接着做：已有的题都答完了，先补问一次下一题', () async {
      await flow().start(await adaptivePlan(limit: 6));
      await answerSlowly(correct: true);
      await pumpEventQueue(); // 等后台那次取完，再"杀进程"

      // 同一个数据库上重新打开 App：内存里取好的下一题没了
      final restarted = makeContainer()
        ..listen(practiceFlowProvider, (_, _) {});
      addTearDown(restarted.dispose);
      final saved = await restarted.read(resumableSessionProvider.future);
      expect(saved, isNotNull, reason: '没做满、也没停，还能接着做');
      expect(saved!.plan.problems, hasLength(1));
      final asked = repository.nextQueries.length;

      await restarted.read(practiceFlowProvider.notifier).resume(saved);
      final s = restarted.read(practiceFlowProvider) as FlowActive;
      expect(s.index, 1);
      expect(s.session.answers, hasLength(1));
      expect(s.session.plan.problems, hasLength(2));
      expect(s.total, 6);
      expect(repository.nextQueries, hasLength(asked + 1));
    });

    test('别的组照旧：判分不带逐题的东西，不问逐题推题，记录不带细则', () async {
      await flow().start(await plan());
      await answerSlowly(correct: true);
      expect(repository.checkContexts.single, isNull);
      expect(repository.nextQueries, isEmpty);
      final record = await lastRecord();
      expect(record.skills, isEmpty);
      expect(record.itemB, isNull);
      expect(record.selectionId, isNull);
      expect(record.fast, isFalse);
      expect(active().total, active().session.size);
      expect(await skillStates(), isEmpty);
    });
  });
}
