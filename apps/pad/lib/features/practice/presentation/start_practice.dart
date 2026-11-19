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

Future<bool> startKpPractice(
  BuildContext context,
  WidgetRef ref,
  String kpId,
) => _startChapterSet(context, ref, kpId);

Future<bool> startSkillPractice(
  BuildContext context,
  WidgetRef ref,
  Skill skill,
) => _startChapterSet(context, ref, skill.kpId, skill: skill.id);

const minGeneratedSet = 3;

Future<bool> _startChapterSet(
  BuildContext context,
  WidgetRef ref,
  String kpId, {
  String? skill,
}) async {
  if (ref.read(practiceQuotaProvider).reached) {
    showAppToast(
      context,
      context.l10n.practiceQuotaReachedToast,
      tone: AppTone.hint,
    );
    return false;
  }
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
        wrong: generated
            ? await service.wrongProblemIds(subject: subject)
            : const [],
      ),
    );
    final plan = sets.firstOrNull;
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

Future<void> resumeSession(
  BuildContext context,
  WidgetRef ref,
  PracticeSession session,
) async {
  unawaited(ref.read(practiceFlowProvider.notifier).resume(session));
  await context.push(AppRoutes.practiceSession);
}
