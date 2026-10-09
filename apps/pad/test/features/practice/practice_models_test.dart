import 'package:aiclass_pad/features/practice/domain/practice_models.dart';
import 'package:aiclass_pad/shared/domain/enums.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // 下面的 JSON 和 docs/tech/ai-protocol.md 4.11 里的例子是一个格式
  test('解析网关的推题响应', () {
    final plan = PracticeSetPlan.fromJson({
      'id': 'set_1',
      'kind': 'mixed',
      'focusKp': 'm9a-circle',
      'predictedSuccess': 0.7,
      'reasons': [
        {'code': 'weak', 'kp': 'm9a-circle', 'mastery': 35},
        {
          'code': 'prerequisite',
          'kp': 'm8a-polynomial-mult',
          'mastery': 45,
          'otherKp': 'm9a-quadratic-function',
          'otherMastery': 62,
        },
      ],
      'problems': [
        {
          'id': 'cmm-718',
          'kp': ['m9a-circle'],
          'focusKp': 'm9a-circle',
          'difficulty': 1,
          'type': 'choice',
          'figures': true,
          'role': 'focus',
          'predicted': 0.66,
        },
      ],
    });
    expect(plan.kind, PracticeSetKind.mixed);
    expect(plan.size, 1);
    expect(plan.reasons[1].code, ReasonCode.prerequisite);
    expect(plan.reasons[1].otherKp, 'm9a-quadratic-function');
    expect(plan.problems.single.kpIds, ['m9a-circle']);
    expect(plan.problems.single.type, ProblemType.choice);
    expect(plan.problems.single.role, PlanRole.focus);
    expect(plan.problems.single.figures, isTrue);
    expect(plan.kpIds, ['m9a-circle']);
  });

  test('网关以后新增的枚举值不会让解析崩溃', () {
    final plan = PracticeSetPlan.fromJson({
      'id': 'set_1',
      'kind': 'something_new',
      'focusKp': 'k',
      'predictedSuccess': 0.7,
      'reasons': [
        {'code': 'something_new'},
      ],
      'problems': [
        {
          'id': 'p',
          'kp': ['k'],
          'focusKp': 'k',
          'difficulty': 1,
          'type': 'choice',
          'role': 'something_new',
          'predicted': 0.5,
        },
      ],
    });
    expect(plan.kind, PracticeSetKind.mixed);
    expect(plan.reasons.single.code, ReasonCode.weak);
    expect(plan.problems.single.role, PlanRole.focus);
  });

  test('解析判分响应，保存后再读出来不变', () {
    final result = CheckResult.fromJson({
      'correct': false,
      'answerLabel': r'B. $4$',
      'solution': '先……再……',
      'kp': ['m9a-circle', 'm8a-triangle'],
      'difficulty': 3,
    });
    expect(result.correct, isFalse);
    expect(result.kpIds, ['m9a-circle', 'm8a-triangle']);
    expect(result.difficulty, 3);
    expect(CheckResult.fromJson(result.toJson()), result);
  });

  test('判分响应里没有解析也行', () {
    final result = CheckResult.fromJson({
      'correct': true,
      'answerLabel': r'$5$',
      'kp': ['k'],
      'difficulty': 2,
    });
    expect(result.solution, isNull);
  });

  test('作答转成网关的格式', () {
    expect(const PlayerAnswer(kind: AnswerKind.choice, value: 'b').toJson(), {
      'kind': 'choice',
      'value': 'b',
    });
    expect(const PlayerAnswer(kind: AnswerKind.number, value: '4').toJson(), {
      'kind': 'number',
      'value': '4',
    });
  });

  test('解析题库统计', () {
    final stat = KpBankStat.fromJson({
      'kp': 'm9a-circle',
      'total': 388,
      'choice': 307,
      'fill': 56,
      'solve': 25,
      'd1': 40,
      'd2': 126,
      'd3': 222,
      'figures': 288,
    });
    expect(stat.total, 388);
    expect(stat.d3, 222);
  });
}
