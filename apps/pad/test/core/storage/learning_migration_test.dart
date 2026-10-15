import 'dart:io';

import 'package:aiclass_pad/core/storage/app_database.dart';
import 'package:aiclass_pad/features/learning/data/local_learning_repository.dart';
import 'package:aiclass_pad/features/learning/learning.dart';
import 'package:aiclass_pad/features/mistakes/data/local_mistake_repository.dart';
import 'package:aiclass_pad/features/mistakes/mistakes.dart';
import 'package:aiclass_pad/features/review/review.dart';
import 'package:aiclass_pad/features/tutor/tutor.dart';
import 'package:aiclass_pad/shared/domain/enums.dart';
import 'package:aiclass_pad/shared/domain/problem.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sembast/sembast_io.dart';

void main() {
  test('v1 升级保留历史学情、批注和复习，补齐已完成会话的手动收藏', () async {
    final directory = await Directory.systemTemp.createTemp(
      'aiclass-migration-',
    );
    addTearDown(() => directory.delete(recursive: true));
    final path = '${directory.path}/legacy.db';
    final legacy = await databaseFactoryIo.openDatabase(path, version: 1);
    final now = DateTime(2026, 10, 13);
    const problem = Problem(id: 'p', stem: '学生保留的题目批注');
    final session = TutorSession(
      id: 'session',
      problem: problem,
      startedAt: now,
      outcome: const SessionOutcome(
        solved: true,
        hintsUsed: 0,
        maxHintLevel: 0,
        wrongAttempts: 0,
        finalAnswer: '120',
        methodPoints: ['先列方程'],
        knowledgePointIds: ['new'],
        suggestedErrorCause: ErrorCause.calculation,
      ),
    );
    final entry = MistakeEntry(
      id: 'manual',
      problem: problem,
      source: MistakeSource.manual,
      sessionId: session.id,
      createdAt: now,
      errorCause: ErrorCause.values.first,
      knowledgePointIds: ['old'],
      masteredAt: now,
      review: ReviewState(
        level: 2,
        dueAt: now,
        history: [
          ReviewRecord(at: now, outcome: ReviewOutcome.independent, level: 1),
        ],
      ),
    );
    const mastery = KpMastery(kpId: 'old', theta: 1.2, n: 4);
    final activity = PracticeRecord(
      id: 'legacy',
      problemId: 'p',
      kpIds: ['old'],
      outcome: PracticeOutcome.independent,
      difficulty: 2,
      type: ProblemType.fill,
      source: PracticeSource.chapter,
      at: now,
    );
    final json = activity.toJson()
      ..remove('evidenceKind')
      ..remove('evidenceApplied')
      ..remove('viaTutor')
      ..['_atMs'] = now.millisecondsSinceEpoch;
    await AppDatabase.tutorSessions
        .record(session.id)
        .put(legacy, session.toJson());
    await AppDatabase.mistakes.record(entry.id).put(legacy, entry.toJson());
    await AppDatabase.kpMastery
        .record(mastery.kpId)
        .put(legacy, mastery.toJson());
    await AppDatabase.practiceRecords.record(activity.id).put(legacy, json);
    await legacy.close();

    final upgraded = await AppDatabase.open(databasePath: path);
    final learning = LocalLearningRepository(upgraded);
    final mistakes = LocalMistakeRepository(upgraded);
    final merged = (await mistakes.getById(entry.id))!;
    expect(merged.finalAnswer, '120');
    expect(merged.methodPoints, ['先列方程']);
    expect(merged.knowledgePointIds, ['old', 'new']);
    expect(merged.review, entry.review);
    expect(merged.problem, entry.problem);
    expect(merged.errorCause, entry.errorCause);
    expect(merged.masteredAt, now);
    expect((await learning.loadMastery())['old'], mastery);
    final saved = (await learning.recordById(activity.id))!;
    expect(saved.evidenceKind, EvidenceKind.objective);
    expect(saved.evidenceApplied, isTrue);
    expect(saved.viaTutor, isFalse);
    await upgraded.db.close();

    final reopened = await AppDatabase.open(databasePath: path);
    expect(await LocalMistakeRepository(reopened).getById(entry.id), merged);
    await reopened.db.close();
  });
}
