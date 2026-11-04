// Run from apps/pad after generating the adjacent evidence with audit.py.
import 'dart:convert';
import 'dart:io';

import 'package:aiclass_pad/features/learning/domain/mastery_model.dart';
import 'package:aiclass_pad/features/tutor/domain/turn_assembler.dart';
import 'package:aiclass_pad/features/tutor/domain/tutor_block.dart';
import 'package:aiclass_pad/features/tutor/domain/tutor_protocol.dart';
import 'package:aiclass_pad/features/tutor/domain/tutor_session.dart';
import 'package:aiclass_pad/shared/domain/problem.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final evidence = Directory(
    '../../docs/reviews/2026-10-30-agent-harness-loop/evidence',
  );
  final now = DateTime(2026, 10, 30);

  TutorSession replay(String name) {
    final data = jsonDecode(
      File('${evidence.path}/$name.json').readAsStringSync(),
    ) as Map<String, dynamic>;
    var session = TutorSession(
      id: 's1',
      problem: Problem.fromJson(data['problem'] as Map<String, dynamic>),
      startedAt: now,
    );
    for (final turn in data['turns'] as List<dynamic>) {
      for (final raw
          in (turn as Map<String, dynamic>)['events'] as List<dynamic>) {
        final pair = raw as List<dynamic>;
        final event = TutorEvent.fromJson({
          ...(pair[1] as Map<String, dynamic>),
          'event': pair[0],
        });
        session = TurnAssembler.apply(session, event, now);
      }
      if (turn['interrupted'] == true) {
        session = TurnAssembler.markInterrupted(session);
      }
    }
    return session;
  }

  test(
    'same delivered help reaches different client evidence classes by move tag',
    () {
      final outcomes = <String, PracticeOutcome>{};
      for (final move in ['socratic', 'explain']) {
        final session = replay('T3_help_$move');
        expect(session.isCompleted, isTrue);
        final outcome = session.outcome!;
        outcomes[move] = PracticeOutcome.fromTutor(
          solved: outcome.solved,
          maxHintLevel: outcome.maxHintLevel,
          wrongAttempts: outcome.wrongAttempts,
        );
      }
      // Characterizes the defect; a passing assertion does not make this desirable.
      expect(outcomes['socratic'], PracticeOutcome.independent);
      expect(outcomes['explain'], PracticeOutcome.helped);
    },
  );

  test(
    'withdrawn diagnosis survives actual gateway SSE and client reducer',
    () {
      final session = replay('T1_diagnosis_retraction');
      expect(session.isCompleted, isTrue);
      expect(session.outcome!.diagnosis, '把“绝对值最小”当成“数最小”');
    },
  );

  test('repeated passed checkpoint still leaves client waiting on the same question', () {
    final session = replay('T4_passed_checkpoint');
    expect(session.isCompleted, isFalse);
    expect(session.awaiting.kind, AwaitingKind.choice);
    expect(session.progress!.done, 1);
  });

  test('cancelled delivered hint remains in client history but final evidence is independent', () {
    final session = replay('T8_cancelled_help');
    expect(
      session.turns.any(
        (turn) =>
            turn.interrupted && turn.blocks.any((block) => block is HintBlock),
      ),
      isTrue,
    );
    final outcome = session.outcome!;
    expect(
      PracticeOutcome.fromTutor(
        solved: outcome.solved,
        maxHintLevel: outcome.maxHintLevel,
        wrongAttempts: outcome.wrongAttempts,
      ),
      PracticeOutcome.independent,
    );
  });
}
