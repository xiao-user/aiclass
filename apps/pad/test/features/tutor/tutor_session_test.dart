import 'package:aiclass_pad/features/tutor/domain/tutor_block.dart';
import 'package:aiclass_pad/features/tutor/domain/tutor_protocol.dart';
import 'package:aiclass_pad/features/tutor/domain/tutor_session.dart';
import 'package:aiclass_pad/shared/domain/problem.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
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
}
