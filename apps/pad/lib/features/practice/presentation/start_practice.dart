import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router/app_routes.dart';
import '../../../design_system/design_system.dart';
import '../../../l10n/l10n.dart';
import '../../learning/learning.dart';
import '../data/practice_providers.dart';
import '../domain/practice_models.dart';
import '../domain/practice_repository.dart';
import '../domain/practice_session.dart';
import 'practice_flow_controller.dart';

/// 开始练一个知识点：向网关要一组题，进入做题页。没有题、没联网时给提示条。
/// 练习首页、知识点页、图谱都用它。返回有没有真的开始。
Future<bool> startKpPractice(
  BuildContext context,
  WidgetRef ref,
  String kpId,
) async {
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
  final toaster = AppToaster.of(context);
  final router = GoRouter.of(context);
  final l10n = context.l10n;
  try {
    final service = await servicePromise;
    final snapshot = await service.snapshot();
    final seen = await service.seenProblemIds();
    final sets = await repository.recommend(
      RecommendQuery.from(
        snapshot,
        seen: seen,
        kinds: const [PracticeSetKind.chapter],
        kp: kpId,
      ),
    );
    final plan = sets.firstOrNull;
    if (plan == null) {
      showAppToastOn(
        toaster,
        l10n.practiceChapterNoProblems,
        tone: AppTone.hint,
      );
      return false;
    }
    unawaited(flow.start(plan));
    unawaited(router.push(AppRoutes.practiceSession));
    return true;
  } catch (error) {
    showAppToastOn(toaster, l10n.errorMessage(error), tone: AppTone.hint);
    return false;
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
