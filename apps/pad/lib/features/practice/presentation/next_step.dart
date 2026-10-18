import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/practice_providers.dart';
import '../domain/practice_models.dart';
import '../domain/practice_session.dart';

/// "下一步"：首页和练习页的主推块展示什么。优先级：没做完的一组 → 今天约定的组数做满了 →
/// 排第一的推荐（摸底小测或为你精选）。
sealed class NextStep {
  const NextStep();
}

/// 有没做完的一组：继续。
final class ResumeStep extends NextStep {
  const ResumeStep(this.session);

  final PracticeSession session;
}

/// 家长设的"每天最多练几组"已经做满：不再推新的一组。
final class QuotaStep extends NextStep {
  const QuotaStep(this.limit);

  final int limit;
}

/// 推荐的一组。
final class PlanStep extends NextStep {
  const PlanStep(this.plan);

  final PracticeSetPlan plan;
}

/// 推荐要等网关：还没回来、没联网、出错时是 null（枢纽页不转圈、不报错，只是少了主推块）。
/// 学情变了（做完一组、讲完一道题）会自动重新推。
final nextStepProvider = Provider<NextStep?>((ref) {
  final resumable = ref.watch(resumableSessionProvider).value;
  if (resumable != null) return ResumeStep(resumable);

  final quota = ref.watch(practiceQuotaProvider);
  if (quota.reached) return QuotaStep(quota.limit);

  final plans = ref.watch(recommendationsProvider).value ?? const [];
  // 上次讲题确认的误解优先（7 天内、错题还没掌握时推荐里才有）
  final plan =
      plans
          .where((s) => s.reasons.firstOrNull?.code == ReasonCode.diagnosis)
          .firstOrNull ??
      plans
          .where(
            (s) =>
                s.kind == PracticeSetKind.mixed ||
                s.kind == PracticeSetKind.diagnostic,
          )
          .firstOrNull;
  return plan == null ? null : PlanStep(plan);
});
