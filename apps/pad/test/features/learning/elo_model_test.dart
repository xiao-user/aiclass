import 'dart:convert';
import 'dart:io';

import 'package:aiclass_pad/features/learning/learning.dart';
import 'package:aiclass_pad/shared/domain/enums.dart';
import 'package:flutter_test/flutter_test.dart';

/// 和网关共享的用例：mastery_contract.json 的 `elo` 一节（网关 practice/elo.py 的函数生成，
/// tests/practice/make_mastery_contract.py）。`flutter test` 的工作目录是 apps/pad。
Map<String, dynamic> _elo() =>
    (jsonDecode(
          File('../../services/ai-gateway/tests/practice/mastery_contract.json')
              .readAsStringSync(),
        ) as Map<String, dynamic>)['elo']
        as Map<String, dynamic>;

List<Map<String, dynamic>> _rows(Object? value) =>
    (value! as List).cast<Map<String, dynamic>>();

double _num(Object? value) => (value! as num).toDouble();

List<SkillObservation> _recent(Object? rows) => [
  for (final r in _rows(rows))
    SkillObservation(
      correct: r['correct'] as bool,
      heavy: r['heavy'] as bool,
      days: _num(r['days']),
    ),
];

void main() {
  final contract = _elo();

  test('常数和网关一样', () {
    final c = contract['constants'] as Map<String, dynamic>;
    expect(EloModel.guessChoice, c['guessChoice']);
    expect(EloModel.studentA, c['studentA']);
    expect(EloModel.studentC, c['studentC']);
    expect(EloModel.thetaLimit, c['thetaLimit']);
    expect(EloModel.fastMs, c['fastMs']);
    expect(EloModel.fastCorrectWeight, c['fastCorrectWeight']);
    expect(EloModel.masteryTheta, closeTo(_num(c['masteryTheta']), 1e-8));
    expect(EloModel.minObservations, c['minObservations']);
    expect(EloModel.streak, c['streak']);
    expect(EloModel.heavyCorrect, c['heavyCorrect']);
    expect(EloModel.recentLimit, c['recentLimit']);
    expect(EloModel.spinObservations, c['spinObservations']);
    expect(EloModel.spinWindowDays, c['spinWindowDays']);
    expect([EloModel.bandLow, EloModel.bandHigh], c['band']);
    expect(EloModel.target, c['target']);
  });

  test('预计答对率和网关一样（选择题有蒙对的下限）', () {
    final rows = _rows(contract['predict']);
    expect(rows, isNotEmpty);
    for (final row in rows) {
      expect(
        EloModel.predict(
          _num(row['theta']),
          _num(row['b']),
          ProblemType.values.byName(row['type'] as String),
        ),
        closeTo(_num(row['expected']), 1e-8),
        reason: '$row',
      );
    }
  });

  test('证据怎么记和网关一样：用了提示再做对按没做对算，AI 带着做、跳过不算', () {
    for (final row in _rows(contract['observe'])) {
      final seen = EloModel.observe(
        PracticeOutcome.values.byName(row['outcome'] as String),
        fast: row['fast'] as bool,
      );
      final expected = row['expected'] as List?;
      expect(
        seen,
        expected == null ? isNull : (_num(expected[0]), _num(expected[1])),
        reason: '$row',
      );
    }
  });

  test('学生一侧的更新和网关一样', () {
    for (final row in _rows(contract['updateStudent'])) {
      final (theta, n) = EloModel.updateStudent(
        _num(row['theta']),
        _num(row['n']),
        _num(row['y']),
        _num(row['p']),
        _num(row['w']),
      );
      final expected = row['expected'] as List;
      expect(theta, closeTo(_num(expected[0]), 1e-8), reason: '$row');
      expect(n, closeTo(_num(expected[1]), 1e-12), reason: '$row');
    }
  });

  test('按作答记录重放出的细则学情和网关一样', () {
    final replay = contract['replay'] as Map<String, dynamic>;
    final start = {
      for (final MapEntry(:key, :value)
          in (replay['start'] as Map<String, dynamic>).entries)
        key: _num(value),
    };
    final now = DateTime(2026, 11, 14, 12);
    final records = [
      for (final (i, r) in _rows(replay['records']).indexed)
        PracticeRecord(
          id: 'r$i',
          problemId: 'p$i',
          kpIds: const ['k'],
          outcome: PracticeOutcome.values.byName(r['outcome'] as String),
          difficulty: r['difficulty'] as int,
          type: ProblemType.values.byName(r['type'] as String),
          source: PracticeSource.chapter,
          at: now.subtract(
            Duration(seconds: (_num(r['days']) * 86400).round()),
          ),
          skills: (r['skills'] as List).cast<String>(),
          itemB: _num(r['b']),
          fast: r['fast'] as bool,
        ),
    ];
    final states = EloModel.replay(
      records,
      prior: (skill) => start[skill]!,
      now: now,
    );
    final expected = replay['expected'] as Map<String, dynamic>;
    expect(states.keys.toSet(), expected.keys.toSet());
    for (final MapEntry(:key, :value) in expected.entries) {
      final e = value as Map<String, dynamic>;
      expect(states[key]!.theta, closeTo(_num(e['theta']), 1e-8), reason: key);
      expect(states[key]!.n, _num(e['n']), reason: key);
      expect(states[key]!.recent, _recent(e['recent']), reason: key);
    }
  });

  test('没生效的证据（同一道题 24 小时内第二次）和没细则的记录不参与重放', () {
    final now = DateTime(2026, 11, 14, 12);
    PracticeRecord record(String id, {List<String> skills = const ['a']}) =>
        PracticeRecord(
          id: id,
          problemId: id,
          kpIds: const ['k'],
          outcome: PracticeOutcome.independent,
          difficulty: 2,
          type: ProblemType.fill,
          source: PracticeSource.chapter,
          at: now,
          skills: skills,
        );
    final states = EloModel.replay(
      [
        record('counted'),
        record('again').copyWith(evidenceApplied: false),
        record('plain', skills: const []),
        record('activity').copyWith(evidenceKind: EvidenceKind.activityOnly),
      ],
      prior: (_) => 0,
      now: now,
    );
    expect(states.keys, ['a']);
    expect(states['a']!.n, 1);
  });

  test('有把握、空转的判定和网关一样', () {
    for (final row in _rows(contract['mastered'])) {
      expect(
        EloModel.mastered(_num(row['theta']), _recent(row['recent'])),
        row['expected'],
        reason: '$row',
      );
    }
    for (final row in _rows(contract['spinning'])) {
      expect(
        EloModel.spinning(_num(row['theta']), _recent(row['recent'])),
        row['expected'],
        reason: '$row',
      );
    }
  });
}
