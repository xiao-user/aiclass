import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:aiclass_pad/features/learning/learning.dart';
import 'package:aiclass_pad/features/review/review.dart';
import 'package:aiclass_pad/shared/domain/enums.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const model = MasteryModel();
  final t0 = DateTime(2026, 10, 1, 9);

  KpMastery apply(
    KpMastery? m,
    PracticeOutcome outcome, {
    int difficulty = 2,
    ProblemType type = ProblemType.fill,
    DateTime? at,
    double prior = -0.4,
    double weight = 1,
  }) => model.apply(
    m,
    kpId: 'k',
    prior: prior,
    outcome: outcome,
    difficulty: difficulty,
    type: type,
    now: at ?? t0,
    weight: weight,
  );

  /// 连续独立答对难题，直到达到"有把握"为止。
  KpMastery practiceUntilSolid({DateTime? start}) {
    var m = apply(null, PracticeOutcome.independent, difficulty: 3, at: start);
    var at = start ?? t0;
    for (var i = 0; i < 30; i++) {
      if (m.review != null) return m;
      at = at.add(const Duration(minutes: 5));
      m = apply(m, PracticeOutcome.independent, difficulty: 3, at: at);
    }
    fail('30 次独立答对难题还没到有把握');
  }

  group('答对概率', () {
    test('能力等于难度时，非选择题答对概率 50%', () {
      expect(
        model.successProbability(
          theta: 0,
          difficulty: 2,
          type: ProblemType.fill,
        ),
        closeTo(0.5, 1e-9),
      );
    });

    test('选择题含蒙对的成分', () {
      expect(
        model.successProbability(
          theta: 0,
          difficulty: 2,
          type: ProblemType.choice,
        ),
        closeTo(0.25 + 0.75 * 0.5, 1e-9),
      );
      // 能力很差也有 25% 的底
      expect(
        model.successProbability(
          theta: -6,
          difficulty: 3,
          type: ProblemType.choice,
        ),
        greaterThan(0.25),
      );
    });

    test('能力越强、题越简单，答对概率越高', () {
      double p(double theta, int d) => model.successProbability(
        theta: theta,
        difficulty: d,
        type: ProblemType.solve,
      );
      expect(p(1, 2), greaterThan(p(0, 2)));
      expect(p(0, 1), greaterThan(p(0, 2)));
      expect(p(0, 2), greaterThan(p(0, 3)));
    });

    test('和网关用的是同一个公式（共享的用例文件）', () {
      // 网关的推题策略用同样的常数；两边读同一份用例，改一边没改另一边就会失败
      final cases = readContract()['successProbability'] as List<dynamic>;
      expect(cases, isNotEmpty);
      for (final c in cases.cast<Map<String, dynamic>>()) {
        final type = ProblemType.values.byName(c['type'] as String);
        expect(
          model.successProbability(
            theta: (c['theta'] as num).toDouble(),
            difficulty: c['difficulty'] as int,
            type: type,
          ),
          closeTo((c['expected'] as num).toDouble(), 1e-6),
          reason: '$c',
        );
      }
    });
  });

  group('先验', () {
    test('低年级大概会，当前年级待确认，高年级没学', () {
      expect(model.prior(student: Grade.grade8, point: Grade.grade7), 0.8);
      expect(model.prior(student: Grade.grade8, point: Grade.grade8), -0.4);
      expect(model.prior(student: Grade.grade8, point: Grade.grade9), -1.6);
    });

    test('和网关的先验一致（共享的用例文件）', () {
      for (final c
          in (readContract()['prior'] as List<dynamic>)
              .cast<Map<String, dynamic>>()) {
        expect(
          model.prior(
            student: Grade.values.byName(c['student'] as String),
            point: Grade.values.byName(c['point'] as String),
          ),
          (c['expected'] as num).toDouble(),
          reason: '$c',
        );
      }
    });
  });

  group('一次作答的影响', () {
    test('难题答对涨得比简单题多', () {
      final hard = apply(null, PracticeOutcome.independent, difficulty: 3);
      final easy = apply(null, PracticeOutcome.independent, difficulty: 1);
      expect(hard.theta - -0.4, greaterThan(easy.theta - -0.4));
      expect(hard.theta, greaterThan(-0.4));
    });

    test('简单题答错跌得比难题多', () {
      final easy = apply(null, PracticeOutcome.wrong, difficulty: 1);
      final hard = apply(null, PracticeOutcome.wrong, difficulty: 3);
      expect(-0.4 - easy.theta, greaterThan(-0.4 - hard.theta));
      expect(easy.theta, lessThan(-0.4));
    });

    test('选择题答对涨得少（有蒙对的可能），答错跌得多', () {
      final choiceRight = apply(
        null,
        PracticeOutcome.independent,
        type: ProblemType.choice,
      );
      final fillRight = apply(null, PracticeOutcome.independent);
      expect(choiceRight.theta, lessThan(fillRight.theta));

      final choiceWrong = apply(
        null,
        PracticeOutcome.wrong,
        type: ProblemType.choice,
      );
      final fillWrong = apply(null, PracticeOutcome.wrong);
      expect(choiceWrong.theta, lessThan(fillWrong.theta));
    });

    test('证据强度：独立答对 > 看提示答对 > 讲题带过 > 答错', () {
      final thetas = [
        PracticeOutcome.independent,
        PracticeOutcome.helped,
        PracticeOutcome.tutored,
        PracticeOutcome.wrong,
      ].map((o) => apply(null, o).theta).toList();
      for (var i = 0; i < thetas.length - 1; i++) {
        expect(thetas[i], greaterThan(thetas[i + 1]));
      }
    });

    test('讲题带过也算"有帮助的证据"：期望之上涨一点', () {
      // 在先验 -0.4 的中等题上，答对概率 ≈ 0.40 > 0.35，所以略微下降；在更弱的起点上是上升
      final weak = apply(null, PracticeOutcome.tutored, prior: -2);
      expect(weak.theta, greaterThan(-2));
    });

    test('跳过不是证据', () {
      expect(PracticeOutcome.skipped.counts, isFalse);
      expect(PracticeOutcome.skipped.evidence, isNull);
      expect(
        [
          PracticeOutcome.independent,
          PracticeOutcome.helped,
          PracticeOutcome.tutored,
          PracticeOutcome.wrong,
        ].every((o) => o.counts),
        isTrue,
      );
    });

    test('刚开始学得快，之后稳：步长随证据量减小', () {
      final first = apply(null, PracticeOutcome.independent);
      var m = first;
      for (var i = 0; i < 20; i++) {
        m = apply(m, PracticeOutcome.independent, at: t0);
      }
      final before = m.theta;
      final after = apply(m, PracticeOutcome.wrong, at: t0).theta;
      expect(before - after, lessThan(first.theta - -0.4));
      expect(before - after, greaterThan(0));
    });

    test('步长有下限：证据再多，一次答错也会明显变化', () {
      var m = apply(null, PracticeOutcome.independent);
      for (var i = 0; i < 200; i++) {
        m = m.copyWith(n: m.n + 1, theta: 1);
      }
      final after = apply(m, PracticeOutcome.wrong, at: t0);
      expect(1 - after.theta, greaterThan(0.1));
    });

    test('能力值限制在 ±4 以内', () {
      var m = apply(null, PracticeOutcome.independent, difficulty: 3);
      for (var i = 0; i < 100; i++) {
        m = apply(m, PracticeOutcome.independent, difficulty: 3);
      }
      expect(m.theta, lessThanOrEqualTo(4));
      var w = apply(null, PracticeOutcome.wrong, difficulty: 1);
      for (var i = 0; i < 100; i++) {
        w = apply(w, PracticeOutcome.wrong, difficulty: 1);
      }
      expect(w.theta, greaterThanOrEqualTo(-4));
    });

    test('证据量按份额累加', () {
      final m = apply(null, PracticeOutcome.independent, weight: 0.4);
      expect(m.n, closeTo(0.4, 1e-9));
      expect(
        apply(m, PracticeOutcome.independent, weight: 0.6).n,
        closeTo(1.0, 1e-9),
      );
    });

    test('份额小的知识点变化也小', () {
      final full = apply(null, PracticeOutcome.independent);
      final part = apply(null, PracticeOutcome.independent, weight: 0.4);
      expect(part.theta - -0.4, closeTo((full.theta - -0.4) * 0.4, 1e-9));
    });

    test('只保留最近 5 次的对错，最新的在后面', () {
      var m = apply(null, PracticeOutcome.wrong);
      for (final o in [
        PracticeOutcome.independent,
        PracticeOutcome.independent,
        PracticeOutcome.helped,
        PracticeOutcome.tutored,
        PracticeOutcome.wrong,
      ]) {
        m = apply(m, o);
      }
      // 第一次的 wrong 被挤掉；tutored 不算对
      expect(m.recent, [true, true, true, false, false]);
    });

    test('记录最近练习时间', () {
      final at = DateTime(2026, 10, 2, 8, 30);
      expect(apply(null, PracticeOutcome.independent, at: at).lastAt, at);
    });
  });

  group('一道题涉及几个知识点', () {
    test('一个知识点拿全部份额', () {
      expect(model.weights(['a']), {'a': 1.0});
    });

    test('第一个是主要的（60%），其余平分剩下的 40%', () {
      final w = model.weights(['a', 'b', 'c']);
      expect(w['a'], 0.6);
      expect(w['b'], closeTo(0.2, 1e-9));
      expect(w['c'], closeTo(0.2, 1e-9));
      expect(w.values.fold<double>(0, (a, b) => a + b), closeTo(1, 1e-9));
    });

    test('没有知识点就没有份额', () {
      expect(model.weights(const []), isEmpty);
    });
  });

  group('遗忘', () {
    test('隔了很久没练，能力值向先验回落', () {
      final m = apply(null, PracticeOutcome.independent, difficulty: 3);
      final strong = m.copyWith(theta: 2, n: 6, lastAt: t0);
      // 60 天后再答一道题（答对中等题，涨幅很小），整体应该比 2 低很多
      final later = apply(
        strong,
        PracticeOutcome.independent,
        at: t0.add(const Duration(days: 60)),
      );
      expect(later.theta, lessThan(1.0));
      expect(later.theta, greaterThan(-0.4));
    });

    test('不隔天几乎不忘', () {
      final strong = KpMastery(kpId: 'k', theta: 2, n: 6, lastAt: t0);
      final later = apply(
        strong,
        PracticeOutcome.independent,
        at: t0.add(const Duration(hours: 2)),
      );
      expect(later.theta, closeTo(2, 0.15));
    });

    test('复习升到更高的级别，回落更慢', () {
      final base = KpMastery(kpId: 'k', theta: 2, n: 6, lastAt: t0);
      final leveled = base.copyWith(
        review: ReviewState(level: 3, dueAt: t0.add(const Duration(days: 7))),
      );
      final at = t0.add(const Duration(days: 30));
      // 用一个不改变 θ 太多的中性证据：独立答对中等题
      final forgot = apply(base, PracticeOutcome.independent, at: at).theta;
      final kept = apply(leveled, PracticeOutcome.independent, at: at).theta;
      expect(kept, greaterThan(forgot));
    });

    test('时间正好是一个时间常数时保留约 37% 的差距', () {
      final strong = KpMastery(kpId: 'k', theta: 2, n: 100, lastAt: t0);
      // 用 n 很大 + 答对概率正好等于证据的情形，让更新几乎不动：证据 1 对期望 ~0.9，会小涨；
      // 这里直接检查遗忘本身：用 wrong + hard 会下跌，所以改用一次"期望 = 证据"的构造太绕，
      // 直接比较公式：prior + (θ − prior) · e^(−30/30)
      const prior = -0.4;
      final expected = prior + (2 - prior) * math.exp(-1);
      final later = model.apply(
        strong,
        kpId: 'k',
        prior: prior,
        outcome: PracticeOutcome.independent,
        difficulty: 1,
        type: ProblemType.fill,
        now: t0.add(const Duration(days: 30)),
        weight: 0.0001,
      );
      expect(later.theta, closeTo(expected, 0.01));
    });
  });

  group('知识点级的间隔复习', () {
    test('没到"有把握"不开始复习', () {
      var m = apply(null, PracticeOutcome.independent);
      m = apply(m, PracticeOutcome.independent);
      expect(m.review, isNull);
    });

    test('证据不够 4 次，掌握度再高也不开始', () {
      final high = KpMastery(kpId: 'k', theta: 3, n: 2, lastAt: t0);
      expect(apply(high, PracticeOutcome.independent).review, isNull);
    });

    test('达到有把握（证据 ≥ 4 且掌握度 ≥ 80%）的那次答对开始复习，第二天到期', () {
      final m = practiceUntilSolid();
      expect(m.mastery, greaterThanOrEqualTo(MasteryModel.solidMastery));
      expect(m.n, greaterThanOrEqualTo(MasteryModel.solidEvidence));
      expect(m.review, isNotNull);
      expect(m.review!.level, 0);
      expect(m.review!.dueAt.isAfter(m.lastAt!), isTrue);
      expect(m.masteredAt, isNull);
    });

    test('到期那天独立答对，升一级', () {
      final m = practiceUntilSolid();
      final due = m.review!.dueAt;
      final next = apply(m, PracticeOutcome.independent, at: due);
      expect(next.review!.level, 1);
    });

    test('没到期的答对不升级', () {
      final m = practiceUntilSolid();
      final next = apply(
        m,
        PracticeOutcome.independent,
        at: m.lastAt!.add(const Duration(hours: 1)),
      );
      expect(next.review!.level, 0);
    });

    test('答错回到第一级', () {
      var m = practiceUntilSolid();
      m = apply(m, PracticeOutcome.independent, at: m.review!.dueAt);
      expect(m.review!.level, 1);
      final next = apply(
        m,
        PracticeOutcome.wrong,
        at: m.lastAt!.add(const Duration(hours: 1)),
      );
      expect(next.review!.level, 0);
      expect(next.masteredAt, isNull);
    });

    test('一路通过最后一级（30 天）才是"已掌握"', () {
      var m = practiceUntilSolid();
      final levels = <int>[];
      for (var i = 0; i < 12 && m.masteredAt == null; i++) {
        levels.add(m.review!.level);
        m = apply(m, PracticeOutcome.independent, at: m.review!.dueAt);
      }
      expect(m.masteredAt, isNotNull);
      expect(levels, [0, 1, 2, 3, 4, 5]);
    });

    test('已掌握的知识点又答错：重新进入复习的第一级', () {
      var m = practiceUntilSolid();
      for (var i = 0; i < 12 && m.masteredAt == null; i++) {
        m = apply(m, PracticeOutcome.independent, at: m.review!.dueAt);
      }
      expect(m.masteredAt, isNotNull);
      final next = apply(
        m,
        PracticeOutcome.wrong,
        at: m.lastAt!.add(const Duration(days: 3)),
      );
      expect(next.masteredAt, isNull);
      expect(next.review!.level, 0);
    });

    test('已掌握的知识点答对，不再变化', () {
      var m = practiceUntilSolid();
      for (var i = 0; i < 12 && m.masteredAt == null; i++) {
        m = apply(m, PracticeOutcome.independent, at: m.review!.dueAt);
      }
      final masteredAt = m.masteredAt;
      final next = apply(
        m,
        PracticeOutcome.independent,
        at: m.lastAt!.add(const Duration(days: 3)),
      );
      expect(next.masteredAt, masteredAt);
    });
  });
}

/// 和网关共享的用例：services/ai-gateway/tests/practice/mastery_contract.json
/// （`flutter test` 的工作目录是 apps/pad）。
Map<String, dynamic> readContract() => jsonDecode(
  File('../../services/ai-gateway/tests/practice/mastery_contract.json')
      .readAsStringSync(),
) as Map<String, dynamic>;
