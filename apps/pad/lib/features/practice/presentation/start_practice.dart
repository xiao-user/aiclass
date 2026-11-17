import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router/app_routes.dart';
import '../../../core/analytics/analytics.dart';
import '../../../core/utils/ids.dart';
import '../../../design_system/design_system.dart';
import '../../../l10n/l10n.dart';
import '../../../shared/data/knowledge_catalog.dart';
import '../../../shared/domain/enums.dart';
import '../../../shared/domain/skill.dart';
import '../../learning/learning.dart';
import '../data/practice_providers.dart';
import '../domain/practice_models.dart';
import '../domain/practice_repository.dart';
import '../domain/practice_session.dart';
import 'practice_flow_controller.dart';

/// 开始练一个知识点：向网关要一组题，进入做题页。没有题、没联网时给提示条。
/// 练习首页、知识点页、图谱都用它。返回有没有真的开始。
///
/// 数学之外的科目题全靠网关按需出：没做过的题不够一组（[minGeneratedSet] 道）时进「正在出题」页，
/// 够了由那一页开始（docs/product/features/subjects.md）。
Future<bool> startKpPractice(
  BuildContext context,
  WidgetRef ref,
  String kpId,
) => _startChapterSet(context, ref, kpId);

/// 开始练一个细分知识点（细则）：在它所在章的题里，先练标着它的，不够用这一章的题补满。
/// 这一章里没有题标着它时，给这一章的题并提示一句。图谱的详情面板用它。返回有没有真的开始。
///
/// 逐题模式开着时（[adaptivePracticeProvider]，AI 精准学第一版）先问网关逐题推题：回了题就一道一道练，
/// 这个细则开不了（题不够、网关没开）、一开始就该停或者没取到，照旧推一组。
Future<bool> startSkillPractice(
  BuildContext context,
  WidgetRef ref,
  Skill skill,
) => _startChapterSet(context, ref, skill.kpId, skill: skill.id);

/// 数学之外的科目，一组至少要几道没做过的题才直接开始（和网关 `/v1/practice/generate` 的 `need` 一致）。
const minGeneratedSet = 3;

Future<bool> _startChapterSet(
  BuildContext context,
  WidgetRef ref,
  String kpId, {
  String? skill,
}) async {
  // 今天约定的组数做满了：不开始新的一组
  if (ref.read(practiceQuotaProvider).reached) {
    showAppToast(
      context,
      context.l10n.practiceQuotaReachedToast,
      tone: AppTone.hint,
    );
    return false;
  }
  // 这里有 await：依赖和要用的句柄都先取好
  final repository = ref.read(practiceRepositoryProvider);
  final flow = ref.read(practiceFlowProvider.notifier);
  final servicePromise = ref.read(learningServiceProvider.future);
  final catalogPromise = ref.read(knowledgeCatalogProvider.future);
  final analytics = ref.read(analyticsProvider);
  final adaptiveOn = skill != null && ref.read(adaptivePracticeProvider);
  final toaster = AppToaster.of(context);
  final router = GoRouter.of(context);
  final l10n = context.l10n;
  try {
    final subject = (await catalogPromise).subjectOf(kpId);
    final generated = subject != Subject.math;
    // 逐题模式只有数学（细则 Elo 和题库难度都是数学的）
    final adaptive = adaptiveOn && !generated;
    final first = adaptive ? await _adaptivePlan(flow, kpId, skill) : null;
    if (first != null) {
      analytics.track('skill_practice_start', {
        'skill_id': skill,
        'matched': first.skillMatched,
        'adaptive': true,
      });
      unawaited(flow.start(first));
      unawaited(router.push(AppRoutes.practiceSession));
      return true;
    }
    final service = await servicePromise;
    final snapshot = await service.snapshot();
    final seen = await service.seenProblemIds();
    final sets = await repository.recommend(
      RecommendQuery.from(
        snapshot,
        seen: seen,
        subject: subject,
        kinds: const [PracticeSetKind.chapter],
        kp: kpId,
        skill: skill,
        // 别的科目跟着薄弱点推（multi-subject.md 6.5）
        wrong: generated
            ? await service.wrongProblemIds(subject: subject)
            : const [],
      ),
    );
    final plan = sets.firstOrNull;
    // 别的科目题不够一组（或者这个细则还没有自己的题）：去等网关出题，不给"没有题"
    if (generated &&
        (plan == null ||
            plan.problems.length < minGeneratedSet ||
            (skill != null && plan.skill == null))) {
      analytics.track('practice_generate_wait', {
        'kp_id': kpId,
        'skill_id': ?skill,
        'have': plan?.problems.length ?? 0,
      });
      unawaited(router.push(AppRoutes.practiceGenerating(kpId, skill: skill)));
      return true;
    }
    if (plan == null) {
      showAppToastOn(
        toaster,
        l10n.practiceChapterNoProblems,
        tone: AppTone.hint,
      );
      return false;
    }
    if (skill != null) {
      analytics.track('skill_practice_start', {
        'skill_id': skill,
        'matched': plan.skillMatched,
      });
      // 这一章里没有题标着这个细则：照样给这一章的题，但不假装是细则的题
      if (plan.skill == null) {
        showAppToastOn(
          toaster,
          l10n.practiceSkillNoProblems,
          tone: AppTone.hint,
        );
      }
    }
    unawaited(flow.start(plan));
    unawaited(router.push(AppRoutes.practiceSession));
    return true;
  } catch (error) {
    showAppToastOn(toaster, l10n.errorMessage(error), tone: AppTone.hint);
    return false;
  }
}

/// 逐题模式的第一道题，包成一组（题是一道一道加进来的）。开不了逐题模式时是 null。
Future<PracticeSetPlan?> _adaptivePlan(
  PracticeFlowController flow,
  String kpId,
  String skill,
) async {
  try {
    final step = await flow.nextAdaptive(kp: kpId, skill: skill);
    if (step is! AdaptiveItem) return null;
    return PracticeSetPlan(
      id: 'adaptive-${newId()}',
      kind: PracticeSetKind.chapter,
      focusKp: kpId,
      predictedSuccess: step.problem.predicted,
      reasons: [step.reason],
      problems: [step.problem],
      skill: skill,
      skillMatched: 1,
      adaptive: true,
      limit: AdaptiveQuery.defaultSize,
    );
  } on Object {
    return null;
  }
}

/// 开始一组练习：先把这一组交给状态机去取题，同时进入做题页（页面自己显示"正在准备题目"）。
Future<void> startPlan(
  BuildContext context,
  WidgetRef ref,
  PracticeSetPlan plan,
) async {
  if (ref.read(practiceQuotaProvider).reached) {
    showAppToast(
      context,
      context.l10n.practiceQuotaReachedToast,
      tone: AppTone.hint,
    );
    return;
  }
  unawaited(ref.read(practiceFlowProvider.notifier).start(plan));
  await context.push(AppRoutes.practiceSession);
}

/// 接着做没做完的那一组。
Future<void> resumeSession(
  BuildContext context,
  WidgetRef ref,
  PracticeSession session,
) async {
  unawaited(ref.read(practiceFlowProvider.notifier).resume(session));
  await context.push(AppRoutes.practiceSession);
}
