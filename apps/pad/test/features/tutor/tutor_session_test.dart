import 'dart:convert';
import 'dart:io';

import 'package:aiclass_pad/core/storage/app_database.dart';
import 'package:aiclass_pad/core/utils/clock.dart';
import 'package:aiclass_pad/features/tutor/data/local_tutor_session_repository.dart';
import 'package:aiclass_pad/features/tutor/domain/tutor_block.dart';
import 'package:aiclass_pad/features/tutor/domain/tutor_protocol.dart';
import 'package:aiclass_pad/features/tutor/domain/tutor_session.dart';
import 'package:aiclass_pad/shared/domain/problem.dart';
import 'package:aiclass_pad/shared/ink/ink_models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sembast/sembast.dart';

void main() {
  test('file database reopen retains formulas, source image, ink and interrupted text', () async {
    final folder = await Directory.systemTemp.createTemp('tutor-history-');
    addTearDown(() => folder.delete(recursive: true));
    final image = File('${folder.path}/problems/original.png');
    await image.parent.create();
    await image.writeAsBytes(
      base64Decode(
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+jRZkAAAAASUVORK5CYII=',
      ),
    );
    final path = '${folder.path}/history.db';
    var database = await AppDatabase.open(databasePath: path);
    var repository = LocalTutorSessionRepository(database, const Clock());
    final session =
        (await repository.create(
          const Problem(
            id: 'history-equation',
            stem: r'解释 $x^2+\frac{1}{2}$ 的含义。',
            imagePath: 'problems/original.png',
          ),
        )).copyWith(
          turns: const [
            TutorTurn(
              id: 'completed',
              role: TurnRole.tutor,
              blocks: [
                TutorBlock.math(id: 'formula', latex: r'x^2+\frac{1}{2}'),
              ],
            ),
            TutorTurn(
              id: 'question-1',
              role: TurnRole.student,
              input: StudentInput.text(text: '平方是什么意思？'),
              displayText: '平方是什么意思？',
            ),
            TutorTurn(
              id: 'partial',
              role: TurnRole.tutor,
              blocks: [TutorBlock.text(id: 'partial-text', markdown: '平方表示')],
              interrupted: true,
            ),
          ],
        );
    await repository.save(session);
    await repository.saveScratch(session.id, const [
      InkStroke(
        id: 'ink-1',
        points: [InkPoint(12, 24, .5), InkPoint(32, 44, .8)],
        color: InkColor.blue,
        width: 3,
      ),
    ]);
    await database.db.close();
    database = await AppDatabase.open(databasePath: path);
    addTearDown(database.db.close);
    repository = LocalTutorSessionRepository(database, const Clock());
    final restored = (await repository.get(session.id))!;
    expect(restored.problem.stem, r'解释 $x^2+\frac{1}{2}$ 的含义。');
    expect(restored.turns.map((t) => t.id), [
      'completed',
      'question-1',
      'partial',
    ]);
    expect(
      (restored.turns.first.blocks.single as MathBlock).latex,
      r'x^2+\frac{1}{2}',
    );
    expect((restored.turns.last.blocks.single as TextBlock).markdown, '平方表示');
    expect(restored.turns.last.interrupted, isTrue);
    expect(
      restored.inputHistory,
      isEmpty,
      reason: 'displayed partial text is not a committed answer',
    );
    expect(restored.lastReplyUnfinished, isTrue);
    expect(
      File('${folder.path}/${restored.problem.imagePath}').existsSync(),
      isTrue,
    );
    final ink = (await repository.loadScratch(session.id)).single;
    expect(ink.id, 'ink-1');
    expect(ink.points.map((p) => [p.x, p.y, p.pressure]), [
      [12, 24, .5],
      [32, 44, .8],
    ]);
    expect(ink.color, InkColor.blue);
    expect(await AppDatabase.practiceRecords.count(database.db), 0);
    expect(await AppDatabase.kpMastery.count(database.db), 0);
  });

  const a = StudentInput.choice(key: 'a');
  const b = StudentInput.choice(key: 'b');

  TutorTurn reply(String id, {bool interrupted = false}) => TutorTurn(
    id: id,
    role: TurnRole.tutor,
    blocks: [TutorBlock.text(id: '$id-b', markdown: '……')],
    interrupted: interrupted,
  );

  TutorTurn student(String id, StudentInput input) =>
      TutorTurn(id: id, role: TurnRole.student, input: input);

  TutorSession sessionOf(List<TutorTurn> turns) => TutorSession(
    id: 's1',
    problem: const Problem(id: 'p1', stem: '题目'),
    turns: turns,
    startedAt: DateTime(2026, 9, 29),
  );

  test('每个输入都得到完整回复：全部算作历史', () {
    final session = sessionOf([
      reply('t1'),
      student('s1', a),
      reply('t2'),
      student('s2', b),
      reply('t3'),
    ]);
    expect(session.inputHistory, [a, b]);
    expect(session.lastReplyUnfinished, isFalse);
    expect(session.lastInput, b);
  });

  test('回复被打断的输入不算历史，恢复时提示重试', () {
    final session = sessionOf([
      reply('t1'),
      student('s1', a),
      reply('t2'),
      student('s2', b),
      reply('t3', interrupted: true),
    ]);
    expect(session.inputHistory, [a]);
    expect(session.lastReplyUnfinished, isTrue);
    expect(session.lastInput, b);
  });

  test('发出输入后还没收到回复：同样不算历史', () {
    final session = sessionOf([reply('t1'), student('s1', a)]);
    expect(session.inputHistory, isEmpty);
    expect(session.lastReplyUnfinished, isTrue);
    expect(session.lastInput, a);
  });

  test('开场回复就被打断：没有可重发的输入', () {
    final session = sessionOf([reply('t1', interrupted: true)]);
    expect(session.inputHistory, isEmpty);
    expect(session.lastReplyUnfinished, isTrue);
    expect(session.lastInput, isNull);
  });
  test('模型上下文只含完整回合，不含中断输入或回复', () {
    final session = sessionOf([
      reply('intro'),
      student('s1', a),
      reply('r1'),
      student('s2', b),
      reply('r2', interrupted: true),
    ]);
    expect(session.conversation.map((m) => m.role), [
      'tutor',
      'student',
      'tutor',
    ]);
    expect(
      session.conversation.where((m) => m.role == 'student').single.content,
      'a',
    );
  });

  test('模型对话上下文有长度上限', () {
    final turns = <TutorTurn>[reply('intro')];
    for (var i = 0; i < 20; i++) {
      turns.add(student('s$i', a));
      turns.add(reply('r$i'));
    }
    expect(sessionOf(turns).conversation.length, 12);
  });
}
