import 'dart:math' as math;

import '../../../shared/domain/enums.dart';
import '../../review/review.dart';
import 'kp_mastery.dart';

/// 一次作答对知识点的影响（证据）。
enum PracticeOutcome {
  /// 独立答对。
  independent(1.0),

  /// 看了提示之后答对。
  helped(0.6),

  /// 让 AI 带着做完的（讲题带过）：不算独立，也不算全错。
  tutored(0.35),

  /// 答错。
  wrong(0.0),

  /// 跳过 / 放弃：不是证据，不更新学情。
  skipped(null);

  const PracticeOutcome(this.evidence);

  /// 讲题结束时的结果对应的证据：没讲出来是错；只用了 L3 及以上提示是"讲题带过"；
  /// 用过 L1～L2 提示或答错过再做对是"带帮助"；一个提示也没用、一次没错才算独立。
  factory PracticeOutcome.fromTutor({
    required bool solved,
    required int maxHintLevel,
    required int wrongAttempts,
    bool independenceEligible = true,
  }) {
    if (!solved) return wrong;
    if (maxHintLevel >= 3) return tutored;
    if (maxHintLevel > 0 || wrongAttempts > 0 || !independenceEligible) {
      return helped;
    }
    return independent;
  }

  /// 0～1；null 表示不计入。
  final double? evidence;

  bool get counts => evidence != null;

  /// 记进"最近几次"的对错：独立答对和看提示答对算对。
  bool get isRight => this == independent || this == helped;

  ReviewOutcome get reviewOutcome => switch (this) {
    independent => ReviewOutcome.independent,
    helped || tutored => ReviewOutcome.withHelp,
    wrong || skipped => ReviewOutcome.wrong,
  };
}

/// 学情模型 v1（docs/product/04-learning-system.md 第 4 节）。纯函数，不依赖存储和界面。
///
/// 每个知识点一个能力值 θ；题目难度 b 先用 3 档；答对概率 `P = σ(θ − b)`，
/// 选择题有蒙对的可能：`P = g + (1 − g)·σ(θ − b)`。**常数要和网关的推题策略
/// （services/ai-gateway/src/aigateway/practice/policy.py）保持一致。**
class MasteryModel {
  const MasteryModel({this.reviews = const ReviewScheduler()});

  final ReviewScheduler reviews;

  /// 难度 1～3 对应的 b。
  static const difficultyB = {1: -0.8, 2: 0.0, 3: 0.8};

  /// 选择题蒙对的概率（4 选 1）。
  static const choiceGuess = 0.25;

  static const _maxTheta = 4.0;

  /// 不练习时，能力值向先验回落的时间常数（天）；每升一级复习，回落慢一倍。
  static const _forgetDays = 30.0;

  /// 有把握：掌握度 ≥ 80%，证据 ≥ 4 次。
  static const solidMastery = 0.8;
  static const solidEvidence = 4.0;

  /// 前置里掌握度低于它、并且有证据，算"地基不牢"。
  static const weakMastery = 0.6;

  /// 先验：低年级的知识点"大概会"，当前年级"待确认"，高年级"没学"。
  double prior({required Grade student, required Grade point}) {
    if (point.index < student.index) return 0.8;
    return point == student ? -0.4 : -1.6;
  }

  double successProbability({
    required double theta,
    required int difficulty,
    required ProblemType type,
  }) {
    final p = sigmoid(theta - (difficultyB[difficulty] ?? 0.0));
    final guess = type == ProblemType.choice ? choiceGuess : 0.0;
    return guess + (1 - guess) * p;
  }

  /// 一道题涉及几个知识点时怎么分摊：第一个是主要的（60%），其余平分剩下的 40%。
  Map<String, double> weights(List<String> kpIds) {
    if (kpIds.isEmpty) return const {};
    if (kpIds.length == 1) return {kpIds.single: 1.0};
    final rest = 0.4 / (kpIds.length - 1);
    return {
      for (var i = 0; i < kpIds.length; i++) kpIds[i]: i == 0 ? 0.6 : rest,
    };
  }

  /// 做完一题之后更新一个知识点。[weight] 是这道题对这个知识点的份额（0～1）。
  KpMastery apply(
    KpMastery? current, {
    required String kpId,
    required double prior,
    required PracticeOutcome outcome,
    required int difficulty,
    required ProblemType type,
    required DateTime now,
    double weight = 1.0,
    bool objective = true,
  }) {
    assert(outcome.counts, '不计入的作答（跳过）不应该更新学情');
    final evidence = !objective && outcome == PracticeOutcome.independent
        ? PracticeOutcome.helped.evidence!
        : outcome.evidence ?? 0.0;
    var base = current ?? KpMastery(kpId: kpId, theta: prior);
    base = _forget(base, prior, now);

    final expected = successProbability(
      theta: base.theta,
      difficulty: difficulty,
      type: type,
    );
    // 刚开始学得快，之后稳：步长随证据量减小
    final step = (0.9 / math.sqrt(1 + base.n)).clamp(0.15, 0.9);
    final theta = (base.theta + step * weight * (evidence - expected)).clamp(
      -_maxTheta,
      _maxTheta,
    );
    final recent = objective ? [...base.recent, outcome.isRight] : base.recent;
    var next = base.copyWith(
      theta: theta,
      n: base.n + (objective ? weight : 0),
      lastAt: now,
      recent: recent.length > 5 ? recent.sublist(recent.length - 5) : recent,
    );
    // 自评可以回退或保持复习间隔，不能晋升知识点的掌握结论。
    if (objective || outcome == PracticeOutcome.wrong || next.review != null) {
      next = _schedule(
        next,
        !objective && outcome == PracticeOutcome.independent
            ? PracticeOutcome.helped
            : outcome,
        now,
      );
    }
    return next;
  }

  /// 很久没练，能力值向先验回落（复习升级得越高，回落越慢）。
  KpMastery _forget(KpMastery m, double prior, DateTime now) {
    final last = m.lastAt;
    if (last == null) return m;
    final days = now.difference(last).inMinutes / (60 * 24);
    if (days <= 0) return m;
    final tau = _forgetDays * (1 + (m.review?.level ?? 0));
    final kept = math.exp(-days / tau);
    return m.copyWith(theta: prior + (m.theta - prior) * kept);
  }

  /// 知识点级的间隔复习：达到"有把握"才开始；到期那天独立答对就升一级；
  /// 在 30 天那一级独立答对就是"已掌握"；做错回到第一级。
  KpMastery _schedule(KpMastery m, PracticeOutcome outcome, DateTime now) {
    var review = m.review;
    var masteredAt = m.masteredAt;

    if (review != null) {
      final due = !now.isBefore(review.dueAt);
      if (masteredAt != null) {
        // 已掌握的点又错了：回到复习的第一级，要重新通过
        if (outcome == PracticeOutcome.wrong) {
          masteredAt = null;
          review = reviews.initial(now);
        }
      } else if (due || outcome == PracticeOutcome.wrong) {
        final result = reviews.apply(review, outcome.reviewOutcome, now);
        review = result.state;
        if (result.mastered) masteredAt = now;
      }
    } else if (outcome.isRight &&
        m.n >= solidEvidence &&
        m.mastery >= solidMastery) {
      review = reviews.initial(now);
    }
    return m.copyWith(review: review, masteredAt: masteredAt);
  }
}
