import 'package:aiclass_pad/features/practice/domain/practice_models.dart';
import 'package:aiclass_pad/shared/domain/enums.dart';
import 'package:aiclass_pad/shared/domain/problem.dart';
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

  // AI 补的题（ai-protocol.md 4.11「AI 补的题」）：题库题不带这些字段，读成题库、计证据
  group('AI 补的题', () {
    test('题目对象带 origin 和 answerStatus；题库题不带就是 bank、null', () {
      final ai = Problem.fromJson({
        'id': 'ai-3f9a0c1d2e4b',
        'type': 'fill',
        'stem': r'计算：$3^{-2}=$ ____',
        'bankHit': true,
        'origin': 'ai',
        'answerStatus': 'verified',
      });
      expect(ai.origin, ProblemOrigin.ai);
      expect(ai.answerStatus, 'verified');
      final bank = Problem.fromJson({'id': 'cmm-1', 'stem': '题干'});
      expect(bank.origin, ProblemOrigin.bank);
      expect(bank.answerStatus, isNull);
      // 网关以后新增的来源不会让解析崩溃
      expect(
        Problem.fromJson({'id': 'x', 'stem': 's', 'origin': 'teacher'}).origin,
        ProblemOrigin.bank,
      );
    });

    test('推荐里的题带 origin', () {
      final planned = PlannedProblem.fromJson({
        'id': 'ai-3f9a0c1d2e4b',
        'kp': ['m8a-fraction'],
        'focusKp': 'm8a-fraction',
        'difficulty': 1,
        'type': 'fill',
        'role': 'focus',
        'predicted': 0.71,
        'origin': 'ai',
      });
      expect(planned.origin, ProblemOrigin.ai);
    });

    test('判分响应：evidence 默认 true；false 表示这道题已下架、不计学情', () {
      final counted = CheckResult.fromJson({
        'correct': true,
        'answerLabel': r'$\frac{1}{9}$',
        'kp': ['m8a-fraction'],
        'difficulty': 1,
      });
      expect(counted.evidence, isTrue);
      expect(counted.origin, ProblemOrigin.bank);
      final suspended = CheckResult.fromJson({
        'correct': false,
        'answerLabel': 'A',
        'evidence': false,
        'origin': 'ai',
      });
      expect(suspended.evidence, isFalse);
      expect(suspended.origin, ProblemOrigin.ai);
    });

    test('举报的理由按网关的写法发', () {
      expect(ProblemReportReason.values.map((r) => r.wire), [
        'wrong_answer',
        'unclear',
        'display',
        'other',
      ]);
    });
  });
}
